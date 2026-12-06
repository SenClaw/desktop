@Tags(['screenshot'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/daemon/core_version.dart';
import 'package:senclaw_desktop/core/daemon/daemon_provider.dart';
import 'package:senclaw_desktop/core/daemon/daemon_supervisor.dart';
import 'package:senclaw_desktop/core/daemon/port_tools.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/diagnostics/diagnostics_screen.dart';
import 'package:senclaw_desktop/features/diagnostics/status_overview.dart';
import 'package:senclaw_desktop/features/usage/usage_screen.dart';

import '../support/design_shot.dart';

class _UpSupervisor extends DaemonSupervisor {
  @override
  DaemonPhase get phase => DaemonPhase.running;
  @override
  bool get isUp => true;
  @override
  DateTime? get startedAt => DateTime(2026, 12, 6, 18, 2, 11);
  @override
  List<String> get logs => const [
        '13:04:12 INFO  agent main  query_llm level=high todo_focus=3',
        '13:04:15 INFO  tool        Bash cargo test parser (exit 101)',
        '13:04:16 INFO  thinking    step 03 saved (412 chars)',
        '13:04:16 WARN  todo_gate   1 open item, resend 1/2',
        '13:04:20 INFO  agent main  reply sent (+warning)',
        '13:05:00 INFO  bg_tasks    vite dev :5173 alive',
        '13:05:31 ERROR scheduler   "Tóm tắt email sáng" 429, retry in 10m',
      ];
}

FixtureApi _api() => FixtureApi({
      '/api/usage/overview': {
        'today': {'inputTokens': 151000, 'outputTokens': 33000},
        'week': {'inputTokens': 980000, 'outputTokens': 220000},
        'month': {'inputTokens': 3800000, 'outputTokens': 800000},
      },
      '/api/usage/daily': {
        'rows': [
          for (var i = 0; i < 30; i++)
            {
              'date': '2026-11-${(7 + i).toString().padLeft(2, '0')}',
              'inputTokens': 80000 + (i * 7919) % 90000,
              'outputTokens': 20000 + (i * 3571) % 30000,
              'estCostUsd': 0.41,
            }
        ],
      },
      '/api/usage/breakdown': (String _) => {
            'rows': [
              {'key': 'Claude Sonnet', 'inputTokens': 2400000, 'outputTokens': 900000, 'estCostUsd': 11.8},
              {'key': 'gemma-4-e4b', 'inputTokens': 700000, 'outputTokens': 200000, 'estCostUsd': 0},
              {'key': 'Gemini Flash', 'inputTokens': 300000, 'outputTokens': 100000, 'estCostUsd': 0.6},
            ],
          },
      '/api/usage/pricing': {'rows': <dynamic>[]},
      '/api/runtimes': {
        'platform': 'macos',
        'settings': {},
        'slots': [
          {'slot': 'llm', 'selected': {'id': 'a'}, 'candidates': <dynamic>[]},
        ],
        'installed': [
          {'id': 'a', 'name': 'sen-mlx', 'version': '1'},
          {'id': 'b', 'name': 'ocr', 'version': '1'},
        ],
        'processes': <dynamic>[],
      },
    });

List<Override> _overrides() => [
      apiClientProvider.overrideWithValue(_api()),
      diagnosticsPortProbeProvider.overrideWithValue((port) async =>
          PortStatus(port, 42, 'senclaw', false, true)),
      daemonSupervisorProvider.overrideWith((ref) => _UpSupervisor()),
      runningCoreProvider.overrideWith((ref) async =>
          const CoreBuild(version: '0.3.0', gitHash: 'd408a47')),
      statusOverviewPortsProvider.overrideWith((ref) async => [
            ('UI port', const PortStatus(18788, 42, 'senclaw', false, true)),
            ('WebSocket port', const PortStatus(18789, 42, 'senclaw', false, true)),
          ]),
    ];

void main() {
  testWidgets('Status', (tester) async {
    await designShot(tester,
        name: 'Status',
        child: const StatusOverview(),
        overrides: _overrides());
  });
  testWidgets('StatusDaemon', (tester) async {
    await designShot(tester,
        name: 'StatusDaemon',
        child: const DiagnosticsScreen(),
        overrides: _overrides());
  });
  testWidgets('StatusUsage', (tester) async {
    await designShot(tester,
        name: 'StatusUsage',
        child: const UsageScreen(),
        overrides: _overrides());
  });
}
