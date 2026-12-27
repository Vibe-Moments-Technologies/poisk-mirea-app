import '../core/widgets/campus.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_route.dart';
import '../data/app_analytics.dart';
import '../state/providers.dart';
import '../state/navigation_state.dart';
import 'favorites/favorites_screen.dart';
import 'home/home_screen.dart';
import 'catalog/catalog_screen.dart';
import 'surveys/surveys_screen.dart';
import 'archive/archive_screen.dart';
import 'org/organizations_screen.dart';
import 'services/calendar_service_screen.dart';
import 'more/more_screen.dart';
import 'onboarding/onboarding_screen.dart';

class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key});
  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell> {
  AppPage _selected = AppPage.feed;
  String? _lastTrackedScreen;
  final _visited = {AppPage.feed};
  final _controllers = {
    for (final page in AppPage.values) page: ScrollController(),
  };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(profileProvider).completed) {
        ref.read(profileProvider.notifier).refreshGroupDetails();
      }
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _screen(AppPage page, {bool showBack = false, bool search = false}) =>
      switch (page) {
        AppPage.feed => HomeScreen(
          onOpenCatalog: (search) => _open(AppPage.catalog, search: search),
        ),
        AppPage.catalog => CatalogScreen(
          showBack: showBack,
          startSearch: search,
        ),
        AppPage.surveys => SurveysScreen(showBack: showBack),
        AppPage.saved => SavedScreen(
          showBack: showBack,
          onSearch: showBack ? null : () => _open(AppPage.catalog),
        ),
        AppPage.calendar => CalendarServiceScreen(showBack: showBack),
        AppPage.archive => ArchiveScreen(showBack: showBack),
        AppPage.organizations => OrganizationsScreen(showBack: showBack),
        AppPage.more => MoreScreen(onOpen: _open),
      };
  void _open(AppPage page, {bool search = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    final dock = ref.read(dockProvider);
    if (!dock.contains(page)) {
      AppAnalytics.event('screen_opened', {'screen': page.name});
      Navigator.of(context).push(
        appRoute(
          context,
          page == AppPage.catalog
              ? CatalogScreen(
                  showBack: true,
                  startSearch: search,
                  bottomBar: _dock(dock, null),
                )
              : _screen(page, showBack: true, search: search),
        ),
      );
      return;
    }
    if (_selected == page && !search) {
      final controller = _controllers[page]!;
      if (controller.hasClients) {
        controller.animateTo(
          0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    }
    setState(() {
      _selected = page;
      _visited.add(page);
    });
    if (search) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(catalogSearchProvider.notifier).open();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    if (!profile.completed) {
      return OnboardingScreen(
        initial: profile,
        onDone: (p) async {
          final notifier = ref.read(profileProvider.notifier);
          await notifier.save(p);
          if (p.group != null && p.group!.isNotEmpty) {
            await notifier.setGroup(p.group!);
          }
        },
      );
    }
    final dock = ref.watch(dockProvider);
    final selected = dock.contains(_selected) ? _selected : AppPage.more;
    if (_lastTrackedScreen != selected.name) {
      _lastTrackedScreen = selected.name;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          AppAnalytics.event('screen_opened', {'screen': selected.name});
        }
      });
    }
    _visited.add(selected);
    return Scaffold(
      body: IndexedStack(
        index: AppPage.values.indexOf(selected),
        children: [
          for (final page in AppPage.values)
            KeyedSubtree(
              key: ValueKey(page),
              child: TickerMode(
                enabled: page == selected,
                child: _visited.contains(page)
                    ? PrimaryScrollController(
                        controller: _controllers[page]!,
                        child: _screen(page),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _dock(dock, selected),
    );
  }

  Widget _dock(List<AppPage> dock, AppPage? selected) {
    final colors = Theme.of(context).colorScheme;
    const icons = {
      AppPage.feed: 'news',
      AppPage.catalog: 'search',
      AppPage.saved: 'mine',
      AppPage.surveys: 'poll',
      AppPage.more: 'more',
      AppPage.calendar: 'calendar',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: colors.outlineVariant.withValues(alpha: .5),
            width: .6,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: .6),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            labelTextStyle: WidgetStateProperty.resolveWith(
              (states) => TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: selected != null && states.contains(WidgetState.selected)
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
            ),
          ),
          child: NavigationBar(
            height: 66,
            elevation: 0,
            indicatorColor: Colors.transparent,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            selectedIndex: selected == null ? 0 : dock.indexOf(selected),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,

            onDestinationSelected: (i) {
              if (selected == null) {
                Navigator.pop(context);
              }
              _open(dock[i]);
            },
            destinations: [
              for (final page in dock)
                NavigationDestination(
                  icon: AnimatedScale(
                    scale: page == selected ? 1.12 : 1,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutBack,
                    child: AnimatedRotation(
                      turns: page == selected ? 0 : -.025,
                      duration: const Duration(milliseconds: 240),
                      child: icons.containsKey(page)
                          ? campusIcon(
                              icons[page]!,
                              page == selected
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              size: 25,
                            )
                          : Icon(
                              page == selected ? page.selectedIcon : page.icon,
                            ),
                    ),
                  ),
                  label: page.dockLabel,
                  tooltip: page.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
