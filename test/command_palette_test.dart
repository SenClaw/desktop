// The ⌘K palette: typing narrows it, Enter opens the highlighted row, and the
// arrow keys do nothing (rather than throw) when nothing matches.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:senclaw_desktop/app/command_palette.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/settings/settings_screen.dart'
    show settingsSectionProvider;
import 'package:senclaw_desktop/theme/app_theme.dart';

import 'support/fake_ws.dart';

Future<(GoRouter, ProviderContainer)> _pump(WidgetTester tester) async {
  final container = ProviderContainer(
      overrides: [wsClientProvider.overrideWithValue(FakeWs())]);
  addTearDown(container.dispose);
  Widget page(String name) => Scaffold(
        body: Builder(
          builder: (context) => TextButton(
              onPressed: () => showCommandPalette(context), child: Text(name)),
        ),
      );
  final router = GoRouter(initialLocation: '/start', routes: [
    GoRoute(path: '/start', builder: (_, _) => page('start')),
    GoRoute(path: '/space', builder: (_, _) => page('space')),
    GoRoute(path: '/settings', builder: (_, _) => page('settings')),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
  ));
  await tester.tap(find.text('start'));
  await tester.pumpAndSettle();
  return (router, container);
}

String _where(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

void main() {
  testWidgets('Enter opens the first match', (tester) async {
    final (router, _) = await _pump(tester);
    await tester.enterText(
        find.byKey(const ValueKey('command-palette-field')), 'wiki');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_where(router), '/space?tab=wiki');
  });

  testWidgets('a settings entry lands on its section', (tester) async {
    final (router, container) = await _pump(tester);
    await tester.enterText(
        find.byKey(const ValueKey('command-palette-field')), 'gguf');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_where(router), '/settings');
    expect(container.read(settingsSectionProvider), 'runtime');
  });

  testWidgets('arrow keys with no match do nothing', (tester) async {
    await _pump(tester);
    await tester.enterText(
        find.byKey(const ValueKey('command-palette-field')), 'zzzz');
    await tester.pump();
    expect(find.text('Nothing matches'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
