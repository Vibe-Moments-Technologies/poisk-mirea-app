import '../../core/widgets/campus.dart';
import '../../core/format.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pinned_header_screen.dart';
import '../../core/widgets/post_card.dart';
import '../../core/widgets/screen_header.dart';
import '../../core/widgets/spotlight_gallery.dart';
import '../../data/content_type.dart';
import '../../data/models.dart';
import '../../state/feed_query.dart';
import '../../state/providers.dart';
import '../form/form_screen.dart';
import '../post/post_detail_screen.dart';
import '../catalog/catalog_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.onOpenCatalog});
  final void Function(bool search)? onOpenCatalog;
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _agenda = false;
  bool _galleryVisible = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(feedQueryProvider.notifier).set(const FeedQuery());
    });
  }

  void _catalog([bool search = false]) {
    if (widget.onOpenCatalog != null) {
      widget.onOpenCatalog!(search);
    } else {
      Navigator.of(context).push(
        appRoute(context, CatalogScreen(startSearch: search, showBack: true)),
      );
    }
  }

  Future<void> _refreshAll() async {
    ref.invalidate(spotlightProvider);
    ref.invalidate(contentTypesProvider);
    await ref.read(feedNotifierProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (previous, next) {
      if (previous != next) ref.read(feedNotifierProvider.notifier).refresh();
    });
    final feed = ref.watch(feedNotifierProvider);
    final banners = ref.watch(spotlightProvider);
    final types =
        ref.watch(contentTypesProvider).value ?? fallbackContentTypes();
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);
    final posts = feed.posts
        .where((p) => p.type != 'survey' && !p.isArchived)
        .toList();
    final last = DateTime(9999);
    DateTime day(Post p) => DateUtils.dateOnly(p.agendaDate ?? last);
    if (_agenda) {
      posts.sort(
        (a, b) => (a.agendaDate ?? last).compareTo(b.agendaDate ?? last),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical) {
            final visible = notification.metrics.pixels < 240;
            if (visible != _galleryVisible) {
              setState(() => _galleryVisible = visible);
            }
          }
          return false;
        },
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: PinnedHeaderScreen(
            title: 'Лента',
            actions: [
              HeaderAction(
                icon: _agenda
                    ? Icons.view_agenda_outlined
                    : Icons.calendar_month_outlined,
                tooltip: _agenda ? 'Афиша' : 'По дням',
                onTap: () => setState(() => _agenda = !_agenda),
              ),
              HeaderAction(
                icon: Icons.search_rounded,
                tooltip: 'Поиск',
                onTap: () => _catalog(true),
              ),
            ],
            onRefresh: _refreshAll,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 10, horizontal: pad),
                  child: banners.isEmpty
                      ? Material(
                          clipBehavior: Clip.antiAlias,
                          borderRadius: BorderRadius.circular(19),
                          color: const Color(0xff3258b1),
                          child: Ink.image(
                            image: const AssetImage('assets/campus/fest.png'),
                            fit: BoxFit.cover,
                            child: InkWell(
                              onTap: _catalog,
                              child: Container(
                                constraints: BoxConstraints(
                                  minHeight: _agenda ? 140 : 186,
                                ),
                                padding: const EdgeInsets.all(20),
                                alignment: Alignment.centerLeft,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'РТУ МИРЭА',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 11),
                                    Text(
                                      'Афиша\nкампуса',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: _agenda ? 26 : 34,
                                        height: 1.02,
                                        letterSpacing: -1.1,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 11),
                                    const Text(
                                      'Смотреть  →',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        )
                      : SpotlightGallery(
                          banners: banners,
                          active: _galleryVisible,
                          onOpenPost: _openByPublicId,
                          onOpenForm: _openFormById,
                        ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: CampusHeading(
                    _agenda ? 'По дням' : 'Для вас',
                    action: 'Все предложения',
                    onTap: _catalog,
                  ),
                ),
              ),
              if (feed.offline)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(pad),
                    child: const Text(
                      'Не удалось обновить ленту. Потяните вниз, чтобы повторить.',
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
                sliver: SliverList.separated(
                  itemCount: feed.loading ? 3 : posts.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: .55),
                  ),
                  itemBuilder: (_, i) => feed.loading
                      ? const PostCardSkeleton()
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_agenda)
                              SizedBox(
                                width: 54,
                                child:
                                    i > 0 && day(posts[i]) == day(posts[i - 1])
                                    ? null
                                    : Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: Column(
                                          children: [
                                            Text(
                                              day(posts[i]) == last
                                                  ? '–'
                                                  : '${day(posts[i]).day}',
                                              style: AppText.largeTitle
                                                  .copyWith(
                                                    color: colors.primary,
                                                    height: 1.1,
                                                  ),
                                            ),
                                            Text(
                                              day(posts[i]) == last
                                                  ? 'Без даты'
                                                  : dateShort(day(posts[i]))
                                                        .split(' ')
                                                        .last,
                                              style: AppText.caption.copyWith(
                                                color: colors.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                              ),
                            Expanded(
                              child: PostCard(
                                agenda: _agenda,
                                post: posts[i],
                                typeTitle: contentTypeTitle(
                                  types,
                                  posts[i].type,
                                ),
                                onTap: () => _open(posts[i]),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (!feed.loading && posts.isEmpty)
                const SliverToBoxAdapter(
                  child: Center(child: Text('Пока нет рекомендаций')),
                ),
              if (!feed.loading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
                    child: Material(
                      color: colors.primaryContainer.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(20),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                        leading: Icon(Icons.layers_outlined, color: colors.primary),
                        title: const Text('Больше предложений', style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Открыть весь каталог'),
                        trailing: Icon(Icons.arrow_forward_rounded, color: colors.primary),
                        onTap: _catalog,
                      ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }

  bool _opening = false;

  Future<void> _open(Post post) async {
    if (_opening) return;
    _opening = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      if (post.type == 'survey' && post.form != null) {
        ref.read(localStoreProvider).markFormOpened(post.form!.id);
        if (!mounted) return;
        await Navigator.of(context).push(
          appRoute(
            context,
            FormScreen(
              form: post.form!,
              postId: post.id,
              postTitle: post.title,
            ),
          ),
        );
        if (mounted) setState(() {});
        return;
      }
      await Navigator.of(context)
          .push(appRoute(context, PostDetailScreen(post: post)));
      if (mounted) setState(() {});
    } finally {
      _opening = false;
    }
  }

  /// Баннер с пост-ссылкой (post:XXXXXX): пост ищется по публичному
  /// номеру и открывается стандартным экраном деталей.
  Future<void> _openByPublicId(String publicId) async {
    if (_opening) return;
    _opening = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      final repo = ref.read(postsRepoProvider);
      final post = await repo.fetchPostByPublicId(publicId);
      if (!mounted) return;
      if (post == null) {
        final offline = repo.isOffline;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              offline
                  ? 'Нет соединения — попробуйте ещё раз'
                  : 'Пост $publicId не найден',
            ),
          ),
        );
        return;
      }
      await Navigator.of(context)
          .push(appRoute(context, PostDetailScreen(post: post)));
      if (mounted) setState(() {});
    } finally {
      _opening = false;
    }
  }

  /// Баннер с анкетой-ссылкой (link_form = form_id): опросник ищется
  /// по публичному номеру и открывается СРАЗУ, без карточки поста.
  Future<void> _openFormById(String formId) async {
    if (_opening) return;
    _opening = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      final repo = ref.read(postsRepoProvider);
      final form = await repo.fetchFormByPublicId(formId);
      if (!mounted) return;
      if (form == null) {
        final offline = repo.isOffline;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              offline
                  ? 'Нет соединения — попробуйте ещё раз'
                  : 'Анкета $formId не найдена',
            ),
          ),
        );
        return;
      }
      if (!form.isSurveyKind) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Откройте заявку из карточки события или вакансии.'),
          ),
        );
        return;
      }
      ref.read(localStoreProvider).markFormOpened(form.id);
      if (!mounted) return;
      await Navigator.of(context)
          .push(appRoute(context, FormScreen(form: form)));
      if (mounted) setState(() {});
    } finally {
      _opening = false;
    }
  }
}

/// Полоса активных фильтров под вкладками: показывает, что лента
/// отфильтрована, и даёт быстрый сброс.
