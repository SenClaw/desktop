import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';
import 'package:senclaw_desktop/widgets/ui/ui.dart';

Widget _host(Widget child, {double width = 600}) => MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    );

void main() {
  testWidgets('filter chips keep their width inside a stretch Column',
      (tester) async {
    await tester.pumpWidget(_host(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScFilterBar(
          chips: [
            ScFilterChip(label: 'All', count: 3, selected: true, onTap: () {}),
            ScFilterChip(label: 'Running', onTap: () {}),
          ],
          trailing: const ScSearchField(hint: 'Search'),
        ),
      ],
    )));
    final first = tester.getSize(find.byType(ScFilterChip).first);
    final second = tester.getSize(find.byType(ScFilterChip).last);
    expect(first.height, 28);
    expect(first.width, lessThan(120));
    expect(second.width, lessThan(120));
    // On one row, not stacked.
    expect(tester.getTopLeft(find.byType(ScFilterChip).first).dy,
        tester.getTopLeft(find.byType(ScFilterChip).last).dy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chips wrap into rows when the bar is narrow', (tester) async {
    await tester.pumpWidget(_host(
        ScFilterBar(chips: [
          for (var i = 0; i < 8; i++)
            ScFilterChip(label: 'Filter $i', count: i, onTap: () {}),
        ]),
        width: 240));
    final chips = find.byType(ScFilterChip);
    expect(tester.getSize(chips.first).width, lessThan(240));
    expect(tester.getTopLeft(chips.last).dy,
        greaterThan(tester.getTopLeft(chips.first).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('table card renders upper-case headers and rows', (tester) async {
    await tester.pumpWidget(_host(ScTableCard(
      columns: const [ScTableColumn('Name', flex: 2), ScTableColumn('State')],
      rows: const [
        ScTableRow(cells: [Text('github'), ScPill('ok', tone: ScTone.ok)]),
      ],
    )));
    expect(find.text('NAME'), findsOneWidget);
    expect(find.text('STATE'), findsOneWidget);
    expect(find.text('github'), findsOneWidget);
    expect(tester.getSize(find.byType(ScTableRow)).height, greaterThanOrEqualTo(44));
  });

  testWidgets('table scrolls sideways below minWidth', (tester) async {
    await tester.pumpWidget(_host(
        ScTableCard(
          minWidth: 500,
          columns: const [ScTableColumn('A'), ScTableColumn('B')],
          rows: const [ScTableRow(cells: [Text('x'), Text('y')])],
        ),
        width: 300));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('button variants tap and disabled does not', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(Wrap(children: [
      for (final v in ScButtonVariant.values)
        ScButton(label: v.name, variant: v, onPressed: () => taps++),
      ScButton.icon(icon: Icons.add, onPressed: () => taps++),
      const ScButton(label: 'off', onPressed: null),
    ])));
    for (final v in ScButtonVariant.values) {
      await tester.tap(find.text(v.name));
    }
    await tester.tap(find.byIcon(Icons.add));
    await tester.tap(find.text('off'));
    expect(taps, ScButtonVariant.values.length + 1);
    expect(tester.getSize(find.byType(ScButton).first).height, 30);
  });

  testWidgets('segmented reports the tapped value', (tester) async {
    String? got;
    await tester.pumpWidget(_host(ScSegmented<String>(
      segments: const [ScSegment('a', 'One'), ScSegment('b', 'Two')],
      value: 'a',
      onChanged: (v) => got = v,
    )));
    await tester.tap(find.text('Two'));
    expect(got, 'b');
  });
}
