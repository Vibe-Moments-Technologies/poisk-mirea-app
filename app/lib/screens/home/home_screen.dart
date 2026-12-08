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
                icon: Icons.search_rounded,
                tooltip: 'Поиск в каталоге',
                onTap: () => _catalog(true),
              ),
            ],
            onRefresh: _refreshAll,
            slivers: [
              if (banners.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: SpotlightGallery(
                      banners: banners,
                      active: _galleryVisible,
                      onOpenPost: _openByPublicId,
                      onOpenForm: _openFormById,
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
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                sliver: SliverList.separated(
                  itemCount: feed.loading ? 3 : posts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => feed.loading
                      ? const PostCardSkeleton()
                      : PostCard(
                          post: posts[i],
                          typeTitle: contentTypeTitle(types, posts[i].type),
                          onTap: () => _open(posts[i]),
                        ),
                ),
              ),
              if (!feed.loading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 24, pad, 32),
                    child: Column(
                      children: [
                        Text(
                          posts.isEmpty
                              ? 'Пока нет рекомендаций'
                              : 'Вы посмотрели подборку',
                          style: AppText.headline,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Все события, предложения и опросы — в каталоге.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _catalog,
                          child: const Text('Открыть каталог'),
                        ),
                      ],
                    ),
                  ),
                ),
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
