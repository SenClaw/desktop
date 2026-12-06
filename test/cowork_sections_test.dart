import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/config/app_config.dart';
import 'package:senclaw_desktop/core/i18n/l10n.dart';
import 'package:senclaw_desktop/core/transport/api_client.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/settings/sen_link_knowledge.dart';
import 'package:senclaw_desktop/features/settings/sen_link_section.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';
import 'package:senclaw_desktop/widgets/ui/ui.dart';

/// The press handler of a button, whichever button widget the screen uses.
VoidCallback? _onPressed(WidgetTester tester, Finder f) {
  final w = tester.widget(f);
  return switch (w) {
    ScButton() => w.onPressed,
    OutlinedButton() => w.onPressed,
    FilledButton() => w.onPressed,
    _ => throw StateError('not a button: ${w.runtimeType}'),
  };
}

bool _chipSelected(WidgetTester tester, Finder f) {
  final w = tester.widget(f);
  return switch (w) {
    ScFilterChip() => w.selected,
    FilterChip() => w.selected,
    _ => throw StateError('not a chip: ${w.runtimeType}'),
  };
}

Map<String, dynamic> _slSettings({bool enabled = false}) => {
      'enabled': enabled,
      'name': 'SenClaw',
      'description': 'A SenClaw personal agent',
      'listenHost': '0.0.0.0',
      'listenPort': 18791,
      'discoverable': true,
      'boardTitle': 'SLink',
      'workspaceDir': null,
      'defaultAssignee': null,
    };

/// Serves `/api/sen-link/*`, recording what was sent.
class _FakeApi implements ApiClient {
  _FakeApi({this.linkEnabled = false, this.migrated = const [], this.listenError});
  bool linkEnabled;
  final List<String> migrated;
  final String? listenError;
  Map<String, dynamic> probeReply = {
    'ok': true,
    'code': 'ok',
    'addr': 'mac-mini.local:18791',
    'resolved': ['192.168.1.20'],
    'reachable': true,
    'hidden': false,
    'card': {'name': 'Mac mini', 'version': '0.2.0', 'daemonId': '6f1c-0a', 'pairable': true},
    'error': null,
  };
  final calls = <(String, Object?)>[];
  /// What `GET /discovered` says, and the scan that `POST /scan` starts.
  List<Map<String, dynamic>> discovered = [];
  Map<String, dynamic> scanJob = {
    'scanId': 's1',
    'state': 'running',
    'scanned': 100,
    'total': 254,
    'port': 18791,
    'ranges': ['192.168.0.0/24'],
    'notes': <String>[],
    'found': <Map<String, dynamic>>[],
  };
  String scanStateNext = 'done';
  /// `GET /peers/p1/knowledge` fails like a daemon that predates the feature.
  bool knowledgeMissing = false;
  /// What `POST /peers/p1/recall` answers with an error, when set.
  String? recallError;
  List<Map<String, dynamic>> recallHits = [
    {'kind': 'fact', 'profile': 'main', 'text': 'The harbour office lease ends in March', 'when': '2025-10-09'},
    {'kind': 'note', 'profile': 'main', 'title': 'harbour berth fees', 'type': 'reference', 'text': 'Berth fees are paid quarterly', 'when': '2026-07-12'},
  ];
  List<Map<String, dynamic>> peers = [
    {
      'id': 'p1',
      'name': 'SenClaw B',
      'addr': '192.168.1.9:18788',
      'canSend': true,
      'autoRun': false,
      'assignee': null,
      'legacy': true,
      'online': false,
      'createdAt': '2026-10-10T00:00:00Z',
    }
  ];

  @override
  void updateConfig(AppConfig config) {}

  @override
  void dispose() {}

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, Duration? timeout}) async {
    calls.add(('GET $path', null));
    return switch (path) {
      '/api/sen-link/status' => {
          'settings': _slSettings(enabled: linkEnabled),
          'agentCard': {},
          'daemonId': '6f1c-aa',
          'peerCount': peers.length,
          'listening': linkEnabled && listenError == null ? '0.0.0.0:18791' : null,
          'listenError': listenError,
          'addresses': ['192.168.1.20', 'fd7a:115c:a1e0::5'],
          'migrated': migrated,
          'discovery': {'browsing': true, 'advertising': linkEnabled && listenError == null, 'error': null},
        },
      '/api/sen-link/discovered' => {'discovered': discovered, 'browsing': true, 'advertising': true, 'error': null},
      '/api/sen-link/scan/s1' => {...scanJob, 'state': scanStateNext, 'scanned': 254, 'found': discovered.isEmpty ? [] : [discovered.first]},
      '/api/sen-link/peers' => {'peers': peers},
      '/api/sen-link/peers/p1/knowledge' => _knowledgeView(),
      _ => <String, dynamic>{},
    };
  }

  Map<String, dynamic> _knowledgeView() {
    if (knowledgeMissing) throw ApiException(404, 'not found');
    final policy = (peers.first['knowledge'] as Map?)?.cast<String, dynamic>() ??
        {'facts': false, 'notes': false, 'profiles': <String>[], 'noteTypes': <String>[]};
    final open = (policy['facts'] == true || policy['notes'] == true) && (policy['profiles'] as List).isNotEmpty;
    return {
      'policy': policy,
      'preview': {
        'open': open,
        'profiles': [
          for (final p in policy['profiles'] as List)
            {
              'profile': p,
              'exists': true,
              'facts': policy['facts'] == true ? 1 : 0,
              'notes': policy['notes'] == true ? {'reference': 2} : <String, dynamic>{},
              'samples': ['harbour fees'],
              'excluded': {'dailyLogs': 3, 'conversationSummaries': 1, 'aboutTheOwner': 1, 'writtenInOneChat': 0, 'otherTypes': 0},
            }
        ],
      },
      'profiles': ['main', 'other'],
      'noteTypes': ['project', 'reference', 'feedback'],
    };
  }

  @override
  Future<dynamic> put(String path, {Object? body}) async {
    calls.add(('PUT $path', body));
    return body;
  }

  @override
  Future<dynamic> patch(String path, {Object? body}) async {
    calls.add(('PATCH $path', body));
    final p = {...peers.first, ...(body as Map).cast<String, dynamic>()};
    peers = [p];
    return p;
  }

  @override
  Future<dynamic> post(String path, {Object? body, Duration? timeout}) async {
    calls.add(('POST $path', body));
    if (path == '/api/sen-link/invites') {
      return {
        'code': 'K7MQ2XRP',
        'expiresAt': 1791600000,
        'port': 18791,
        'addresses': ['192.168.1.20', 'fd7a:115c:a1e0::5'],
        'listening': listenError == null,
        'listenError': listenError,
      };
    }
    if (path == '/api/sen-link/peers/p1/recall') {
      if (recallError != null) throw ApiException(502, recallError!);
      return {'v': 1, 'hits': recallHits, 'truncated': false, 'from': 'SenClaw B', 'untrusted': true};
    }
    if (path == '/api/sen-link/probe') return probeReply;
    if (path == '/api/sen-link/scan') return scanJob;
    if (path == '/api/sen-link/scan/s1/cancel') return {...scanJob, 'state': 'canceled'};
    if (path == '/api/sen-link/peers/pair') return {...peers.first, 'name': 'SenClaw C', 'addr': 'mac-mini.local:18791', 'legacy': false};
    return <String, dynamic>{};
  }

  @override
  Future<dynamic> delete(String path, {Object? body}) async {
    calls.add(('DELETE $path', body));
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, _FakeApi fake, Widget section) async {
  tester.view.physicalSize = const Size(1400, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(fake)],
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
      home: Scaffold(body: section),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Open peer `p1`'s row and switch to its Knowledge panel.
Future<void> _openKnowledge(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('sl-expand-p1')));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byKey(const ValueKey('sl-tabs-p1')), matching: find.text('Knowledge')));
  await tester.pumpAndSettle();
}

/// Unmount at the end of each test.
Future<void> _unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  testWidgets('SLink: invites need SLink on, and auto-run asks first', (tester) async {
    final fake = _FakeApi(linkEnabled: false);
    await _pump(tester, fake, const SenLinkSection());
    expect(find.text('Enable SLink and save first.'), findsOneWidget);
    expect(_onPressed(tester, find.byKey(const Key('sl-invite'))), isNull);
    expect(find.text('SenClaw B'), findsOneWidget);
    expect(find.byKey(const Key('sl-legacy')), findsOneWidget, reason: 'a peer paired by an older version is marked');
    expect(find.byKey(const Key('sl-listening')), findsNothing, reason: 'off: no listening line');

    // Turning auto-run on is confirmed, then PATCHed.
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('shell on this machine'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    final patch = fake.calls.lastWhere((c) => c.$1.startsWith('PATCH'));
    expect(patch.$1, 'PATCH /api/sen-link/peers/p1');
    expect((patch.$2 as Map)['autoRun'], true);
    await _unmount(tester);
  });

  testWidgets('SLink: an enabled daemon shows where it listens and hands out an invite code with the address to type', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());
    expect(find.text('Listening on 0.0.0.0:18791'), findsOneWidget);
    // This machine's addresses, IPv6 in brackets.
    expect(find.text('192.168.1.20:18791'), findsOneWidget);
    expect(find.text('[fd7a:115c:a1e0::5]:18791'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sl-invite')));
    await tester.pumpAndSettle();
    expect(find.text('K7MQ2XRP'), findsOneWidget);
    expect(find.text('Type this on the other SenClaw:'), findsOneWidget);
    expect(find.byKey(const Key('sl-invite-note')), findsOneWidget, reason: 'one code at a time, three tries');
    expect(find.text('192.168.1.20:18791'), findsNWidgets(2), reason: 'once in settings, once beside the invite');
    await _unmount(tester);
  });

  testWidgets('SLink: a listener that failed says why, and the invite warns', (tester) async {
    final fake = _FakeApi(linkEnabled: true, listenError: 'cannot listen on 0.0.0.0:18791: port already in use');
    await _pump(tester, fake, const SenLinkSection());
    expect(find.text('cannot listen on 0.0.0.0:18791: port already in use'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sl-invite')));
    await tester.pumpAndSettle();
    expect(find.text('cannot listen on 0.0.0.0:18791: port already in use'), findsNWidgets(2));
    await _unmount(tester);
  });

  testWidgets('SLink: a typed IP or name is checked, then paired with the code', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());

    // Pair needs both an address and a code; Check needs the address.
    expect(_onPressed(tester, find.byKey(const Key('sl-pair'))), isNull);
    expect(_onPressed(tester, find.byKey(const Key('sl-check'))), isNull);
    await tester.enterText(find.byKey(const Key('sl-pair-addr')), ' mac-mini.local ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sl-check')));
    await tester.pumpAndSettle();
    expect(fake.calls.lastWhere((c) => c.$1 == 'POST /api/sen-link/probe').$2, {'addr': 'mac-mini.local'});
    expect(find.textContaining('Found Mac mini at mac-mini.local:18791'), findsOneWidget);
    expect(find.textContaining('192.168.1.20'), findsWidgets);

    await tester.enterText(find.byKey(const Key('sl-pair-code')), 'K7MQ2XRP');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sl-pair')));
    await tester.pumpAndSettle();
    final pair = fake.calls.lastWhere((c) => c.$1 == 'POST /api/sen-link/peers/pair');
    expect(pair.$2, {'addr': 'mac-mini.local', 'code': 'K7MQ2XRP'});
    expect(find.textContaining('Found Mac mini'), findsNothing, reason: 'the check result is cleared once paired');
    await _unmount(tester);
  });

  testWidgets('SLink: a check that fails shows the daemon\'s reason; a peer without an invite says so', (tester) async {
    final fake = _FakeApi(linkEnabled: true)
      ..probeReply = {
        'ok': false,
        'code': 'not_lan',
        'addr': '8.8.8.8:18791',
        'resolved': ['8.8.8.8'],
        'reachable': false,
        'hidden': false,
        'card': null,
        'error': '8.8.8.8:18791 points outside the LAN (8.8.8.8); SLink only talks to private-network addresses',
      };
    await _pump(tester, fake, const SenLinkSection());
    await tester.enterText(find.byKey(const Key('sl-pair-addr')), '8.8.8.8');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sl-check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('points outside the LAN'), findsOneWidget);

    fake.probeReply = {
      ...fake.probeReply,
      'ok': true,
      'code': 'ok',
      'reachable': true,
      'error': null,
      'card': {'name': 'Mac mini', 'version': '0.2.0', 'daemonId': '6f1c-0a', 'pairable': false},
    };
    await tester.tap(find.byKey(const Key('sl-check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('It has no invite right now'), findsOneWidget);

    fake.probeReply = {...fake.probeReply, 'card': null, 'hidden': true};
    await tester.tap(find.byKey(const Key('sl-check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('hides its name'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('SLink: saving sends the listener settings and none of the hub-era keys', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());
    await tester.enterText(find.byKey(const Key('sl-listen-port')), '19000');
    await tester.tap(find.descendant(
        of: find.byKey(const Key('sl-discoverable')),
        matching: find.byType(Switch)));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('sl-save')));
    await tester.tap(find.byKey(const Key('sl-save')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final put = fake.calls.lastWhere((c) => c.$1 == 'PUT /api/sen-link/settings').$2 as Map;
    expect(put['listenPort'], 19000);
    expect(put['listenHost'], '0.0.0.0');
    expect(put['discoverable'], false);
    expect(put['enabled'], true);
    expect(put.containsKey('publicUrl'), isFalse);
    expect(put.containsKey('hubUrl'), isFalse);
    expect(fake.calls.where((c) => c.$1 == 'GET /api/sen-link/status').length, 2, reason: 'the status is read again after the save');

    // A port that is not a port is refused on the spot, nothing is sent.
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
    await tester.pump(const Duration(milliseconds: 300));
    final before = fake.calls.where((c) => c.$1.startsWith('PUT')).length;
    await tester.enterText(find.byKey(const Key('sl-listen-port')), '70000');
    await tester.ensureVisible(find.byKey(const Key('sl-save')));
    await tester.tap(find.byKey(const Key('sl-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.calls.where((c) => c.$1.startsWith('PUT')).length, before);
    expect(find.text('Listen port must be 1-65535.'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('SLink: peers removed because only a hub reached them are announced, and the notice can be closed', (tester) async {
    final fake = _FakeApi(linkEnabled: true, migrated: ['Mac mini', 'Office PC']);
    await _pump(tester, fake, const SenLinkSection());
    expect(find.textContaining('Mac mini, Office PC'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sl-migrated-close')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mac mini, Office PC'), findsNothing);
    await _unmount(tester);
  });

  Map<String, dynamic> seen({bool pairable = true}) => {
        'daemonId': '6f1c-0a',
        'name': 'Mac mini',
        'addrs': ['192.168.1.20', 'fd00::20'],
        'port': 18791,
        'pairable': pairable,
        'sources': ['mdns'],
        'seenSecsAgo': 3,
      };

  testWidgets('SLink: a SenClaw the network showed is listed, and Use puts it in the form and checks it', (tester) async {
    final fake = _FakeApi(linkEnabled: true)..discovered = [seen()];
    await _pump(tester, fake, const SenLinkSection());
    expect(find.text('Nearby SenClaws'), findsOneWidget);
    expect(find.text('Mac mini'), findsOneWidget);
    expect(find.text('192.168.1.20:18791'), findsWidgets);
    expect(find.text('has an invite'), findsOneWidget);
    expect(find.text('announced'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('sl-use-6f1c-0a')));
    await tester.tap(find.byKey(const Key('sl-use-6f1c-0a')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('sl-pair-addr'))).controller!.text, '192.168.1.20:18791');
    expect(fake.calls.lastWhere((c) => c.$1 == 'POST /api/sen-link/probe').$2, {'addr': '192.168.1.20:18791'});
    expect(find.textContaining('Found Mac mini'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('SLink: nothing seen says how it will show up; with SLink off the scan is closed', (tester) async {
    final on = _FakeApi(linkEnabled: true);
    await _pump(tester, on, const SenLinkSection());
    expect(find.textContaining('No other SenClaw seen yet'), findsOneWidget);
    expect(_onPressed(tester, find.byKey(const Key('sl-scan'))), isNotNull);
    await _unmount(tester);

    final off = _FakeApi(linkEnabled: false);
    await _pump(tester, off, const SenLinkSection());
    expect(find.text('Enable SLink to find other SenClaws.'), findsOneWidget);
    expect(_onPressed(tester, find.byKey(const Key('sl-scan'))), isNull);
    expect(off.calls.where((c) => c.$1 == 'GET /api/sen-link/discovered'), isEmpty, reason: 'no polling while SLink is off');
    await _unmount(tester);
  });

  testWidgets('SLink: a scan shows progress, ends with a summary, and refreshes the list', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());
    await tester.ensureVisible(find.byKey(const Key('sl-scan')));
    await tester.tap(find.byKey(const Key('sl-scan')));
    await tester.pump();
    await tester.pump();
    expect(fake.calls.last.$1, 'POST /api/sen-link/scan');
    expect(find.byKey(const Key('sl-scan-progress')), findsOneWidget);
    expect(find.text('100/254'), findsOneWidget);
    expect(_onPressed(tester, find.byKey(const Key('sl-scan'))), isNull, reason: 'one scan at a time');

    // The scan ends and finds a SenClaw: the next poll says so and the list is read again.
    fake.discovered = [seen(pairable: false)];
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('sl-scan-progress')), findsNothing);
    expect(find.text('Scan finished: 1 found on 192.168.0.0/24.'), findsOneWidget);
    expect(find.text('Mac mini'), findsOneWidget);
    final polls = fake.calls.where((c) => c.$1 == 'GET /api/sen-link/scan/s1').length;
    await tester.pump(const Duration(seconds: 3));
    expect(fake.calls.where((c) => c.$1 == 'GET /api/sen-link/scan/s1').length, polls, reason: 'polling stopped with the scan');
    await _unmount(tester);
  });

  testWidgets('SLink: a running scan can be canceled, and a scan that found nothing says where it looked', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());
    await tester.ensureVisible(find.byKey(const Key('sl-scan')));
    await tester.tap(find.byKey(const Key('sl-scan')));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('sl-scan-cancel')));
    await tester.pump();
    await tester.pump();
    expect(fake.calls.last.$1, 'POST /api/sen-link/scan/s1/cancel');
    expect(find.text('Scan canceled.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));

    // A second scan ends with nothing found.
    await tester.tap(find.byKey(const Key('sl-scan')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(find.text('Scan finished: no SenClaw on 192.168.0.0/24.'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('SLink: a peer the network has seen is marked online', (tester) async {
    final fake = _FakeApi(linkEnabled: true)..peers = [{..._FakeApi().peers.first, 'online': true, 'legacy': false}];
    await _pump(tester, fake, const SenLinkSection());
    expect(find.byKey(const Key('sl-online')), findsOneWidget);
    expect(find.byKey(const Key('sl-legacy')), findsNothing);
    await _unmount(tester);
  });

  testWidgets('SLink knowledge: closed until saved; a policy is chosen, saved, and previewed by the daemon\'s own counts', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());
    expect(find.byKey(const Key('sl-shares')), findsNothing);

    await _openKnowledge(tester);
    expect(find.byKey(const Key('sl-k-closed')), findsOneWidget);
    expect(find.byKey(const Key('sl-k-nothing')), findsOneWidget);
    VoidCallback? save() => _onPressed(tester, find.byKey(const Key('sl-k-save')));
    expect(save(), isNull, reason: 'nothing to save yet');
    expect(find.byKey(const ValueKey('sl-k-type-project')), findsNothing, reason: 'note types show once notes are on');

    await tester.tap(find.byKey(const Key('sl-k-facts')));
    await tester.tap(find.byKey(const Key('sl-k-notes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sl-k-profile-main')));
    await tester.pumpAndSettle();
    expect(save(), isNotNull);
    // The defaults are shown as ticked, and feedback is not one of them.
    expect(_chipSelected(tester, find.byKey(const ValueKey('sl-k-type-reference'))), isTrue);
    expect(_chipSelected(tester, find.byKey(const ValueKey('sl-k-type-feedback'))), isFalse);

    await tester.tap(find.byKey(const Key('sl-k-save')));
    await tester.pumpAndSettle();
    final patch = fake.calls.lastWhere((c) => c.$1 == 'PATCH /api/sen-link/peers/p1').$2 as Map;
    expect(patch['knowledge'], {'facts': true, 'notes': true, 'profiles': ['main'], 'noteTypes': ['project', 'reference']},
        reason: 'the shown note types are sent explicitly');
    expect(find.byKey(const Key('sl-k-closed')), findsNothing);
    expect(find.byKey(const Key('sl-shares')), findsOneWidget, reason: 'the row says it is sharing');
    expect(find.byKey(const ValueKey('sl-k-preview-main')), findsOneWidget);
    expect(find.textContaining('day logs 3'), findsOneWidget, reason: 'what stays home is the daemon\'s count');
    expect(find.textContaining('harbour fees'), findsOneWidget);
    expect(save(), isNull, reason: 'saved settings leave nothing to save');
    await _unmount(tester);
  });

  testWidgets('SLink knowledge: Revert drops an edit; clearing the profiles closes it again', (tester) async {
    final fake = _FakeApi(linkEnabled: true)
      ..peers = [
        {..._FakeApi().peers.first, 'knowledge': {'facts': true, 'notes': false, 'profiles': ['main'], 'noteTypes': <String>[]}}
      ];
    await _pump(tester, fake, const SenLinkSection());
    expect(find.byKey(const Key('sl-shares')), findsOneWidget);
    await _openKnowledge(tester);
    expect(_chipSelected(tester, find.byKey(const ValueKey('sl-k-profile-main'))), isTrue);

    await tester.tap(find.byKey(const Key('sl-k-notes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sl-k-revert')));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byKey(const Key('sl-k-notes'))).value, isFalse);

    await tester.tap(find.byKey(const ValueKey('sl-k-profile-main')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sl-k-save')));
    await tester.pumpAndSettle();
    expect((fake.calls.lastWhere((c) => c.$1 == 'PATCH /api/sen-link/peers/p1').$2 as Map)['knowledge']['profiles'], isEmpty);
    expect(find.byKey(const Key('sl-shares')), findsNothing);
    expect(find.byKey(const Key('sl-k-closed')), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('SLink knowledge: asking shows the answers as words from another machine; a refusal shows the daemon\'s sentence', (tester) async {
    final fake = _FakeApi(linkEnabled: true);
    await _pump(tester, fake, const SenLinkSection());
    await _openKnowledge(tester);

    await tester.enterText(find.byKey(const Key('sl-k-question')), 'harbour');
    await tester.tap(find.byKey(const Key('sl-k-ask')));
    await tester.pumpAndSettle();
    expect(fake.calls.lastWhere((c) => c.$1 == 'POST /api/sen-link/peers/p1/recall').$2, {'query': 'harbour'});
    expect(find.byKey(const ValueKey('sl-k-hit-0')), findsOneWidget);
    expect(find.textContaining('lease ends in March'), findsOneWidget);
    expect(find.textContaining('harbour berth fees'), findsOneWidget);
    expect(find.byKey(const Key('sl-k-untrusted')), findsOneWidget);

    fake.recallError = '`SenClaw B` has not shared its knowledge with this machine; its owner can allow it in Settings → SLink';
    await tester.tap(find.byKey(const Key('sl-k-ask')));
    await tester.pumpAndSettle();
    expect(find.textContaining('has not shared its knowledge'), findsOneWidget);
    expect(find.byKey(const ValueKey('sl-k-hit-0')), findsNothing, reason: 'the old answer is gone');

    fake.recallError = null;
    fake.recallHits = [];
    await tester.tap(find.byKey(const Key('sl-k-ask')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sl-k-nomatch')), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('SLink knowledge: a daemon that predates the feature says so instead of showing a dead form', (tester) async {
    final fake = _FakeApi(linkEnabled: true)..knowledgeMissing = true;
    await _pump(tester, fake, const SenLinkSection());
    await _openKnowledge(tester);
    expect(find.textContaining('Could not load the sharing settings'), findsOneWidget);
    expect(find.byKey(const Key('sl-k-facts')), findsNothing);
    await _unmount(tester);
  });

  test('a policy reads as closed when the daemon sends none, and compares without regard to order', () {
    expect(SlKnowledgePolicy.fromJson(null).open, isFalse);
    expect(SlKnowledgePolicy.fromJson({'facts': true}).open, isFalse, reason: 'a switch with no profile shares nothing');
    final a = SlKnowledgePolicy.fromJson({'facts': true, 'profiles': ['b', 'a'], 'noteTypes': ['reference', 'project']});
    expect(a.sameAs(SlKnowledgePolicy.fromJson({'facts': true, 'profiles': ['a', 'b'], 'noteTypes': ['project', 'reference']})), isTrue);
    expect(a.open, isTrue);
    expect(const SlKnowledgePolicy(notes: true).shownTypes, ['project', 'reference']);
  });

  test('task states read as words', () {
    expect(taskStateLabel('TASK_STATE_INPUT_REQUIRED'), 'input required');
  });
}
