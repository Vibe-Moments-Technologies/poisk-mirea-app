import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

enum AppPage {
  feed('Лента', Icons.auto_awesome_outlined, Icons.auto_awesome),
  catalog('Каталог', Icons.library_books_outlined, Icons.library_books_rounded),
  surveys('Опросы', Icons.fact_check_outlined, Icons.fact_check_rounded),
  saved('Сохранённое', Icons.bookmark_border, Icons.bookmark),
  calendar('Календарь', Icons.calendar_month_outlined, Icons.calendar_month),
  archive('Архив', Icons.history, Icons.history),
  organizations('Организации', Icons.apartment_outlined, Icons.apartment),
  more('Другое', Icons.widgets_outlined, Icons.widgets_rounded);

  const AppPage(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  String get dockLabel => switch (this) {
    saved => 'Сохранено',
    organizations => 'Организ.',
    _ => label,
  };
  bool get fixed => this == feed || this == more;
}

List<AppPage> normalizeDock(Iterable<String>? names) {
  final middle = <AppPage>[];
  for (final name in names ?? ['surveys', 'catalog']) {
    final page = AppPage.values.where((p) => p.name == name).firstOrNull;
    if (page != null &&
        !page.fixed &&
        !middle.contains(page) &&
        middle.length < 3) {
      middle.add(page);
    }
  }
  return [AppPage.feed, ...middle, AppPage.more];
}

class DockNotifier extends Notifier<List<AppPage>> {
  @override
  List<AppPage> build() =>
      normalizeDock(ref.watch(localStoreProvider).dockPages);
  Future<void> save(List<AppPage> pages) async {
    state = normalizeDock(pages.map((p) => p.name));
    await ref
        .read(localStoreProvider)
        .saveDockPages(state.map((p) => p.name).toList());
  }
}

final dockProvider = NotifierProvider<DockNotifier, List<AppPage>>(
  DockNotifier.new,
);

class CatalogSearchNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void open() => state++;
}

final catalogSearchProvider = NotifierProvider<CatalogSearchNotifier, int>(
  CatalogSearchNotifier.new,
);
