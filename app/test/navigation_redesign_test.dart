import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirea_career/core/app_route.dart';
import 'package:mirea_career/core/widgets/spotlight_gallery.dart';
import 'package:mirea_career/data/local_store.dart';
import 'package:mirea_career/data/models.dart';
import 'package:mirea_career/screens/more/settings_screen.dart';
import 'package:mirea_career/screens/root_shell.dart';
import 'package:mirea_career/state/navigation_state.dart';

import 'widget_smoke_test.dart' as fixture;

void main() {
  test('default dock has four student pages', () {
    expect(normalizeDock(null), [
      AppPage.feed,
      AppPage.surveys,
      AppPage.saved,
      AppPage.more,
    ]);
  });
  test(
    'dock normalizes duplicates, unknown pages and max five with fixed ends',
    () {
      expect(
        normalizeDock([
          'more',
          'calendar',
          'calendar',
          'bad',
          'archive',
          'saved',
          'catalog',
          'feed',
        ]),
        [
          AppPage.feed,
          AppPage.calendar,
          AppPage.archive,
          AppPage.saved,
          AppPage.more,
        ],
      );
      expect(normalizeDock([]), [AppPage.feed, AppPage.more]);
    },
  );

  testWidgets('wide back preserves horizontal gallery interaction', (tester) async {
    var page = 0;
    await tester.pumpWidget(MaterialApp(theme: ThemeData(platform: TargetPlatform.iOS),
      home: Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => Navigator.of(context).push(
        appRoute(context, Scaffold(body: Column(children: [
          SizedBox(height: 200, child: PageView(onPageChanged: (i) => page = i,
            children: const [Text('Image one'), Text('Image two')])),
          const Expanded(child: Center(child: Text('Details gallery'))),
        ])))), child: const Text('Open gallery'))))));
    await tester.tap(find.text('Open gallery')); await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-700, 0)); await tester.pumpAndSettle();
    expect(page, 1); expect(find.text('Details gallery'), findsOneWidget);
    final gesture = await tester.startGesture(const Offset(160, 450));
    await gesture.moveBy(const Offset(650, 0)); await tester.pump(const Duration(milliseconds: 100));
    await gesture.up(); await tester.pumpAndSettle();
    expect(find.text('Details gallery'), findsNothing);
  });

  testWidgets('dock edits persist and unpinned pages appear in More', (
    tester,
  ) async {
    final c = await fixture.container(
      profile: const StudentProfile(completed: true),
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(fixture.wrap(c, const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Нижняя панель'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('В нижней панели'),const Offset(0,-360));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Добавить Поиск'));
    await tester.pumpAndSettle();
    final reorder = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    reorder.onReorderItem!(2, 0);
    await tester.pumpAndSettle();
    expect(c.read(dockProvider)[1], AppPage.catalog);
    await tester.ensureVisible(find.byTooltip('Убрать Поиск'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Убрать Поиск'));
    await tester.pumpAndSettle();
    expect(c.read(dockProvider).length, 4);
    c.invalidate(dockProvider);
    expect(c.read(dockProvider).contains(AppPage.catalog), isFalse);
    Navigator.of(tester.element(find.byType(SettingsScreen).last)).pop();
    await tester.pumpAndSettle();
    await tester.pumpWidget(fixture.wrap(c, const RootShell()));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Другое')));
    await tester.pumpAndSettle();
    expect(find.text('Поиск'), findsOneWidget);
    await tester.tap(find.text('Поиск'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Назад'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'iOS push keeps previous page still, cancelled and completed edge swipes work',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    appRoute(
                      context,
                      const Scaffold(body: Center(child: Text('Details'))),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      final original = tester.getCenter(find.text('Open'));
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        tester.getCenter(find.text('Open', skipOffstage: false)),
        original,
      );
      await tester.pumpAndSettle();
      var gesture = await tester.startGesture(const Offset(160, 200));
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.moveBy(const Offset(-45, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsOneWidget);
      gesture = await tester.startGesture(const Offset(160, 200));
      await gesture.moveBy(const Offset(650, 0));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    },
  );

  testWidgets(
    'gallery progresses inside card, advances and pauses when hidden',
    (tester) async {
      final c = await fixture.container();
      addTearDown(c.dispose);
      const banners = [
        SpotlightBanner(id: 'one', title: 'One'),
        SpotlightBanner(id: 'two', title: 'Two'),
      ];
      Widget gallery(bool active) => fixture.wrap(
        c,
        Scaffold(
          body: SpotlightGallery(banners: banners, active: active),
        ),
      );
      await tester.pumpWidget(gallery(true));
      await tester.pump(const Duration(seconds: 3));
      final view = tester.widget<PageView>(find.byType(PageView));
      final firstPage = view.controller!.page!;
      final progresses = tester.widgetList<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(progresses.any((p) => p.value! > .4 && p.value! < .6), isTrue);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(view.controller!.page, firstPage + 1);
      await tester.pumpWidget(gallery(false));
      final paused = view.controller!.page;
      await tester.pump(const Duration(seconds: 10));
      expect(view.controller!.page, paused);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
