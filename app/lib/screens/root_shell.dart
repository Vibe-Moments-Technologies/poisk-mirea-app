import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_route.dart';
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
        AppPage.saved => SavedScreen(showBack: showBack),
        AppPage.calendar => CalendarServiceScreen(showBack: showBack),
        AppPage.archive => ArchiveScreen(showBack: showBack),
        AppPage.organizations => OrganizationsScreen(showBack: showBack),
        AppPage.more => MoreScreen(onOpen: _open),
      };
  void _open(AppPage page, {bool search = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    final dock = ref.read(dockProvider);
    if (!dock.contains(page)) {
      Navigator.of(
        context,
      ).push(appRoute(context, _screen(page, showBack: true, search: search)));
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
      bottomNavigationBar: NavigationBarTheme(
        data: const NavigationBarThemeData(
          labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11)),
        ),
        child: NavigationBar(
          selectedIndex: dock.indexOf(selected),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,

          onDestinationSelected: (i) => _open(dock[i]),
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
                    child: Icon(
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
    );
  }
}
