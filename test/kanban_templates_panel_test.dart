// Board templates tab: card grid, filter chips with counts, per-card actions
// and the trailing "New template" card.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/features/kanban/kanban_providers.dart';
import 'package:senclaw_desktop/features/kanban/kanban_templates_panel.dart';
import 'package:senclaw_desktop/models/kanban_models.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';

void main() {
  testWidgets('filters, actions and new-template card', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final list = [
      const KanbanTemplate('b1', 'Software', 'Code flow', true, [
        KanbanTemplateColumn('Backlog', 'todo', '#8c8c8c', null),
        KanbanTemplateColumn('Done', 'done', null, 3),
      ]),
      const KanbanTemplate('c1', 'Mine', '', false, [
        KanbanTemplateColumn('Only', 'custom', null, null),
      ]),
    ];
    await tester.pumpWidget(ProviderScope(
      overrides: [kanbanTemplatesProvider.overrideWith((_) async => list)],
      child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: KanbanTemplatesPanel())),
    ));
    await tester.pumpAndSettle();

    expect(find.text('All 2'), findsOneWidget);
    expect(find.text('Built-in 1'), findsOneWidget);
    expect(find.text('Yours 1'), findsOneWidget);
    expect(find.text('2 columns'), findsOneWidget);
    expect(find.text('Export JSON'), findsNWidgets(2));
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    // header button + dashed card
    expect(find.text('New template'), findsOneWidget);
    expect(find.text('+ New template'), findsOneWidget);

    await tester.tap(find.text('Yours 1'));
    await tester.pumpAndSettle();
    expect(find.text('Software'), findsNothing);
    expect(find.text('Mine'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
