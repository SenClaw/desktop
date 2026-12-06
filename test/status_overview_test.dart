import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/config/app_config.dart';
import 'package:senclaw_desktop/core/daemon/daemon_provider.dart';
import 'package:senclaw_desktop/core/daemon/daemon_supervisor.dart';
import 'package:senclaw_desktop/core/daemon/port_tools.dart';
import 'package:senclaw_desktop/core/i18n/l10n.dart';
import 'package:senclaw_desktop/core/transport/api_client.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/diagnostics/status_overview.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';

/// Serves `/api/usage/*` and `/api/runtimes`; a path in [fail] throws.
class _FakeApi implements ApiClient {
  _FakeApi({this.fail = const {}, this.empty = false});
  final Set<String> fail;
  final bool empty;

  @override
  void updateConfig(AppConfig config) {}

  @override
  Future<dynamic> get(String path,
      {Map<String, dynamic>? query, Duration? timeout}) async {
    if (fail.contains(path)) {
      throw ApiException(500, 'boom');
    }
    switch (path) {
      case '/api/usage/overview':
        return empty
            ? <String, dynamic>{}
            : {
                'today': {
                  'inputTokens': 1000,
                  'cacheReadTokens': 500,
                  'outputTokens': 2500,
                },
              };
      case '/api/usage/daily':
        return empty
            ? {'rows': <dynamic>[]}
            : {
                'rows': [
                  {'date': '2026-12-05', 'estCostUsd': 1.25},
                  {'date': '2026-12-06', 'estCostUsd': 2.0},
                ],
              };
      case '/api/runtimes':
        return {
          'platform': 'macos',
          'settings': {},
          'slots': empty
              ? <dynamic>[]
              : [
                  {
                    'slot': 'llm',
                    'selected': {'id': 'a'},
                    'candidates': <dynamic>[],
                  },
                  {'slot': 'stt', 'candidates': <dynamic>[]},
                ],
          'installed': empty
              ? <dynamic>[]
              : [
                  {'id': 'a', 'name': 'A', 'version': '1'},
                  {'id': 'b', 'name': 'B', 'version': '1'},
                  {'id': 'c', 'name': 'C', 'version': '1'},
                ],
          'processes': <dynamic>[],
        };
    }
    throw ApiException(404, 'nf');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _pump(WidgetTester tester, ApiClient api, {double width = 900}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      daemonSupervisorProvider.overrideWith((ref) => DaemonSupervisor()),
      statusOverviewPortsProvider.overrideWith((ref) async => [
            ('UI port', const PortStatus(18788, 42, 'senclaw', false, false)),
            ('WebSocket port', const PortStatus(18789, null, null, true, false)),
          ]),
    ],
    child: MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('vi')],
      localizationsDelegates: const [
        L10nDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const Scaffold(body: StatusOverview()),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders cards with data, no overflow at 900px', (tester) async {
    await _pump(tester, _FakeApi());
    expect(tester.takeException(), isNull);
    expect(find.text('Tokens today'), findsOneWidget);
    expect(find.text('4k'), findsOneWidget); // 1500 in + 2500 out = 4000
    expect(find.text('1.5k in · 2.5k out'), findsOneWidget);
    expect(find.text('\$3.250'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('3 installed · 1 selected'), findsOneWidget);
    expect(find.text('senclaw 42'), findsOneWidget);
    expect(find.text('free'), findsOneWidget);
    expect(find.text('Desktop app'), findsOneWidget);
    expect(find.text('Daemon is not running'), findsOneWidget);
    expect(find.text('No logs yet'), findsOneWidget);
  });

  testWidgets('shows a dash when values are missing', (tester) async {
    await _pump(tester, _FakeApi(empty: true));
    expect(tester.takeException(), isNull);
    // tokens, cost, daemon, core version
    expect(find.text('—'), findsAtLeastNWidgets(3));
    expect(find.text('0 installed · 0 selected'), findsOneWidget);
  });

  testWidgets('failed calls show a muted line, not a number', (tester) async {
    await _pump(
        tester,
        _FakeApi(fail: {
          '/api/usage/overview',
          '/api/usage/daily',
          '/api/runtimes',
        }));
    expect(tester.takeException(), isNull);
    expect(find.text('Could not load'), findsNWidgets(3));
    expect(find.text('Daemon is not running'), findsOneWidget);
  });

  testWidgets('stacks without overflow on a narrow width', (tester) async {
    await _pump(tester, _FakeApi(), width: 420);
    expect(tester.takeException(), isNull);
    expect(find.text('Versions'), findsOneWidget);
  });
}
