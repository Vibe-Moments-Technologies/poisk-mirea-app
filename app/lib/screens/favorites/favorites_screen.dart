import '../form/participation_screen.dart';
import '../../core/widgets/campus.dart';
import '../../core/widgets/screen_header.dart';
import '../../core/format.dart';
import '../catalog/catalog_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pinned_header_screen.dart';
import '../../core/widgets/post_card.dart';
import '../../data/app_analytics.dart';
import '../../data/form_history.dart';
import '../../state/providers.dart';
import '../post/post_detail_screen.dart';

class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key, this.showBack = false, this.onSearch});
  final bool showBack;
  final VoidCallback? onSearch;
  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(feedProvider.notifier).ensureLoaded();
    });
  }

  void _search() {
    if (widget.onSearch != null) {
      widget.onSearch!();
      return;
    }
    Navigator.of(context)
        .push(appRoute(context, const CatalogScreen(showBack: true)));
  }

  void _list(String title, Widget sliver) => Navigator.of(context).push(
    appRoute(
      context,
      Scaffold(
        body: PinnedHeaderScreen(
          title: title,
          showBack: true,
          slivers: [sliver],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ids = ref.watch(favoritesProvider);
    final feed = ref.watch(feedProvider);
    final all = ref.watch(formSubmissionsProvider);
    final byId = {for (final p in feed.posts) p.id: p};
    final posts = ids.map((id) => byId[id]).nonNulls.toList();
    final now = DateTime.now();
    final polls = all.where((s) => s.isSurvey).toList();
    final apps = all.where((s) => !s.isSurvey && !s.registered).toList();
    final events =
        all
            .where((s) => s.registered && !s.cancelled && !s.isPast(now))
            .toList()
          ..sort(
            (a, b) => (a.eventDate ?? DateTime(9999)).compareTo(
              b.eventDate ?? DateTime(9999),
            ),
          );
    final past = all
        .where((s) => s.registered && (s.cancelled || s.isPast(now)))
        .toList();
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);
    final colors = Theme.of(context).colorScheme;
    void history(String title, List<FormSubmission> values) =>
        _list(title, _FormsList(values));
    Widget line(String title, IconData icon, List<FormSubmission> values) =>
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: colors.primary),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${values.length}'),
              const Icon(Icons.chevron_right),
            ],
          ),
          onTap: () => history(title, values),
        );
    final empty = ids.isEmpty && all.isEmpty;
    return Scaffold(
      body: PinnedHeaderScreen(
        title: 'Моё',
        showBack: widget.showBack,
        actions: [
          if (!empty)
            HeaderAction(
              icon: Icons.search_rounded,
              tooltip: 'Поиск',
              onTap: _search,
            ),
        ],
        slivers: [
          if (empty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 24,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: campusArt('cat', size: 108),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Здесь пока пусто',
                        style: AppText.title,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Здесь будут ваши закладки, регистрации, заявки и ответы на опросы.',
                        textAlign: TextAlign.center,
                        style: AppText.body.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 22),
                      FilledButton.icon(
                        onPressed: _search,
                        icon: const Icon(Icons.search_rounded),
                        label: const Text('Открыть поиск'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (events.isNotEmpty)
                      _Ticket(
                        events.first,
                        onOpen:
                            events.first.canSync ||
                                byId[events.first.postId] == null
                            ? null
                            : () => Navigator.of(context).push(
                                appRoute(
                                  context,
                                  PostDetailScreen(
                                    post: byId[events.first.postId]!,
                                  ),
                                ),
                              ),
                      ),
                    if (events.length > 1)
                      line('Все мои события', Icons.event_outlined, events),
                    if (apps.isNotEmpty) ...[
                      if (events.isNotEmpty) const SizedBox(height: 14),
                      CampusHeading(
                        'Мои заявки',
                        action: 'Все · ${apps.length}',
                        onTap: () => history('Мои заявки', apps),
                      ),
                      _SubmissionCard(
                        submission: apps.first,
                        onTap: () =>
                            _FormsList._showAnswers(context, apps.first),
                      ),
                    ],
                    if (ids.isNotEmpty) ...[
                      if (events.isNotEmpty || apps.isNotEmpty)
                        const SizedBox(height: 14),
                      CampusHeading(
                        'Закладки',
                        action: 'Все · ${ids.length}',
                        onTap: () => _list('Закладки', const _FavoritesList()),
                      ),
                      if (posts.isEmpty && feed.loading)
                        const LinearProgressIndicator()
                      else if (posts.isEmpty)
                        TextButton(
                          onPressed: () =>
                              ref.read(feedProvider.notifier).refresh(),
                          child: const Text('Обновить закладки'),
                        ),
                      for (final p in posts.take(2))
                        PostCard(
                          post: p,
                          onTap: () => Navigator.of(
                            context,
                          ).push(appRoute(context, PostDetailScreen(post: p))),
                        ),
                    ],
                    if (past.isNotEmpty || polls.isNotEmpty)
                      const SizedBox(height: 16),
                    if (past.isNotEmpty) ...[
                      const Divider(height: 1),
                      line('История участия', Icons.history_rounded, past),
                    ],
                    if (polls.isNotEmpty) ...[
                      const Divider(height: 1),
                      line('Пройденные опросы', Icons.poll_outlined, polls),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Ticket extends StatelessWidget {
  const _Ticket(this.entry, {this.onOpen});
  final VoidCallback? onOpen;
  final FormSubmission entry;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xff304fbe),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen ?? () => _FormsList._showAnswers(context, entry),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Onest',
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: campusArt('fest', fit: BoxFit.contain),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      17,
                      17,
                      MediaQuery.sizeOf(context).width * .43,
                      19,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_rounded,
                              color: Color(0xffd4ffff),
                              size: 18,
                            ),
                            Text(
                              ' Я иду',
                              style: TextStyle(color: Color(0xffd4ffff)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Text(
                          entry.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            height: 1.13,
                            letterSpacing: -.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  for (var i = 0; i < 32; i++)
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 2),
                        child: Divider(color: Color(0x80ffffff), height: 1),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          if (entry.eventDate != null)
                            dateWithTime(entry.eventDate!),
                          if (entry.venue != null) entry.venue!,
                          if (entry.eventDate == null && entry.venue == null)
                            'Регистрация подтверждена',
                        ].join('  ·  '),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.white,
                      size: 18,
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
}

class _FavoritesList extends ConsumerWidget {
  const _FavoritesList();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(favoritesProvider);
    final feed = ref.watch(feedProvider);
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    // Порядок «сначала недавно добавленные» и без выделения приоритетных:
    // список и так собран студентом, а модераторская метка в нём — шум.
    final byId = {for (final p in feed.posts) p.id: p};
    final posts = [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];

    if (posts.isEmpty) {
      return const _EmptyTab(
        icon: Icons.star_border_rounded,
        title: 'Здесь пока пусто',
        text: 'Сохраняйте интересное — оно останется на устройстве',
      );
    }

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        pad,
        8,
        pad,
        AppInsets.scrollBottom(context),
      ),
      sliver: SliverList.separated(
        itemCount: posts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final post = posts[i];
          return Dismissible(
            key: ValueKey(post.id),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.danger,
              ),
            ),
            onDismissed: (_) {
              ref.read(favoritesProvider.notifier).toggle(post.id);
              ref.read(metricsProvider).registerFavorite(post.id, -1);
              AppAnalytics.event('favorite_removed', {
                'content_type': post.type,
                'origin': 'saved',
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Убрано из закладок'),
                  action: SnackBarAction(
                    label: 'Вернуть',
                    onPressed: () {
                      ref.read(favoritesProvider.notifier).toggle(post.id);
                      ref.read(metricsProvider).registerFavorite(post.id, 1);
                      AppAnalytics.event('favorite_added', {
                        'content_type': post.type,
                        'origin': 'saved',
                      });
                    },
                  ),
                ),
              );
            },
            child: PostCard(
              post: post,
              onTap: () =>
                  Navigator.of(context)
                      .push(appRoute(context, PostDetailScreen(post: post))),
            ),
          );
        },
      ),
    );
  }
}

/// Вкладка «Анкеты»: история отправленных опросников (файл на устройстве).
class _FormsList extends StatelessWidget {
  const _FormsList(this.submissions);
  final List<FormSubmission> submissions;

  @override
  Widget build(BuildContext context) {
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    if (submissions.isEmpty) {
      return const _EmptyTab(
        icon: Icons.assignment_outlined,
        title: 'Пока пусто',
        text: 'Здесь появятся записи после отправки формы',
      );
    }

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        pad,
        8,
        pad,
        AppInsets.scrollBottom(context),
      ),
      sliver: SliverList.separated(
        itemCount: submissions.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _SubmissionCard(
          submission: submissions[i],
          onTap: () => _showAnswers(context, submissions[i]),
        ),
      ),
    );
  }

  /// Снимок отправленных ответов: вопрос → ответ.
  ///
  /// Подписи вопросов — из снимка на момент отправки (questions),
  /// ответы — в человекочитаемом виде (bool → «Да»). Голые id и
  /// «true» показываться не должны.
  static void _showAnswers(BuildContext context, FormSubmission s) {
    if (s.canSync) {
      Navigator.of(context)
          .push(appRoute(context, ParticipationScreen(entry: s)));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            Text(s.formTitle, style: AppText.title),
            const SizedBox(height: 4),
            Text(
              _formDate(s.submittedAt),
              style: AppText.caption.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            for (final e in s.answers.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.questionLabel(e.key),
                      style: AppText.caption.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      FormSubmission.answerText(e.value),
                      style: AppText.body,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Дата+время для карточек и снимка: 03.11.2026 · 14:05.
String _formDate(DateTime dt) =>
    '${dt.day.toString().padLeft(2, '0')}.'
    '${dt.month.toString().padLeft(2, '0')}.'
    '${dt.year} · '
    '${dt.hour.toString().padLeft(2, '0')}:'
    '${dt.minute.toString().padLeft(2, '0')}';

/// Пустая вкладка: иконка + две строки.
class _EmptyTab extends StatelessWidget {
  const _EmptyTab({
    required this.icon,
    required this.title,
    required this.text,
  });
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 56,
                color: Theme.of(context).colorScheme.onSurfaceVariant
                    .withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              Text(title, style: AppText.headline),
              const SizedBox(height: 4),
              Text(
                text,
                textAlign: TextAlign.center,
                style: AppText.footnote.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Карточка отправленной анкеты: пост, анкета, дата, число ответов.
class _SubmissionCard extends StatelessWidget {
  const _SubmissionCard({required this.submission, required this.onTap});
  final FormSubmission submission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: AppColors.separator(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.task_alt_rounded, size: 28, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      submission.postTitle.isEmpty
                          ? submission.formTitle
                          : submission.postTitle,
                      style: AppText.headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${submission.statusLabel} · ${_formDate(submission.submittedAt)}',
                      style: AppText.caption.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
}
