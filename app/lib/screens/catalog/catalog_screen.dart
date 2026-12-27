import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pinned_header_screen.dart';
import '../../core/widgets/campus.dart';
import '../../core/widgets/post_card.dart';
import '../../core/widgets/survey_card.dart';
import '../../data/app_analytics.dart';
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
    this.bottomBar,
    this.showBack = false,
  });
  final Widget? bottomBar;
  final bool startSearch;
  final bool showBack;
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  late FeedFilters _filters;
  late final TextEditingController _search;
  final _focus = FocusNode();
  bool _expanded = false;
  int? _topic;
  String _order = 'По дате';
  static const _topics = [
    ('Карьера', 'case', 0xffc9dcff, 'карьер|стажиров|ваканси|работодател'),
    ('Спорт', 'hoop', 0xffffdbbe, 'спорт|турнир|баскет|футбол|забег'),
    (
      'Творчество',
      'vinyl',
      0xffdbd4ff,
      'творч|музык|фестив|концерт|дизайн|искусств',
    ),
    ('Наука', 'orbit', 0xffb4e9ef, 'наук|науч|исследован|конференц|лаборатор'),
    (
      'IT',
      'pc',
      0xffc1efd9,
      r'\bit\b|хакатон|разработ|программ|кибер|информацион',
    ),
    ('Кампус', 'campus', 0xffffedac, 'кампус|университет|мирэа|студен'),
    ('Волонтёрство', 'love', 0xffffd4d9, 'волонт|добровол|благотвор'),
  ];
  List<Post> get _inTopic {
    final index = _topic;
    if (index == null) return _posts;
    final pattern = RegExp(_topics[index].$4, caseSensitive: false);
    return _posts
        .where(
          (p) =>
              index == 0 && p.isCareer ||
              pattern.hasMatch(
                [p.title, p.description, ...p.directions, ...p.tags].join(' '),
              ),
        )
        .toList();
  }

  void _submit(String value) {
    _debounce?.cancel();
    final q = value.trim();
    final store = ref.read(localStoreProvider);
    if (q.isNotEmpty) {
      store.saveSearches([
        q,
        ...store.recentSearches.where(
          (x) => x.toLowerCase() != q.toLowerCase(),
        ),
      ]);
    }
    _focus.unfocus();
    setState(() {
      _search.text = q;
      _filters = _filters.copyWith(query: q);
    });
  }

  void _reset() {
    _debounce?.cancel();
    final reload = _filters.showArchived;
    setState(() {
      _filters = const FeedFilters();
      _search.clear();
      _topic = null;
      _order = 'По дате';
    });
    _save();
    if (reload) _load();
  }

  void _openSearch() {
    AppAnalytics.event('search_opened', {'origin': 'catalog'});
    _focus.requestFocus();
  }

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
        : FeedFilters.fromJson(saved).copyWith(query: '');
    _search = TextEditingController(text: _filters.query);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
      if (widget.startSearch) _openSearch();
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

  void _save() => ref
      .read(localStoreProvider)
      .saveCatalogState(_filters.copyWith(query: '').toJson());
  void _query(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _filters = _filters.copyWith(query: query));
    });
  }

  Future<void> _filter() async {
    AppAnalytics.event('catalog_filters_opened');
    FocusManager.instance.primaryFocus?.unfocus();
    _debounce?.cancel();
    setState(() => _filters = _filters.copyWith(query: _search.text));
    _save();
    final result = await Navigator.of(context).push<FeedFilters>(
      appRoute(
        context,
        CatalogFiltersScreen(
          initial: _filters,
          posts: _inTopic,
          forms: _topic != null
              ? const []
              : ref.read(surveyFormsProvider).value ?? const [],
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
    ref.listen(catalogSearchProvider, (_, _) => _openSearch());
    final formsState = ref.watch(surveyFormsProvider);
    final forms = (formsState.value ?? <FormDefinition>[])
        .where((f) => _topic == null && matchesSurveyFilters(f, _filters))
        .toList();
    final posts = applyFilters(
      _inTopic.where((p) => p.type != 'survey').toList(),
      _filters,
    );
    final types =
        ref.watch(contentTypesProvider).value ?? fallbackContentTypes();
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    final active = _filters
        .copyWith(query: '', sortByPopularity: false)
        .activeCount;
    final explore =
        active == 0 && _filters.query.trim().isEmpty && _topic == null;
    final colors = Theme.of(context).colorScheme;
    final store = ref.watch(localStoreProvider);
    final results =
        <({String title, DateTime? date, DateTime? deadline, Object value})>[
          for (final p in posts)
            (
              title: p.title,
              date: p.agendaDate,
              deadline: p.deadline,
              value: p,
            ),
          for (final f in forms)
            (
              title: f.title,
              date: f.isFinished ? null : f.endDate,
              deadline: f.isFinished ? null : f.endDate,
              value: f,
            ),
        ];
    final order = _filters.sortByPopularity ? 'Популярные' : _order;
    final last = DateTime(9999);
    if (!_filters.sortByPopularity) {
      results.sort(
        (a, b) => switch (order) {
          'По названию' => a.title.toLowerCase().compareTo(
            b.title.toLowerCase(),
          ),
          'По сроку подачи' => (a.deadline ?? last).compareTo(
            b.deadline ?? last,
          ),
          _ => (a.date ?? last).compareTo(b.date ?? last),
        },
      );
    }
    return Scaffold(
      bottomNavigationBar: widget.bottomBar,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: PinnedHeaderScreen(
          title: 'Поиск',
          showBack: widget.showBack,
          onRefresh: _refresh,
          actions: [
            TextButton.icon(
              onPressed: _filter,
              icon: campusIcon('filter', colors.primary, size: 19),
              label: Text(active == 0 ? 'Фильтры' : 'Фильтры · $active'),
            ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _search,
                      focusNode: _focus,
                      onChanged: _query,
                      onSubmitted: _submit,
                      textInputAction: TextInputAction.search,
                      maxLength: 64,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Событие, вакансия, навык',
                        filled: true,
                        fillColor: colors.surfaceContainer,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide.none,
                        ),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(13),
                          child: campusIcon(
                            'search',
                            colors.onSurfaceVariant,
                            size: 20,
                          ),
                        ),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Очистить поиск',
                                icon: const Icon(Icons.close),
                                onPressed: () => _submit(''),
                              ),
                      ),
                    ),
                    if (explore) ...[
                      for (final q in store.recentSearches)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.history, size: 20),
                          title: Text(
                            q,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _submit(q),
                          trailing: IconButton(
                            tooltip: 'Удалить запрос',
                            onPressed: () {
                              store.saveSearches(
                                store.recentSearches.where((x) => x != q),
                              );
                              setState(() {});
                            },
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ),
                      const SizedBox(height: 8),
                      CampusHeading(
                        'Темы',
                        action: _expanded ? 'Свернуть' : 'Все темы',
                        icon: _expanded
                            ? Icons.expand_less
                            : Icons.arrow_forward_rounded,
                        onTap: () => setState(() => _expanded = !_expanded),
                      ),
                      LayoutBuilder(
                        builder: (context, box) => Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final (i, t)
                                in _topics
                                    .take(_expanded ? _topics.length : 6)
                                    .indexed)
                              SizedBox(
                                width: (box.maxWidth - 10) / 2,
                                height: 70,
                                child: Material(
                                  color: Color(t.$3),
                                  clipBehavior: Clip.antiAlias,
                                  borderRadius: BorderRadius.circular(15),
                                  child: InkWell(
                                    onTap: () {
                                      _focus.unfocus();
                                      setState(() => _topic = i);
                                    },
                                    child: Stack(
                                      children: [
                                        Positioned(
                                          right: -4,
                                          bottom: -9,
                                          child: campusArt(t.$2, size: 71),
                                        ),
                                        Positioned(
                                          top: 10,
                                          left: 11,
                                          right: 12,
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                t.$1,
                                                style: const TextStyle(
                                                  color: Color(0xff192641),
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: -.4,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      const CampusHeading('Часто ищут'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        children: [
                          for (final word in [
                            'Стажировки',
                            'Хакатоны',
                            'Онлайн',
                          ])
                            TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: colors.surfaceContainer,
                                foregroundColor: colors.onSurface,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                ),
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () => _submit(word),
                              child: Text(
                                word,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ] else
                      Wrap(
                        spacing: 6,
                        children: [
                          if (_topic != null)
                            InputChip(
                              label: Text(_topics[_topic!].$1),
                              onDeleted: () => setState(() => _topic = null),
                            ),
                          if (active > 0)
                            ActionChip(
                              label: Text('Фильтров · $active'),
                              onPressed: _filter,
                            ),
                          TextButton(
                            onPressed: _reset,
                            child: const Text('Сбросить'),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    CampusHeading(
                      explore
                          ? 'Все предложения'
                          : 'Найдено · ${results.length}',
                      action: order,
                      icon: Icons.swap_vert_rounded,
                      onTap: () async {
                        final choice = await showModalBottomSheet<String>(
                          context: context,
                          showDragHandle: true,
                          builder: (ctx) => SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final v in [
                                  'По дате',
                                  'По названию',
                                  'По сроку подачи',
                                  'Популярные',
                                ])
                                  ListTile(
                                    title: Text(v),
                                    trailing: order == v
                                        ? Icon(
                                            Icons.check,
                                            color: colors.primary,
                                          )
                                        : null,
                                    onTap: () => Navigator.pop(ctx, v),
                                  ),
                              ],
                            ),
                          ),
                        );
                        if (choice != null && mounted) {
                          setState(() {
                            _order = choice == 'Популярные'
                                ? 'По дате'
                                : choice;
                            _filters = _filters.copyWith(
                              sortByPopularity: choice == 'Популярные',
                            );
                          });
                          _save();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (_failed || formsState.hasError)
              SliverToBoxAdapter(
                child: TextButton(
                  onPressed: _refresh,
                  child: const Text('Часть данных недоступна. Повторить'),
                ),
              ),
            if (_loading || formsState.isLoading)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              sliver: SliverList.separated(
                itemCount: results.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: .5),
                ),
                itemBuilder: (_, i) {
                  final item = results[i].value;
                  if (item is FormDefinition) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: SurveyCard(form: item),
                    );
                  }
                  final post = item as Post;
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
                results.isEmpty)
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    const Text('Ничего не найдено'),
                    TextButton(
                      onPressed: _reset,
                      child: const Text('Показать всё'),
                    ),
                  ],
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}
