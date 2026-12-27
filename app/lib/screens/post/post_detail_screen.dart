import '../form/participation_screen.dart';
import '../../core/widgets/post_card.dart';
import '../../core/widgets/fact_chip.dart';
import '../../core/widgets/campus.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_route.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_back_button.dart';
import '../../core/widgets/markdown_body.dart';
import '../../core/widgets/post_image.dart';
import '../../data/app_http_client.dart';
import '../../data/app_analytics.dart';
import '../../data/catalogs.dart';
import '../../data/models.dart';
import '../../data/content_type.dart';
import '../../state/providers.dart';
import '../form/form_screen.dart';
import '../org/org_screen.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  const PostDetailScreen({super.key, required this.post});

  final Post post;

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  bool _opening = false;
  @override
  void initState() {
    super.initState();
    AppAnalytics.event('content_opened', {'content_type': widget.post.type});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(metricsProvider).registerView(widget.post.id).then((counted) {
        if (counted && mounted) {
          ref.read(feedProvider.notifier).bumpViews(widget.post.id);
        }
      });
    });
  }

  static Future<void> _launchLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _toggleFavorite() async {
    HapticFeedback.mediumImpact();
    await toggleBookmark(ref, widget.post);
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final scheme = Theme.of(context).colorScheme;
    final hasCover = post.photos.isNotEmpty;
    final favorites = ref.watch(favoritesProvider);
    final isFav = favorites.contains(post.id);
    final link = post.externalLink?.trim() ?? '';
    final form = post.form;
    final isSurvey = post.type == 'survey' || form?.isSurveyKind == true;
    // Анкета приоритетнее внешней ссылки: опросник в приложении
    // открывает прямой канал отклика (ответ летит в БД), а ссылка —
    // браузер с чужой регистрацией.
    // Опрос — карточка вуза с анкетой внутри: кнопка зовёт «Пройти опрос»,
    // внешняя ссылка ему не нужна.
    final submission = form == null
        ? null
        : ref
              .watch(formSubmissionsProvider)
              .where(
                (s) =>
                    !s.cancelled &&
                    s.formId == form.id &&
                    (isSurvey || s.postId == post.id),
              )
              .firstOrNull;
    final filledForm = submission != null;
    // «Открывал, но не отправил» — подсказка ТОЛЬКО у кнопки анкеты.
    // На карточке ленты эту надпись убрали: она выглядела как системный
    // мусор, налепленный поверх срочности (жалоба с устройства).
    final formOpened =
        form != null &&
        !filledForm &&
        ref.watch(localStoreProvider).hasOpenedForm(form.id);
    // Завершённый опрос (закрыт в консоли или срок вышел): кнопка зовёт
    // посмотреть итог, а не пройти — FormScreen покажет result_text.
    final formFinished = form?.isFinished ?? false;
    final applyLabel = submission?.canSync == true
        ? (submission!.registered &&
                  submission.ticket.isNotEmpty &&
                  submission.state == 'confirmed'
              ? 'Мой билет'
              : submission.statusLabel)
        : isSurvey
        ? (formFinished
              ? 'Опрос завершён'
              : (filledForm ? 'Опрос пройден' : 'Пройти опрос'))
        : (formFinished
              ? (form?.instantRegistration == true
                    ? 'Регистрация закрыта'
                    : 'Приём заявок закрыт')
              : (filledForm
                    ? (submission.registered
                          ? 'Вы зарегистрированы'
                          : 'Заявка отправлена')
                    : form?.instantRegistration == true
                    ? 'Зарегистрироваться'
                    : 'Подать заявку'));
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    final type = contentTypeTitle(
      ref.watch(contentTypesProvider).value ?? fallbackContentTypes(),
      post.type,
    );
    final urgent = urgencyLabel(post.deadline);
    final past = pastLabel(post.endDate);
    final hasAction =
        submission?.canSync == true ||
        formFinished ||
        (post.isActual && (form != null || link.isNotEmpty));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            pad,
            6,
            pad,
            hasAction ? 24 : AppInsets.screenBottom(context),
          ),
          children: [
            Row(
              children: [
                const GlassBackButton(),
                Expanded(
                  child: Text(
                    type,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: isFav
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_outline_rounded,
                  color: isFav ? scheme.primary : scheme.onSurface,
                  tooltip: isFav ? 'Убрать из закладок' : 'В закладки',
                  onTap: _toggleFavorite,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (hasCover) ...[_Cover(post: post), const SizedBox(height: 18)],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title,
                        style: AppText.largeTitle.copyWith(
                          fontSize: 27,
                          letterSpacing: -.95,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (Catalogs.formats[post.format] case final format?)
                            FactChip(
                              format,
                              icon: switch (post.format) {
                                'online' => Icons.videocam_outlined,
                                'hybrid' => Icons.sync_alt_rounded,
                                _ => Icons.location_city_outlined,
                              },
                              color: scheme.primary,
                            ),
                          if (past != null)
                            FactChip(past, icon: Icons.archive_outlined)
                          else if (urgent != null)
                            FactChip(
                              urgent,
                              icon: Icons.bolt_rounded,
                              color: AppColors.warning,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!hasCover) ...[
                  const SizedBox(width: 12),
                  PostCover(post: post, size: 80),
                ],
              ],
            ),
            _FactsPanel(post: post),
            if (post.description.trim().isNotEmpty) ...[
              const SizedBox(height: 26),
              const _SectionTitle('Описание'),
              const SizedBox(height: 10),
              _Description(text: post.description),
            ],
            const SizedBox(height: 22),
            _Organizer(post: post),
            if (post.tags.isNotEmpty) ...[
              const SizedBox(height: 24),
              const _SectionTitle('Теги'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in post.tags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        '#$t',
                        style: AppText.footnote.copyWith(color: scheme.primary),
                      ),
                    ),
                ],
              ),
            ],

            const SizedBox(height: 20),
            _Stats(post: post),
          ],
        ),
      ),
      bottomNavigationBar: !hasAction
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 10, pad, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (form != null)
                      _ApplyButton(
                        label: applyLabel,
                        icon: filledForm
                            ? Icons.task_alt_rounded
                            : (isSurvey
                                  ? Icons.poll_rounded
                                  : Icons.description_outlined),
                        onTap: () async {
                          if (_opening) return;
                          _opening = true;
                          try {
                            if (submission != null && submission.canSync) {
                              await Navigator.of(context).push(
                                appRoute(
                                  context,
                                  ParticipationScreen(entry: submission),
                                ),
                              );
                              return;
                            }
                            ref
                                .read(localStoreProvider)
                                .markFormOpened(form.id);
                            if (!context.mounted) return;
                            await Navigator.of(context).push(
                              appRoute(
                                context,
                                FormScreen(
                                  form: form,
                                  postId: post.id,
                                  postTitle: post.title,
                                  event: post,
                                ),
                              ),
                            );
                          } finally {
                            _opening = false;
                          }
                        },
                      )
                    else if (link.isNotEmpty)
                      _ApplyButton(
                        label: post.isCareer
                            ? 'Откликнуться на сайте'
                            : 'Перейти к регистрации',
                        onTap: () => _launchLink(link),
                      ),
                    if (formOpened)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Вы открывали эту анкету, но не отправили',
                          style: AppText.footnote.copyWith(
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Cover extends StatefulWidget {
  const _Cover({required this.post});
  final Post post;
  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  final _controller = PageController();
  int _index = 0;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _expand(String url) {
    showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              maxScale: 6,
              child: AppNetworkImage(
                url: url,
                fit: BoxFit.contain,
                placeholder: const Center(child: CircularProgressIndicator()),
                errorWidget: const Center(
                  child: Text(
                    'Не удалось загрузить фото',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: SafeArea(
                child: GlassIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Закрыть фото',
                  onTap: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.post.photos;
    final fallback = ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: campusArt(artFor(widget.post)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: urls.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => Semantics(
                button: true,
                label: 'Открыть фото ${i + 1} из ${urls.length}',
                child: GestureDetector(
                  onTap: () => _expand(urls[i]),
                  child: AppNetworkImage(
                    url: urls[i],
                    fit: BoxFit.cover,
                    placeholder: fallback,
                    errorWidget: fallback,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      if (urls.length > 1)
                        Text(
                          '${_index + 1} / ${urls.length}  ',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      const Icon(
                        Icons.open_in_full_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stats extends ConsumerWidget {
  const _Stats({required this.post});
  final Post post;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref
        .watch(feedProvider)
        .posts
        .firstWhere((p) => p.id == post.id, orElse: () => post);
    return Wrap(
      spacing: 10,
      children: [
        FactChip('${live.viewsCount}', icon: Icons.visibility_outlined),
        FactChip(
          '${live.favoritesCount}',
          icon: Icons.bookmark_outline_rounded,
        ),
      ],
    );
  }
}

class _FactsPanel extends StatelessWidget {
  const _FactsPanel({required this.post});
  final Post post;

  @override
  Widget build(BuildContext context) {
    final range = dateRange(post.startDate, post.endDate);
    final rows = <_Fact>[
      if (post.deadline != null)
        _Fact(
          Icons.hourglass_bottom_rounded,
          post.formInstantRegistration ? 'Регистрация до' : 'Приём заявок до',
          dateWithTime(post.deadline!),
        ),
      // «Проведение» — период самого события (может быть несколько дней).
      if (!post.isCareer && post.startDate != null)
        _Fact(
          Icons.event_rounded,
          'Проведение',
          range ?? dateWithTime(post.startDate!),
        ),
      if (post.campuses.isNotEmpty)
        _Fact(
          Icons.place_rounded,
          post.campuses.length > 1 ? 'Кампусы' : 'Кампус',
          post.campuses.map(Catalogs.campusTitle).join(', '),
        ),
      if (post.institutes.isNotEmpty)
        _Fact(
          Icons.school_rounded,
          'Для кого',
          post.institutes.map(Catalogs.instituteTitle).join(', '),
        ),
      if (post.directions.isNotEmpty)
        _Fact(Icons.explore_rounded, 'Направления', post.directions.join(', ')),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                Divider(height: 1, color: AppColors.separator(context)),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 22, color: scheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: AppText.caption.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 3),
                Text(value, style: AppText.body.copyWith(height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w800,
      letterSpacing: -.6,
    ),
  );
}

/// Организатор: карточка-ссылка на профиль организации.
class _Organizer extends StatelessWidget {
  const _Organizer({required this.post});
  final Post post;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Организация, иначе author_name (посты без организации из консоли).
    final name = post.authorLabel?.trim() ?? '';
    // Профиль открываем только для настоящей организации: author_name —
    // просто подпись без карточки в БД.
    final org = post.organization;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: AppColors.separator(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: org == null
            ? null
            : () =>
                  Navigator.of(context)
                      .push(appRoute(context, OrgScreen(organization: org))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _OrgAvatar(initial: name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Организатор не указан' : name,
                      style: AppText.headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      post.isPartner
                          ? 'Компания-партнёр'
                          : 'Подразделение вуза',
                      style: AppText.footnote.copyWith(
                        color: AppColors.secondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              if (org != null)
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.secondaryLight,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Аватар организатора — буква на нейтральной подложке.
///
/// Логотипы в данных пустые или внешние (placehold.co отдаёт 403), поэтому
/// серый квадрат на месте логотипа выглядел как баг. См. post_image.dart.
class _OrgAvatar extends StatelessWidget {
  const _OrgAvatar({required this.initial});
  final String initial;

  @override
  Widget build(BuildContext context) {
    const size = 44.0;
    final letter = initial.isEmpty
        ? '—'
        : initial.substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.placeholder(Theme.of(context).brightness),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: AppText.title.copyWith(
          color: AppColors.secondaryLight,
          fontSize: 19,
        ),
      ),
    );
  }
}

/// Кнопка отклика — в потоке контента, сразу за блоком организатора.
///
/// Раньше она была закреплена внизу экрана: панель перекрывала часть
/// контента, съедала высоту и создавала вторую зону внимания рядом
/// с описанием. На своём месте в потоке она читается как шаг сценария
/// «узнал, кто предлагает → откликнулся».
class _ApplyButton extends StatelessWidget {
  const _ApplyButton({
    required this.onTap,
    this.label = 'Перейти к регистрации',
    this.icon = Icons.open_in_new_rounded,
  });
  final VoidCallback onTap;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      label: Text(
        label,
        style: const TextStyle(fontFamily: 'Onest'),
        textAlign: TextAlign.center,
      ),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
        ),
      ),
    ),
  );
}

/// Описание поста: Markdown из консоли.
///
/// Консоль пишет описания в Markdown (**жирный**, списки, заголовки,
/// ссылки). Раньше поле было HTML-редактором и разметку приходилось
/// снимать; теперь рендерим честно. ponytail: без flutter_markdown —
/// свой рендер на ~80 строк держит стиль приложения.
class _Description extends StatelessWidget {
  const _Description({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(text: text);
  }
}
