@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/prefs.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/background/bg_processes.dart';
import 'package:flutter/foundation.dart';
import 'package:senclaw_desktop/features/chat/agents_provider.dart';
import 'package:senclaw_desktop/features/chat/audio_service.dart';
import 'package:senclaw_desktop/features/chat/chat_screen.dart';
import 'package:senclaw_desktop/features/dock/right_dock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/design_shot.dart';
import '../support/fake_ws.dart';

const _jid = 'web:senclaw:abc';

/// Stands in for [AudioService], whose AudioPlayer opens an events channel
/// with a random id that no test handler can answer.
class _SilentAudio implements AudioService {
  @override
  final speaking = ValueNotifier<String?>(null);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  Future<void> shot(WidgetTester tester, String name,
      {bool newChat = false,
      int dockTab = 0,
      Map<String, Object?> routes = const {}}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final ws = FakeWs();
    final now = DateTime.now();
    final api = FixtureApi({
      '/api/llm': {'configs': []},
      '/api/workspace/list': {'path': '/Users/nguyen/Projects/senclaw/src', 'entries': [
        {'name': 'agent', 'isDir': true}, {'name': 'gateway', 'isDir': true},
        {'name': 'parser.rs', 'isDir': false}, {'name': 'lib.rs', 'isDir': false},
        {'name': 'Cargo.toml', 'isDir': false},
      ]},
      ...routes,
    });
    String ts(int minAgo) =>
        now.subtract(Duration(minutes: minAgo)).toIso8601String();
    await designShot(
      tester,
      name: name,
      child: const ChatScreen(),
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        audioServiceProvider.overrideWithValue(_SilentAudio()),
        apiClientProvider.overrideWithValue(api),
        wsClientProvider.overrideWithValue(ws),
        bgProcessesProvider
            .overrideWith((ref) => Stream.value(const <BgProcess>[])),
        selectedJidProvider.overrideWith((ref) => newChat ? null : _jid),
        dockVisibleProvider.overrideWith((ref) => !newChat),
        dockTabProvider.overrideWith((ref) => dockTab),
      ],
      before: (t, container) async {
        ws.emit({
          'type': 'groups',
          'groups': [
            {'jid': _jid, 'name': 'Sửa test parser fail', 'folder': 'senclaw', 'groupType': 'code',
             'lastActivity': now.millisecondsSinceEpoch - 60000,
             'allowedWorkDirs': ['/Users/nguyen/Projects/senclaw']},
            {'jid': 'web:b', 'name': 'Giá vàng hôm nay', 'folder': 'main', 'lastActivity': now.millisecondsSinceEpoch - 3600000},
            {'jid': 'web:c', 'name': 'Thiết kế lại UI desktop', 'folder': 'senclaw', 'lastActivity': now.millisecondsSinceEpoch - 86400000 * 9},
            {'jid': 'web:d', 'name': 'Refactor auth', 'folder': 'main', 'lastActivity': now.millisecondsSinceEpoch - 86400000 * 10},
          ],
        });
        await t.pump(const Duration(milliseconds: 100));
        if (!newChat) {
          ws.emit({
            'type': 'history:load',
            'groupJid': _jid,
            'messages': [
              {'id': '1', 'role': 'user', 'text': 'test parser fail, sửa giúp', 'timestamp': ts(9)},
              {'id': '2', 'role': 'agent', 'text': '<think>Cần đọc test thất bại trước.</think>', 'timestamp': ts(8)},
              {'id': '3', 'role': 'tool', 'toolName': 'Read', 'title': 'Read tests/parser.rs', 'summary': 'tests/parser.rs', 'ok': true, 'timestamp': ts(7)},
              {'id': '4', 'role': 'tool', 'toolName': 'Grep', 'title': 'Grep parse_range', 'summary': '4 kết quả', 'ok': true, 'timestamp': ts(7)},
              {'id': '5', 'role': 'tool', 'toolName': 'Edit', 'title': 'Edit src/parser.rs', 'summary': 'src/parser.rs', 'ok': true, 'timestamp': ts(5)},
              {'id': '6', 'role': 'agent', 'text': 'Đã sửa `parse_range` ở src/parser.rs:88: đầu mút cuối giờ loại trừ, khớp với test. Còn 1 test khác lỗi do fixture cũ, cần xem tiếp.', 'timestamp': ts(2)},
            ],
          });
          ws.emit({
            'type': 'agent:todos',
            'agentJid': _jid,
            'todos': [
              {'content': 'Read the failing test', 'status': 'completed', 'activeForm': 'Reading the failing test'},
              {'content': 'Fix parser off-by-one', 'status': 'in_progress', 'activeForm': 'Fixing parser off-by-one'},
              {'content': 'Run cargo test', 'status': 'pending', 'activeForm': 'Running cargo test'},
            ],
          });
        }
        await t.pump(const Duration(milliseconds: 200));
        await t.pump(const Duration(milliseconds: 200));
      },
    );
  }

  testWidgets('Main', (tester) => shot(tester, 'Main'));
  testWidgets('NewSession', (tester) => shot(tester, 'NewSession', newChat: true));
  testWidgets('DockFiles', (tester) => shot(tester, 'DockFiles', dockTab: 2));
  testWidgets('DockTerminal', (tester) => shot(tester, 'DockTerminal', dockTab: 4));
}
