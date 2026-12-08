import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_route.dart';
import '../../core/format.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/collapsible_section.dart';
import '../../core/widgets/filter_sheet.dart';
import '../../core/widgets/list_tail.dart';
import '../../core/widgets/pinned_header_screen.dart';
import '../../core/widgets/post_card.dart';
import '../../core/widgets/reveal_on_mount.dart';
import '../../core/widgets/screen_header.dart';
import '../../core/widgets/search_overlay.dart';
import '../../core/widgets/spotlight_gallery.dart';
import '../../data/app_http_client.dart';
import '../../data/catalogs.dart';
import '../../data/local_store.dart';
import '../../data/models.dart';
import '../../data/content_type.dart';
import '../../data/interest_option.dart';
import '../../state/feed_filters.dart';
import '../../state/feed_query.dart';
import '../../state/providers.dart';
import '../form/form_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../post/post_detail_screen.dart';

/// Главная — шаблон для остальных страниц:
/// закреплённая шапка + вкладки, контент прокручивается под ними.
///
/// Вкладки: «Для вас» (персональная подборка) / «Все» / «От вуза» /
/// «Партнёры». Лента запрашивается по действию: смена вкладки, поиск,
/// фильтры — а не выкачивается целиком на старте.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _tab = 'foryou';
  String _section = 'events';
  FeedFilters _filters = const FeedFilters();

  bool _searchOpen = false;
  String _query = '';
  final _search = TextEditingController();

  /// Показано карточек в ленте: грузим по 5, дальше — по мере прокрутки.
  ///
  /// «Бесконечная» лента на самом деле пагинируется на клиенте: сервер
  /// отдаёт всё (perPage=200), но показываем порциями — список длинный,
  /// и разом отрисовывать 50+ карточек бессмысленно. Сбрасывается при
  /// смене вкладки/фильтров/поиска.
  int _visibleCount = 10;

  static const _tabs = <(String, String)>[
    ('events', 'События'),
    ('career', 'Карьера'),
    ('surveys', 'Опросы'),
  ];

  List<ContentType> get _contentTypes =>
    ref.read(contentTypesProvider).value ?? fallbackContentTypes();
  Set<String> _sectionTypes() => sectionContentTypes(_contentTypes, _section);

  /// Запрос по действию: параметры изменились — идём на сервер.
  ///
  /// Типы/поиск/архив фильтрует PocketBase; теги, институт, кампус и
  /// формат применяются поверх ответа на клиенте (applyFilters).
  void _reload() {
    // Новая выборка — показ карточек с начала.
    _visibleCount = 10;
    if (_section == 'surveys') return;
    ref.read(feedQueryProvider.notifier).set(
          FeedQuery(
            tab: _tab,
            filters: FeedFiltersLite(
              query: _query,
              types: _filters.types.isEmpty ? _sectionTypes() : _filters.types.intersection(_sectionTypes()),
              showArchived: _filters.showArchived,
            ),
          ),
        );
  }

  /// Посты ленты с клиентскими фильтрами поверх серверного ответа.
  List<Post> _clientFiltered(List<Post> posts) =>
      applyFilters(posts.where((p) => _sectionTypes().contains(p.type)).toList(), _filters,
        preserveOrder: _tab == 'foryou');

  /// Вкладка «Опросы»: формы kind = survey/anon_survey из БД.
  ///
  /// Это НЕ посты: опросы живут без карточки (контракт 6.4 справки),
  /// вход — этот список. Просроченные (end_date прошла) убираются —
  /// архив; закрытые вручную остаются с бейджем: у них есть итог,
  /// который интересно посмотреть. Анонимность — метка на карточке,
  /// ответы блокируются по formId (повтор — снэкбар от сервера).
  List<Widget> _surveySlivers(double pad) {
    final surveys = ref.watch(surveyFormsProvider);
    final forms = (surveys.value ?? const <FormDefinition>[])
        .where((f) => !f.isExpired && ('${f.title} ${f.authorName ?? ''}').toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return [
      if (surveys.isLoading)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
          sliver: SliverList.separated(
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, _) => const PostCardSkeleton(),
          ),
        )
      else if (forms.isEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 24, pad, 0),
          sliver: const SliverToBoxAdapter(
            child: ListTail(isEmpty: true, footer: 'Активных опросов нет'),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
          sliver: SliverList.separated(
            itemCount: forms.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _SurveyCard(form: forms[i]),
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, AppInsets.scrollBottom(context)),
          child: const SizedBox.shrink(),
        ),
      ),
    ];
  }

  void _closeSearch() {
    // снять фокус: иначе клавиатура остаётся висеть поверх закрытого поля
    closeSearch();
    setState(() {
      _searchOpen = false;
      _query = '';
      _search.clear();
    });
    _reload();
  }

  @override
  void initState() {
    super.initState();
    // Первый запрос — открытие главной. Дальше только по действию.
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _reload(); });
    ref.read(contentTypesProvider.future).then((_) {
      if (mounted) { setState(() {}); _reload(); }
    });
  }

  /// Полное обновление главной (pull-to-refresh): лента, витрина
  /// баннеров, опросы и справочники — всё, что живёт в провайдерах.
  /// Раньше свайп обновлял только посты: правки баннеров и форм в
  /// консоли не появлялись до перезапуска приложения.
  Future<void> _refreshAll() async {
    ref.invalidate(spotlightProvider);
    ref.invalidate(surveyFormsProvider);
    ref.invalidate(onboardingCatalogProvider);
    ref.invalidate(interestsProvider);
    ref.invalidate(contentTypesProvider);
    await ref.read(contentTypesProvider.future);
    _reload();
    await ref.read(feedNotifierProvider.notifier).refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (previous, next) {
      if (previous != next && _tab == 'foryou' && _section != 'surveys') {
        ref.read(feedNotifierProvider.notifier).refresh();
      }
    });
    final contentTypes = ref.watch(contentTypesProvider).value ?? fallbackContentTypes();
    final feed = ref.watch(feedNotifierProvider);
    final profile = ref.watch(profileProvider);
    final banners = ref.watch(spotlightProvider);
    final pad = AppInsets.horizontal(MediaQuery.sizeOf(context).width);

    // Пустой профиль: лента — ровно ПЯТЬ карточек (плюс карточка-
    // приглашение настроить профиль): дальше листать нечего, смысл
    // ленты появляется после опроса. Настроенный: 5 + подгрузка по 5.
    final limit = _visibleCount;

    // Посты ленты с клиентскими фильтрами поверх серверного ответа,
    // показанные порционно (догрузка по 5 при прокрутке).
    final posts = _clientFiltered(feed.posts).take(limit).toList();
    final totalPosts = _clientFiltered(feed.posts).length;

    return Scaffold(
      // Поиск лежит поверх ленты, поэтому экран — Stack: поле затемняет
      // контент под собой, а не весь экран целиком.
      body: Stack(
        children: [
          RefreshIndicator(
            // Свайп сверху вниз обновляет ВСЁ на главной: ленту постов,
            // витрину баннеров и опросы — «изменения в БД появились после
            // перезапуска» значило, что провайдеры форм/баннеров жили
            // со старыми данными до перезапуска.
            onRefresh: _refreshAll,
            child: PinnedHeaderScreen(
              title: 'Жизнь ИКБ',
              actions: [
                if (_tab != 'survey') HeaderAction(
                  icon: Icons.tune_rounded,
                  tooltip: 'Фильтры',
                  active: _filters.activeCount > 0,
                  onTap: _openFilters,
                ),
                HeaderAction(
                  icon: Icons.search_rounded,
                  tooltip: 'Поиск',
                  onTap: () => setState(() => _searchOpen = true),
                ),
              ],
              tabs: PinnedTabStrip(
                segments: _tabs,
                selected: _section,
                onSelected: (id) {
                  setState(() { _section = id; _tab = id == 'surveys' ? 'survey' : 'foryou'; _filters = const FeedFilters(); });
                  _reload();
                },
              ),
              onRefresh: _refreshAll,
              slivers: [
                if (_tab != 'survey')
                  SliverToBoxAdapter(child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                    child: Wrap(spacing: 8, children: [
                      for (final mode in const [('foryou', 'Для вас'), ('all', 'Все')])
                        ChoiceChip(label: Text(mode.$2), selected: _tab == mode.$1,
                          onSelected: (_) { setState(() => _tab = mode.$1); _reload(); }),
                    ]),
                  )),
                if (feed.offline)
                  const SliverToBoxAdapter(child: _OfflineBanner()),
                if (banners.isNotEmpty && _section == 'events' && _query.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
                      child: SpotlightGallery(
                        banners: banners,
                        onOpenPost: _openByPublicId,
                        onOpenForm: _openFormById,
                      ),
                    ),
                  ),
                // Вкладка «Опросы»: не посты, а формы из БД (kind =
                // survey/anon_survey). Живут без карточки поста.
                if (_tab == 'survey') ..._surveySlivers(pad),
                if (_tab != 'survey' && _filters.activeCount > 0)
                  SliverToBoxAdapter(
                    child: _ActiveFiltersBar(
                      filters: _filters,
                      onClear: () {
                        setState(() => _filters = const FeedFilters());
                        _reload();
                      },
                    ),
                  ),
                // Лента постов — на вкладках «Для вас»/«Все». «Опросы»
                // рисует свой список форм (_surveySlivers выше).
                if (_tab != 'survey')
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                    sliver: feed.loading
                        ? SliverList.separated(
                            itemCount: 4,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, _) => const PostCardSkeleton(),
                          )
                        : SliverList.separated(
                          // Приглашение настроить профиль — первой карточкой
                          // ЛЕНТЫ (не баннером над ней): на уровне постов.
                          itemCount: posts.length +
                              (!profile.hasAnswers && _tab == 'foryou' ? 1 : 0),
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            if (!profile.hasAnswers &&
                                _tab == 'foryou' &&
                                i == 0) {
                              return const _PromptProfile(profile: null);
                            }
                            final postIndex =
                                i - (!profile.hasAnswers && _tab == 'foryou' ? 1 : 0);
                            final pItem = posts[postIndex];
                            return RevealOnMount(
                              child: PostCard(
                                post: pItem,
                                typeTitle: contentTypeTitle(contentTypes, pItem.type),
                                onTap: () => _open(pItem),
                              ),
                            );
                          },
                        ),
                  ),
                // Догрузка по 5 (только настроенной ленте): пустой профиль
                // видит пять карточек и CTA «настроить» — листать дальше
                // Догрузка по 5 (только настроенной ленте): пустой профиль
                // видит пять карточек и CTA «настроить» — листать дальше
                // нечего, персонализация и делает ленту.
                if (_tab != 'survey' &&
                    !feed.loading &&
                    posts.length < totalPosts)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
                    sliver: SliverToBoxAdapter(
                      child: _LoadMoreCard(
                        onLoad: () =>
                            setState(() => _visibleCount = totalPosts.clamp(
                              _visibleCount,
                              _visibleCount + 5,
                            )),
                      ),
                    ),
                  ),
                // Хвост ленты: в «Для вас» — карточка-CTA
                // «Это всё» размером с обычную карточку; во «Все» — только
                // строка-подпись о конце списка. Пустой профиль видит
                // пять карточек — хвост показывает способ открыть все.
                if (_tab != 'survey' &&
                    !feed.loading &&
                    posts.isNotEmpty &&
                    (posts.length == totalPosts)) ...[
                  if (_tab != 'all')
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
                      sliver: SliverToBoxAdapter(
                        child: _AllPostsCta(
                          onTap: () {
                            setState(() => _tab = 'all');
                            _reload();
                          },
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
                      sliver: SliverToBoxAdapter(
                        child: const ListTail(
                          isEmpty: false,
                          footer: 'Это всё — новых записей больше нет',
                        ),
                      ),
                    ),
                ],
                if (_tab != 'survey')
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        pad,
                        16,
                        pad,
                        AppInsets.scrollBottom(context),
                      ),
                      child: feed.loading
                          ? const SizedBox.shrink()
                          : (posts.isEmpty
                              ? const ListTail(isEmpty: true)
                              : const SizedBox.shrink()),
                    ),
                  ),
              ],
            ),
          ),
          SearchOverlay(
            open: _searchOpen,
            controller: _search,
            onChanged: (v) {
              setState(() => _query = v);
            },
            onClose: _closeSearch,
            onSubmitted: (v) {
              setState(() => _query = v);
              _reload();
            },
          ),
        ],
      ),
    );
  }

  /// Смена фильтров открывает шторку; применяются по кнопке.
  ///
  /// Черновик фильтров живёт в StatefulBuilder шторки: каждый чип сразу
  /// перестраивает панель, а на сервер уходит только «Показать».
  Future<void> _openFilters() async {
    var draft = _filters;
    await showFilterSheet(
      context: context,
      title: 'Фильтры',
      onReset: () {
        draft = const FeedFilters();
      },
      applyLabel: 'Показать',
      onApply: () {
        setState(() => _filters = draft);
        _reload();
      },
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => _HomeFilters(
          filters: draft,
          allowedTypes: _sectionTypes(),
          contentTypes: _contentTypes,
          onChanged: (f) => setSheet(() => draft = f),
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
      await Navigator.of(context).push(
        appRoute(context, PostDetailScreen(post: post)),
      );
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
      await Navigator.of(context).push(
        appRoute(context, PostDetailScreen(post: post)),
      );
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
      await Navigator.of(context).push(
        appRoute(context, FormScreen(form: form)),
      );
      if (mounted) setState(() {});
    } finally {
      _opening = false;
    }
  }
}

/// Полоса активных фильтров под вкладками: показывает, что лента
/// отфильтрована, и даёт быстрый сброс.
class _ActiveFiltersBar extends StatelessWidget {
  const _ActiveFiltersBar({required this.filters, required this.onClear});

  final FeedFilters filters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onClear,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.filter_alt_rounded, size: 16, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    filters.showArchived
                        ? 'Архивные записи · фильтр активен'
                        : 'Фильтры: ${filters.activeCount}',
                    style: AppText.footnote,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.close_rounded, size: 16, color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// CTA в конце ленты: «Для вас»/«От вуза»/«Партнёры» → открыть «Все».
///
/// Размер — как у обычной карточки поста (та же сетка: превью-заглушка,
/// заголовок, метка), чтобы не выглядела чужеродной узкой полоской.
class _AllPostsCta extends StatelessWidget {
  const _AllPostsCta({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Превью того же размера, что у карточек поста (72×72).
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.thumb),
                ),
                child: Icon(
                  Icons.grid_view_rounded,
                  size: 30,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Это всё, что подходит вам',
                      style: AppText.cardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Откройте полный каталог — там есть и другое',
                      style: AppText.footnote.copyWith(
                        color: AppColors.secondaryLight,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 7),
                    // Кнопка-чип: текст сжимается, а не выталкивает строку.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(
                          maxWidth: double.infinity,
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          'Все предложения →',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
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

/// Содержимое фильтр-панели главной: полный набор, как был в каталоге.
///
/// Типы и поиск уходят на сервер; теги/институт/кампус/формат
/// применяются поверх полученной страницы на клиенте.
class _HomeFilters extends ConsumerWidget {
  const _HomeFilters({required this.filters, required this.onChanged, required this.allowedTypes, required this.contentTypes});
  final Set<String> allowedTypes;
  final List<ContentType> contentTypes;

  final FeedFilters filters;
  final ValueChanged<FeedFilters> onChanged;

  void _apply(FeedFilters f) => onChanged(f);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interests = ref.watch(interestOptionsProvider).value ??
      [for (final item in Catalogs.interests) InterestOption(item.title, 'Общее')];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ActualitySegment(
          showArchived: filters.showArchived,
          onChanged: (v) => _apply(filters.copyWith(showArchived: v)),
        ),
        CollapsibleSection(
          title: 'Тип',
          open: filters.types.isNotEmpty,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in contentTypes.where((e) => allowedTypes.contains(e.code)))
                ChoiceChip(
                  label: Text(e.title),
                  selected: filters.types.contains(e.code),
                  onSelected: (on) => _apply(filters.copyWith(
                    types: _toggle(filters.types, e.code, on),
                  )),
                ),
            ],
          ),
        ),
        CollapsibleSection(
          title: 'Интересы',
          open: filters.tags.isNotEmpty,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final group in groupInterests(interests).entries) ...[
              Padding(padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(group.key, style: Theme.of(context).textTheme.labelLarge)),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in group.value) FilterChip(label: Text(t),
                  selected: filters.tags.contains(t),
                  onSelected: (on) => _apply(filters.copyWith(
                    tags: _toggle(filters.tags, t, on)))),
              ]),
            ],
          ]),
        ),
        CollapsibleSection(
          title: 'Институт',
          open: filters.institute != null,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in Catalogs.institutes)
                ChoiceChip(
                  label: Text(i.short),
                  selected: filters.institute == i.id,
                  onSelected: (sel) => _apply(
                    filters.copyWith(institute: sel ? i.id : null),
                  ),
                ),
            ],
          ),
        ),
        CollapsibleSection(
          title: 'Кампус',
          open: filters.campus != null,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in Catalogs.campuses)
                ChoiceChip(
                  label: Text(c.title),
                  selected: filters.campus == c.id,
                  onSelected: (sel) =>
                      _apply(filters.copyWith(campus: sel ? c.id : null)),
                ),
            ],
          ),
        ),
        CollapsibleSection(
          title: 'Формат',
          open: filters.format != null,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in Catalogs.formats.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: filters.format == e.key,
                  onSelected: (sel) =>
                      _apply(filters.copyWith(format: sel ? e.key : null)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static Set<String> _toggle(Set<String> current, String id, bool on) =>
      on ? {...current, id} : ({...current}..remove(id));
}

/// Приглашение заполнить профиль: без него подбор не работает.
class _PromptProfile extends ConsumerWidget {
  const _PromptProfile({this.profile});

  /// Профиль нужен только для предзаполнения при повторном открытии —
  /// карточка может жить и без него (всегда берётся из watch).
  final StudentProfile? profile;

  /// Карточка-приглашение уровня ленты (не баннер): стоит ПЕРВОЙ среди
  /// постов, размером и скруглением совпадает с PostCard — не «вываливается»
  /// из списка. Вместо превью — крупная иконка на подложке.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final current = profile ?? ref.watch(profileProvider);
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: scheme.primary.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          appRoute(
            context,
            OnboardingScreen(
              initial: current ?? StudentProfile.empty,
              onDone: (p) {
                ref.read(profileProvider.notifier).save(p);
                Navigator.of(context).pop();
              },
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Превью-заглушка в геометрии карточки ленты.
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.thumb),
                ),
                child: Icon(Icons.auto_awesome_rounded,
                    size: 30, color: scheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Настройте ленту под себя',
                        style: AppText.headline),
                    const SizedBox(height: 3),
                    Text(
                      'Короткий опрос — институт, курс, интересы — '
                      'и «Для вас» станет вашим',
                      style: AppText.footnote
                          .copyWith(color: AppColors.secondaryLight),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Индикатор-кнопка «показать ещё»: догрузка пятёрки карточек.
///
/// Не автозагрузка по ScrollController: ручная кнопка предсказуема,
/// не грузит список сама при случайном подъезде и не спорит со свайп-
/// обновлением на резком скролле вверх.
class _LoadMoreCard extends StatelessWidget {
  const _LoadMoreCard({required this.onLoad});
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton.icon(
        onPressed: onLoad,
        icon: const Icon(Icons.expand_more_rounded),
        label: const Text('Показать ещё 5'),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.warning.withValues(alpha: 0.12),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 16, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Нет сети — попробуйте обновить',
              style: AppText.footnote,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка опроса на вкладке «Опросы»: форма из БД, не пост.
///
/// Выглядит как карточка поста (контракт 6.4, п.9): обложка `image`
/// слева, справа — тип, заголовок, автор, срок. Тап сразу открывает
/// опросник — экрана деталей у опроса нет.
///
/// Метка анонимности: «Анонимный» / «Не анонимный» — до входа видно,
/// подставляются ли данные профиля. Срок завершения (`end_date`) —
/// «до 15 ноября», близко к дедлайну — срочная плашка как у постов.
/// Завершённый опрос (закрыт вручную или срок вышел) — приглушён
/// с бейджем; тап открывает итог вместо формы. Отвеченные одноразовые —
/// чип «Отвечено».
class _SurveyCard extends ConsumerWidget {
  const _SurveyCard({required this.form});
  final FormDefinition form;

  /// Размер превью — как у карточки поста: одинаковая геометрия,
  /// лента опросов не выбивается из общего ритма.
  static const double _thumb = 104;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final store = ref.watch(localStoreProvider);
    final submitted = ref.watch(hasSubmittedFormProvider(form.id)) ||
        (store.profile.completed == false ? false : ref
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
          Navigator.of(context).push(
            appRoute(context, FormScreen(form: form)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SurveyCover(
                url: form.imageUrl,
                dim: dim,
                size: _thumb,
              ),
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
                        style: AppText.footnote
                            .copyWith(color: AppColors.secondaryLight),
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
              style:
                  AppText.caption.copyWith(color: AppColors.secondaryLight),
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
  }) =>
      Container(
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
            color: AppColors.forPostType('survey',
                Theme.of(context).brightness),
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
      style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w600),
    );
  }
}
