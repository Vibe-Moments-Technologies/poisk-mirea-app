import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirea_career/core/widgets/group_field.dart';
import 'package:mirea_career/core/widgets/glass_back_button.dart';

void main() {
  testWidgets('group search ignores stale replies and selects a suggestion', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final replies = <String, Completer<List<String>>>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupField(
            controller: controller,
            search: (q) => (replies[q] = Completer<List<String>>()).future,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'БИ');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byType(TextField), 'БИСО');
    await tester.pump(const Duration(milliseconds: 350));
    replies['БИСО']!.complete(['БИСО-02-23']);
    await tester.pump();
    replies['БИ']!.complete(['Чужая группа']);
    await tester.pump();
    expect(find.text('Чужая группа'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'БИСО-02-23'));
    await tester.pump();
    expect(controller.text, 'БИСО-02-23');
    expect(find.byType(ListTile), findsNothing);
  });
  testWidgets('manual group input survives a failed API request', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GroupField(
            controller: controller,
            search: (_) async => throw StateError('Offline'),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'БИСО-02-23');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(controller.text, 'БИСО-02-23');
    expect(tester.takeException(), isNull);
  });
  testWidgets('appbar back control has a compact visible size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(appBar: AppBar(leading: const GlassBackButton())),
      ),
    );
    final size = tester.getSize(find.byType(IconButton));
    expect(size.width, lessThanOrEqualTo(44));
    expect(size.height, lessThanOrEqualTo(44));
  });
}
