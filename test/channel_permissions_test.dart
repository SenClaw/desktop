import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/config/app_config.dart';
import 'package:senclaw_desktop/core/transport/api_client.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/settings/channel_permissions.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';

Map<String, dynamic> _policy({
  String preset = 'standard',
  bool legacy = false,
  Map<String, String>? areas,
  List<String> admin = const [],
}) =>
    {
      'channelId': 7,
      'blocked': 1,
      'policy': {
        'preset': preset,
        'areas': areas ??
            {'chat': 'write', 'space': 'write', 'skills': 'read', 'usage': 'read'},
        'admin': admin,
        'secrets': false,
        'autonomyCap': 'auto',
        'approveCards': true,
        if (legacy) 'legacy': true,
      },
    };

/// Answers like the daemon: a preset PUT returns that preset's policy, a
/// policy PUT returns what was sent.
class _FakeApi implements ApiClient {
  _FakeApi({this.legacy = false});
  final bool legacy;
  final calls = <String>[];

  @override
  void updateConfig(AppConfig config) {}

  @override
  void dispose() {}

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, Duration? timeout}) async {
    if (path.endsWith('/policy')) return _policy(preset: legacy ? 'full' : 'standard', legacy: legacy);
    if (path.endsWith('/activity')) {
      return {
        'items': [
          {'at': '2026-12-09T10:00:00Z', 'method': 'POST', 'path': '/api/mcp-servers', 'scope': 'admin:mcp', 'allowed': false},
          {'at': '2026-12-09T10:00:01Z', 'method': 'GET', 'path': '/api/llm-config', 'scope': 'read:chat', 'allowed': true, 'redacted': 2},
        ]
      };
    }
    return {};
  }

  @override
  Future<dynamic> post(String path, {Object? body, Duration? timeout}) async {
    calls.add('POST $path ${jsonEncode(body)}');
    return _policy(preset: 'custom', admin: ['mcp']);
  }

  @override
  Future<dynamic> put(String path, {Object? body}) async {
    calls.add('PUT $path ${jsonEncode(body)}');
    final b = body as Map;
    if (b['preset'] != null) {
      return _policy(
          preset: '${b['preset']}',
          areas: b['preset'] == 'chat' ? {'chat': 'write'} : null);
    }
    return {'channelId': 7, 'blocked': 0, 'policy': b['policy']};
  }

  @override
  Future<dynamic> patch(String path, {Object? body}) async => {};

  @override
  Future<dynamic> delete(String path, {Object? body}) async => {};
}

Future<_FakeApi> _pump(WidgetTester tester, {bool legacy = false}) async {
  tester.view.physicalSize = const Size(1200, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final api = _FakeApi(legacy: legacy);
  await tester.pumpWidget(ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(body: ChannelPermissionsDialog(channelId: 7, name: 'iPhone')),
    ),
  ));
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('shows the level, areas and admin switches', (tester) async {
    await _pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('Chat and sessions'), findsOneWidget);
    expect(find.text('MCP servers'), findsOneWidget);
    expect(find.text('Activity (1 blocked)'), findsOneWidget);
  });

  testWidgets('picking a level sends only the preset', (tester) async {
    final api = await _pump(tester);
    await tester.tap(find.text('Chat only'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'PUT /api/channels/7/policy {"preset":"chat"}');
  });

  testWidgets('a hand edit makes the level custom', (tester) async {
    final api = await _pump(tester);
    // The first two switches are the chat ones; the next is the first admin area.
    await tester.ensureVisible(find.byType(Switch).at(2)); // plugins
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).at(2));
    await tester.pumpAndSettle();
    final sent = jsonDecode(api.calls.last.split(' ').skip(2).join(' ')) as Map;
    expect((sent['policy'] as Map)['preset'], 'custom');
    expect((sent['policy'] as Map)['admin'], contains('plugins'));
  });

  testWidgets('"See every chat" is its own switch', (tester) async {
    final api = await _pump(tester);
    await tester.ensureVisible(find.text('See every chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    final sent = jsonDecode(api.calls.last.split(' ').skip(2).join(' ')) as Map;
    expect((sent['policy'] as Map)['allChats'], true);
    expect((sent['policy'] as Map)['preset'], 'custom');
  });

  testWidgets('"Write into every chat" also turns on reading them', (tester) async {
    final api = await _pump(tester);
    await tester.ensureVisible(find.text('Write into every chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    final sent = jsonDecode(api.calls.last.split(' ').skip(2).join(' ')) as Map;
    expect((sent['policy'] as Map)['writeAllChats'], true);
    expect((sent['policy'] as Map)['allChats'], true);
  });

  testWidgets('a blocked request can be granted from the activity tab', (tester) async {
    final api = await _pump(tester);
    await tester.tap(find.text('Activity (1 blocked)'));
    await tester.pumpAndSettle();
    expect(find.text('/api/mcp-servers'), findsOneWidget);
    expect(find.text('Key hidden'), findsOneWidget);
    await tester.tap(find.text('Grant'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /api/channels/7/grant {"scope":"admin:mcp"}'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old pairing says it still has full access', (tester) async {
    await _pump(tester, legacy: true);
    expect(find.textContaining('paired before access levels existed'), findsOneWidget);
  });
}
