import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pinned_header_screen.dart';
import '../../core/widgets/screen_header.dart';
import '../../core/widgets/post_card.dart';
import '../../core/widgets/survey_card.dart';
import '../../data/models.dart';
import '../../data/content_type.dart';
import '../../state/feed_filters.dart';
import '../../state/navigation_state.dart';
import '../../state/providers.dart';
import '../post/post_detail_screen.dart';
import 'catalog_filters_screen.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({
    super.key,
    this.startSearch = false,
    this.showBack = false,
  });
  final bool startSearch;
  final bool showBack;
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  late FeedFilters _filters;
  late final TextEditingController _search;
  final _focus = FocusNode();
  Timer? _debounce;
  List<Post> _posts = [];
  bool _loading = true;
  bool _failed = false;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(localStoreProvider).catalogState;
    _filters = saved == null
        ? const FeedFilters()
        : FeedFilters.fromJson(saved);
    _search = TextEditingController(text: _filters.query);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
      if (widget.startSearch) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final posts = await ref
          .read(postsRepoProvider)
          .fetchFeed(tab: 'all', showArchived: _filters.showArchived);
      if (mounted && id == _loadId) {
        setState(() {
          _posts = posts;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted && id == _loadId) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _save() =>
      ref.read(localStoreProvider).saveCatalogState(_filters.toJson());
  void _query(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _filters = _filters.copyWith(query: query));
      _save();
    });
  }

  Future<void> _filter() async {
    _focus.unfocus();
    _debounce?.cancel();
    setState(() => _filters = _filters.copyWith(query: _search.text));
    _save();
    final result = await Navigator.of(context).push<FeedFilters>(
      appRoute(
        context,
        CatalogFiltersScreen(
          initial: _filters,
          posts: _posts,
          forms: ref.read(surveyFormsProvider).value ?? const [],
        ),
      ),
    );
    if (!mounted || result == null) return;
    final reload = result.showArchived != _filters.showArchived;
    setState(() => _filters = result);
    _save();
    if (reload) await _load();
  }

  Future<void> _refresh() async {
    ref.invalidate(surveyFormsProvider);
    ref.invalidate(contentTypesProvider);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(catalogSearchProvider, (_, _) => _focus.requestFocus());
    final formsState = ref.watch(surveyFormsProvider);
    final forms = (formsState.value ?? <FormDefinition>[])
        .where((f) => matchesSurveyFilters(f, _filters))
        .toList();
    final posts = applyFilters(
      _posts.where((p) => p.type != 'survey').toList(),
      _filters,
    );
    final types =
        ref.watch(contentTypesProvider).value ?? fallbackContentTypes();
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);
    final active = _filters.copyWith(query: '').activeCount;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: PinnedHeaderScreen(
          title: 'Каталог',
          showBack: widget.showBack,
          onRefresh: _refresh,
          actions: [
            HeaderAction(
              icon: Icons.tune_rounded,
              tooltip: 'Фильтры',
              active: active > 0,
              onTap: _filter,
            ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 12),
                child: TextField(
                  controller: _search,
                  focusNode: _focus,
                  onChanged: _query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (value) {
                    _debounce?.cancel();
                    setState(() => _filters = _filters.copyWith(query: value));
                    _save();
                    _focus.unfocus();
                  },
                  onTapOutside: (_) => _focus.unfocus(),
                  decoration: InputDecoration(
                    hintText: 'События, вакансии, опросы',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _search,
                      builder: (_, value, _) => value.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: 'Очистить поиск',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _search.clear();
                                _query('');
                              },
                            ),
                    ),
                  ),
                ),
              ),
            ),
            if (active > 0)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: Row(
                    children: [
                      Expanded(child: Text('Фильтров: $active')),
                      TextButton(
                        onPressed: () {
                          final reload = _filters.showArchived;
                          setState(
                            () => _filters = FeedFilters(query: _search.text),
                          );
                          _save();
                          if (reload) _load();
                        },
                        child: const Text('Сбросить'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_failed)
              SliverToBoxAdapter(
                child: TextButton(
                  onPressed: _load,
                  child: const Text('Не удалось загрузить каталог. Повторить'),
                ),
              ),
            if (_loading)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            if (!_loading)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                  child: Text(
                    'Найдено: ${posts.length + forms.length}',
                    style: AppText.footnote,
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              sliver: SliverList.separated(
                itemCount: posts.length + forms.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  if (i >= posts.length) {
                    return SurveyCard(form: forms[i - posts.length]);
                  }
                  final post = posts[i];
                  return PostCard(
                    post: post,
                    typeTitle: contentTypeTitle(types, post.type),
                    onTap: () {
                      _focus.unfocus();
                      Navigator.of(
                        context,
                      ).push(appRoute(context, PostDetailScreen(post: post)));
                    },
                  );
                },
              ),
            ),
            if (!_loading &&
                !_failed &&
                !formsState.isLoading &&
                posts.isEmpty &&
                forms.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Ничего не найдено. Измените запрос или сбросьте фильтры.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}
