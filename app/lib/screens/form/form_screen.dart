import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/markdown_body.dart';
import '../../data/app_analytics.dart';
import '../../data/catalogs.dart';
import '../../data/form_history.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import 'form_view.dart';
import 'participation_screen.dart';

/// Id шагов анкеты, которые питаются профилем студента.
///
/// Админ конфигурирует анкету в БД и помечает шаги этими id — приложение
/// узнаёт их и подставляет значения из локального профиля. Синонимы
/// покрывают естественные варианты: админу не нужно помнить точный
/// список, «fio»/«full_name»/«фио» работают одинаково.
/// Экран опросника: анкета, конфигурируемая в БД.
///
/// Определение приходит из PocketBase (expand.form) в JSON — шаги,
/// подписи, типы ответов. Рендер — [FormView] в стиле приложения.
/// Сценарий формы определяет адрес отправки и экран результата.
///
/// Автозаполнение использует answerFormat.profileField. Все вопросы остаются
/// видимыми и редактируемыми; ответы не изменяют профиль автоматически.
///
/// Приоритет над внешней ссылкой: если у поста есть форма,
/// кнопка в деталях открывает её, а не браузер.
class FormScreen extends ConsumerStatefulWidget {
  const FormScreen({
    super.key,
    required this.form,
    this.postId,
    this.postTitle,
    this.event,
  });

  final FormDefinition form;
  final String? postId;

  /// Заголовок поста — для снимка в истории анкет.
  final String? postTitle;
  final Post? event;

  @override
  ConsumerState<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends ConsumerState<FormScreen> {
  bool _submitting = false;

  /// Сервер ответил «Опрос завершён» на отправку: форма закрыта,
  /// показываем итог. Локальное состояние, потому что форма пришла
  /// в виджет иммутабельной — перечитывать её с сервера избыточно.
  bool _serverClosed = false;

  /// Подстановка для student-шага: значения профиля по ключам полей
  /// (fio/group/institute/department/course). Пустое значение — поле
  /// студент заполняет руками (контракт 6.5 справки).
  Map<String, String> _studentPrefill({bool isAnon = false}) {
    if (isAnon) return const {}; // анонимный опрос: профиль не подставляем
    final profile = ref.read(profileProvider);
    final catalog = ref.read(onboardingCatalogProvider).value;
    final instituteTitle = catalog?.institutes.where((i) => i.code == profile.institute).firstOrNull?.short ??
        Catalogs.institutes.where((i) => i.id == profile.institute).firstOrNull?.short ?? '';
    return {
      if (profile.fullName != null) 'fio': profile.fullName!,
      if (profile.birthDate != null) 'birth_date': profile.birthDate!,
      if (profile.gender != null) 'gender': profile.gender!,
      if (profile.level != null) 'level': catalog?.levels.where((l) => l.code == profile.level).firstOrNull?.title ?? Catalogs.levelTitle(profile.level),
      if (profile.semester != null) 'semester': '${profile.semester}',
      if (profile.group != null) 'group': profile.group!,
      if (instituteTitle.isNotEmpty) 'institute': instituteTitle,
      if (profile.direction?.isNotEmpty == true) 'direction': profile.direction!,
      if (profile.department != null) 'department': profile.department!,
      if (profile.course != null) 'course': '${profile.course}',
    };
  }

  /// Сколько студентов уже заполнили анкету (хук PocketBase).
  int? _responsesCount;
  int _capacity = 0;
  bool _full = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadResponsesCount();
  }

  Future<void> _loadResponsesCount() async {
    final retry = _full;
    if (retry) setState(() => _checking = true);
    final n = await ref
        .read(postsRepoProvider)
        .fetchFormResponsesCount(
          widget.form.id,
          postId: widget.postId,
          onCapacity: (value) => _capacity = value,
        );
    if (!mounted) return;
    setState(() {
      _checking = false;
      _responsesCount = n;
      if (n != null) _full = _capacity > 0 && n >= _capacity;
    });
    if (retry && _full) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            n == null
                ? 'Не удалось проверить места'
                : 'Свободных мест пока нет',
          ),
        ),
      );
    }
  }

  Future<void> _onSubmit(Map<String, dynamic> answers) async {
    if (_submitting) return;
    setState(() => _submitting = true);

    // Keep the receipt even if the student leaves the page during the request.
    final page = widget;
    final form = page.form;
    final history = ref.read(formSubmissionsProvider.notifier);
    final (result, reply) = await ref
        .read(postsRepoProvider)
        .submitFormResponse(
          collection: form.responseCollection,
          formId: form.id,
          postId: page.postId,
          answers: answers,
          deviceId: _deviceId(),
        );

    if (!mounted &&
        result != FormSubmitResult.ok &&
        result != FormSubmitResult.registered) {
      return;
    }
    if (result == FormSubmitResult.full) {
      setState(() {
        _submitting = false;
        _full = true;
      });
      _loadResponsesCount();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Свободных мест больше нет')),
      );
      return;
    }
    if (result == FormSubmitResult.duplicate) {
      // Хук «один ответ с устройства»: сервер отклонил повтор. Худший
      // вариант — молча показать «не удалось»: студент бы тыкал снова.
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вы уже отвечали на эту анкету.')),
      );
      return;
    }
    if (result == FormSubmitResult.closed) {
      // Опрос закрыли (или срок вышел), пока студент заполнял форму:
      // сервер вернул 400 «Опрос завершён…». Перезапрашиваем форму —
      // экран покажет итог вместо формы.
      setState(() {
        _submitting = false;
        _serverClosed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            form.isSurveyKind
                ? 'Опрос завершён — отвечать больше нельзя.'
                : form.instantRegistration
                ? 'Регистрация закрыта'
                : 'Приём заявок закрыт',
          ),
        ),
      );
      return;
    }
    if (result != FormSubmitResult.ok &&
        result != FormSubmitResult.registered) {
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось отправить — попробуйте ещё раз'),
        ),
      );
      return;
    }

    // Запоминаем поля профиля только после успешной отправки анкеты.
    AppAnalytics.event('form_submitted', {
      'context': page.postId == null ? 'standalone' : 'publication',
    });

    // История на устройстве: «Мои анкеты», метка «заполнено» на карточке
    // и блокировка повторного заполнения. Пишем снимок (заголовки поста
    // и анкеты, ВОПРОСЫ и ответы) — пост может уйти в архив или
    // удалиться на сервере, а карточка истории должна остаться
    // осмысленной и читаемой человеком.
    final submission = FormSubmission(
      formId: form.id,
      postId: page.postId ?? '',
      kind: form.isSurveyKind
          ? form.kind
          : form.instantRegistration
          ? 'registration'
          : 'application',
      entryId: reply['id'] as String? ?? '',
      receipt: reply['receipt'] as String? ?? '',
      ticket: reply['ticket'] as String? ?? '',
      state: reply['state'] as String? ?? '',
      registered: result == FormSubmitResult.registered && !form.isSurveyKind,
      eventDate: page.event?.startDate,
      eventEnd: page.event?.endDate,
      venue: page.event?.campuses.isNotEmpty == true
          ? Catalogs.campusTitle(page.event!.campuses.first)
          : Catalogs.formats[page.event?.format],
      postTitle: page.postTitle ?? '',
      formTitle: form.title,
      submittedAt: DateTime.now(),
      answers: Map<String, dynamic>.from(answers),
      successText: form.successText,
      questions: [
        for (final step in form.stepMaps)
          (step['id'] as String? ?? '', FormDefinition.stepQuestion(step)),
      ],
    );
    await history.add(submission);

    // Счётчик прошедших +1: локально, чтобы не ждать перезагрузки.
    if (!mounted) return;
    setState(() {
      _responsesCount = (_responsesCount ?? 0) + 1;
      _submitted = submission;
    });
  }

  FormSubmission? _submitted;

  /// Устойчивый «кто отправил» без персональных данных: device_id из
  /// локального хранилища (тот же, что в метриках просмотров).
  String _deviceId() => ref.read(localStoreProvider).deviceId;

  @override
  Widget build(BuildContext context) {
    final form = widget.form;

    // Жизненный цикл опроса (контракт 6.4): закрыт вручную в консоли
    // или сервер отказал при отправке — вместо формы показываем итог
    // (result_text), ответы не принимаются. Просроченный (end_date
    // прошла) — то же: сервер всё равно вернёт 400.
    if (form.isClosed || _serverClosed || form.isExpired) {
      return _ClosedScreen(
        isSurvey: form.isSurveyKind,
        registration: form.instantRegistration,
        formTitle: form.title,
        resultText: form.resultText,
        expired: form.isExpired && !form.isClosed && !_serverClosed,
      );
    }

    if (form.isSurveyKind && form.oneResponsePerDevice && _submitted == null) {
      final prior = ref
          .watch(formSubmissionsProvider)
          .where((s) => s.isSurvey && s.formId == form.id)
          .firstOrNull;
      if (prior != null) {
        return Scaffold(
          appBar: AppBar(title: const Text('Мои ответы')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(form.title, style: AppText.title),
              for (final answer in prior.answers.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(prior.questionLabel(answer.key)),
                  subtitle: Text(FormSubmission.answerText(answer.value)),
                ),
            ],
          ),
        );
      }
    }
    // После успешной отправки в этой сессии показываем экран «готово».
    // Повторное прохождение разрешено даже если форма уже отправлялась.
    if (_submitted != null) {
      if (_submitted!.canSync) {
        return ParticipationScreen(entry: _submitted!, justSubmitted: true);
      }
      return _DoneScreen(
        formTitle: form.title,
        submission: _submitted!,
        responsesCount: _responsesCount,
      );
    }

    if (form.instantRegistration && _full) {
      return Scaffold(
        appBar: AppBar(
          leading: _BackButton(),
          title: const Text('Регистрация'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(form.title, style: AppText.title),
            const SizedBox(height: 24),
            Text('Свободных мест нет', style: AppText.headline),
            const SizedBox(height: 8),
            const Text(
              'Если кто-то отменит регистрацию, место снова станет доступно.',
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _checking ? null : _loadResponsesCount,
              icon: const Icon(Icons.refresh),
              label: Text(_checking ? 'Проверяем…' : 'Проверить места'),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          form.isSurveyKind
              ? 'Опрос'
              : form.instantRegistration
              ? 'Регистрация'
              : 'Заявка',
        ),
        leading: _BackButton(),
      ),
      body: FormView(
        instituteTitles: ref.watch(onboardingCatalogProvider).value?.institutes.map((i) => i.short).toList(),
        form: form,
        onSubmit: _onSubmit,
        submitting: _submitting,
        responsesCount: _responsesCount,
        capacity: _capacity,
        studentPrefill: _studentPrefill(isAnon: form.isAnonSurvey),
      ),
    );
  }
}

/// Экран «отправлено»: подтверждение сразу после анкеты и блокировка
/// повторного входа. Один и тот же для обоих случаев — меньше кода,
/// одинаковый вид.
///
/// Кнопка «Вернуться к карточке» обязательна: раньше экран заканчивался
/// текстом, и выйти можно было только системным «назад».
class _DoneScreen extends StatelessWidget {
  const _DoneScreen({
    required this.formTitle,
    required this.submission,
    required this.responsesCount,
  });

  final String formTitle;
  final FormSubmission submission;
  final int? responsesCount;

  @override
  Widget build(BuildContext context) {
    final date = _formatDate(submission.submittedAt);

    return Scaffold(
      appBar: AppBar(title: const Text('Результат'), leading: _BackButton()),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formTitle,
                style: AppText.headline.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 20),
              Icon(
                Icons.check_circle_outline_rounded,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                submission.isSurvey
                    ? 'Ответы отправлены'
                    : submission.registered
                    ? 'Вы зарегистрированы'
                    : 'Заявка отправлена',
                style: AppText.title,
              ),
              const SizedBox(height: 8),
              Text(
                'Отправлено $date',
                textAlign: TextAlign.center,
                style: AppText.footnote.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (responsesCount != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Всего прошло: $responsesCount',
                  style: AppText.footnote.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if ((submission.successText ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  submission.successText!,
                  textAlign: TextAlign.center,
                  style: AppText.footnote.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              // Явный выход к карточке: не заставляем искать системную
              // кнопку «назад» и не оставляем «висеть» на экране.
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  child: const Text('Вернуться к карточке'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}.'
      '${dt.month.toString().padLeft(2, '0')}.'
      '${dt.year}';
}

/// Экран завершённого опроса: итог вместо формы (контракт 6.4).
///
/// Два случая: закрыт вручную в консоли («Завершить и подвести итог» —
/// показываем result_text) и срок вышел (end_date прошла — итога может
/// не быть, показываем нейтральное «опрос завершён»). Ответы не
/// принимаются ни там, ни там: сервер вернёт 400.
class _ClosedScreen extends StatelessWidget {
  const _ClosedScreen({
    required this.isSurvey,
    required this.registration,
    required this.formTitle,
    required this.resultText,
    this.expired = false,
  });

  final String formTitle;
  final String? resultText;
  final bool isSurvey;
  final bool registration;
  final bool expired;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final result = (resultText ?? '').trim();

    return Scaffold(
      appBar: AppBar(title: const Text('Результат'), leading: _BackButton()),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            formTitle,
            style: AppText.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                expired ? Icons.event_busy_rounded : Icons.flag_circle_rounded,
                size: 40,
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            !isSurvey
                ? (registration ? 'Регистрация закрыта' : 'Приём заявок закрыт')
                : expired
                ? 'Срок опроса истёк'
                : 'Опрос завершён',
            textAlign: TextAlign.center,
            style: AppText.title,
          ),
          const SizedBox(height: 8),
          Text(
            !isSurvey
                ? (registration
                      ? 'Запись на это событие завершена.'
                      : 'Заявки больше не принимаются.')
                : expired
                ? 'Отвечать больше нельзя — ответы не принимаются.'
                : 'Приём ответов закрыт. Спасибо всем участникам!',
            textAlign: TextAlign.center,
            style: AppText.footnote.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (result.isNotEmpty) ...[
            const SizedBox(height: 24),
            // Итог — текст автора в Markdown: тот же рендер, что у
            // описаний постов и заметок анкеты.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.separator(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.emoji_events_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isSurvey ? 'Итоги опроса' : 'Сообщение организатора',
                        style: AppText.headline.copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  MarkdownBody(text: result),
                ],
              ),
            ),
          ],
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              child: const Text('Вернуться'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Кнопка «назад»: обычная, а не стеклянная — фон у шапки не картинка.
class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
    tooltip: 'Назад',
    onPressed: () => Navigator.of(context).maybePop(),
  );
}
