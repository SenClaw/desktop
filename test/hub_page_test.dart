// Hub pages: the tab comes from `?tab=`, tapping a tab changes the URL, the
// routes that moved into a hub redirect to their tab, and a screen inside a
// tab drops the title the hub already shows.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:senclaw_desktop/app/hub_page.dart';
import 'package:senclaw_desktop/app/router.dart' show legacyRedirects;
import 'package:senclaw_desktop/theme/app_theme.dart';
import 'package:senclaw_desktop/widgets/section_scaffold.dart';

Widget _space(GoRouterState state) => HubPage(
      title: 'Space',
      basePath: '/space',
      current: HubPage.tabOf(state),
      tabs: [
        HubTab(key: 'notes', label: 'Notes', builder: (_) => const Text('notes body')),
        HubTab(
          key: 'wiki',
          label: 'Wiki',
          builder: (_) => const SectionScaffold(
            title: 'Wiki title',
            subtitle: 'wiki subtitle',
            body: Text('wiki body'),
          ),
        ),
      ],
    );

Future<GoRouter> _pump(WidgetTester tester, String initial) async {
  final router = GoRouter(initialLocation: initial, routes: [
    for (final e in legacyRedirects.entries)
      GoRoute(path: e.key, redirect: (_, _) => e.value),
    GoRoute(path: '/space', builder: (_, s) => Scaffold(body: _space(s))),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark(), routerConfig: router));
  await tester.pumpAndSettle();
  return router;
}

String _where(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

void main() {
  testWidgets('no tab opens the first; tapping a tab puts it in the URL',
      (tester) async {
    final router = await _pump(tester, '/space');
    expect(find.text('notes body'), findsOneWidget);
    await tester.tap(find.text('Wiki'));
    await tester.pumpAndSettle();
    expect(_where(router), '/space?tab=wiki');
    expect(find.text('wiki body'), findsOneWidget);
  });

  testWidgets('an old route lands on its hub tab', (tester) async {
    final router = await _pump(tester, '/wiki');
    expect(_where(router), '/space?tab=wiki');
    expect(find.text('wiki body'), findsOneWidget);
  });

  testWidgets('a screen inside a tab keeps its subtitle, not its title',
      (tester) async {
    await _pump(tester, '/space?tab=wiki');
    expect(find.text('Wiki title'), findsNothing);
    expect(find.text('wiki subtitle'), findsOneWidget);
  });

  test('every moved route points at a hub that exists', () {
    const hubs = ['/space', '/projects', '/automations', '/status', '/extensions'];
    for (final target in legacyRedirects.values) {
      expect(hubs.any(target.startsWith), isTrue, reason: target);
    }
  });
}
