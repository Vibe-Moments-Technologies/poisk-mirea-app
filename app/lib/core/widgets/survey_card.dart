import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_route.dart';
import '../format.dart';
import '../theme/app_theme.dart';
import '../../data/app_http_client.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../screens/form/form_screen.dart';

class SurveyCard extends ConsumerWidget {
  const SurveyCard({super.key, required this.form});
  final FormDefinition form;

  /// Размер превью — как у карточки поста: одинаковая геометрия,
  /// лента опросов не выбивается из общего ритма.
  static const double _thumb = 104;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final store = ref.watch(localStoreProvider);
    final submitted =
        ref.watch(hasSubmittedFormProvider(form.id)) ||
        (store.profile.completed == false
            ? false
            : ref
                  .watch(formSubmissionsProvider)
                  .any((s) => s.formId == form.id));
    // opened tracking is in LocalStore (not reactive provider), read directly
    final opened = store.hasOpenedForm(form.id);
    final status = submitted
        ? _FormVisitStatus.sent
        : opened
        ? _FormVisitStatus.opened
        : _FormVisitStatus.none;
    final anon = form.isAnonSurvey;
    final finished = form.isFinished;
    final dim = finished;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: AppColors.separator(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          ref.read(localStoreProvider).markFormOpened(form.id);
          Navigator.of(context).push(appRoute(context, FormScreen(form: form)));
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SurveyCover(url: form.imageUrl, dim: dim, size: _thumb),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Верхняя строка: ТОЛЬКО тип публикации и статус.
                    // Wrap вместо Row: при узком экране бейдж «Завершён»
                    // переносится на следующую строку целиком — не обрезается
                    // правой границей карточки. Фиксированной ширины и
                    // принудительного ellipsis нет: все элементы остаются
                    // читаемыми на любом размере iPhone.
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const _SurveyTypeLabel(),
                        if (finished)
                          _pill(
                            context,
                            icon: Icons.lock_rounded,
                            text: 'Завершён',
                            color: AppColors.secondaryLight,
                          )
                        else if (form.endDate != null)
                          _SurveyUrgency(end: form.endDate),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      form.title,
                      style: AppText.headline.copyWith(
                        color: dim ? AppColors.secondaryLight : null,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Автор опроса (forms.author_name): компания или
                    // человек, который составил опрос и отвечает за него.
                    if ((form.authorName ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        form.authorName!.trim(),
                        style: AppText.footnote.copyWith(
                          color: AppColors.secondaryLight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 10),
                    // Факты: анонимность, срок, «Отвечено» — одна строка
                    // с переносом, как _Facts у постов.
                    Wrap(
                      spacing: 12,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _fact(
                          context,
                          anon
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          anon ? 'Анонимный' : 'Не анонимный',
                        ),
                        // Срок — только у открытых: «до 15 ноября».
                        if (!finished && form.endDate != null)
                          _fact(
                            context,
                            Icons.event_rounded,
                            'до ${dateShort(form.endDate!)}',
                          ),
                        if (status != _FormVisitStatus.none)
                          _FormStatusLabel(status: status),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fact(BuildContext context, IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: AppColors.secondaryLight),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          style: AppText.caption.copyWith(color: AppColors.secondaryLight),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  Widget _pill(
    BuildContext context, {
    required IconData icon,
    required String text,
    required Color color,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: AppText.caption.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// Обложка опроса: картинка из forms.image или заглушка (иконка опроса
/// на нейтральной поверхности) — галереи у опросов нет, одна картинка.
class _SurveyCover extends StatelessWidget {
  const _SurveyCover({required this.url, required this.dim, this.size});

  final String? url;
  final bool dim;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: AppColors.placeholder(Theme.of(context).brightness),
      child: Center(
        child: Icon(
          Icons.poll_rounded,
          color: dim
              ? AppColors.secondaryLight
              : Theme.of(context).colorScheme.primary,
          size: 30,
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      child: SizedBox(
        width: size,
        height: size,
        child: (url == null || url!.isEmpty)
            ? placeholder
            : AppNetworkImage(
                url: url!,
                fit: BoxFit.cover,
                width: size,
                height: size,
                placeholder: placeholder,
                errorWidget: placeholder,
              ),
      ),
    );
  }
}

/// Тип публикации: точка + «ОПРОС», как у постов.
///
/// Анонимность — свойство опроса, а не отдельный тип: она показывается
/// ТОЛЬКО в нижней строке метаданных (глаз / перечёркнутый глаз).
class _SurveyTypeLabel extends StatelessWidget {
  const _SurveyTypeLabel();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: AppColors.forPostType(
              'survey',
              Theme.of(context).brightness,
            ),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          'ОПРОС',
          style: AppText.caption.copyWith(
            color: AppColors.secondaryLight,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}

/// Плашка срочности опроса: «Осталось N дней» у дедлайна — та же
/// логика, что у постов ([urgencyLabel]).
class _SurveyUrgency extends StatelessWidget {
  const _SurveyUrgency({required this.end});
  final DateTime? end;

  @override
  Widget build(BuildContext context) {
    final label = urgencyLabel(end);
    if (label == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, size: 13, color: AppColors.warning),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: AppText.caption.copyWith(
                color: AppColors.warning,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

enum _FormVisitStatus { none, opened, sent }

class _FormStatusLabel extends StatelessWidget {
  const _FormStatusLabel({required this.status});
  final _FormVisitStatus status;

  @override
  Widget build(BuildContext context) {
    final sent = status == _FormVisitStatus.sent;
    final color = sent ? AppColors.success : AppColors.danger;
    final text = sent ? 'отправлено' : 'не отправлено';
    return Text(
      text,
      style: AppText.caption.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
