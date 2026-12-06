@Tags(['screenshot'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:senclaw_desktop/core/prefs.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/plugins/plugins_screen.dart';

import '../support/design_shot.dart';

FixtureApi _api() => FixtureApi({
      '/api/skills': {
        'skills': [
          {'name': 'web-research', 'description': 'Tìm và đọc nhiều nguồn, trích dẫn', 'source': 'bundled'},
          {'name': 'gold-price-vn', 'description': 'Giá vàng SJC, PNJ, thế giới', 'source': 'clawhub-managed'},
          {'name': 'flutter-i18n', 'description': 'Thêm chuỗi EN + VI đúng quy ước', 'source': 'workspace'},
          {'name': 'ssh-safe-exec', 'description': 'Chạy lệnh qua guard của app SSH', 'source': 'app:ssh'},
          {'name': 'pdf-extract', 'description': 'Đọc bảng và form trong PDF', 'source': 'global'},
        ],
      },
      '/api/subagents': {
        'subagents': [
          {'name': 'researcher', 'description': 'Tìm kiếm và tổng hợp', 'model': 'claude-sonnet', 'tools': ['Read'], 'enabled': true},
        ],
      },
      '/api/mcp-servers': {
        'servers': [
          {'name': 'senclaw-core', 'description': 'Wiki, workspace, memory', 'builtin': true, 'transport': 'http', 'enabled': true,
           'tools': [{'name': 'core_status', 'description': 'x'}, {'name': 'wiki_search', 'description': 'y'}]},
          {'name': 'postgres-local', 'description': 'Truy vấn Postgres cục bộ', 'builtin': false, 'transport': 'stdio', 'enabled': true, 'tools': []},
          {'name': 'reach', 'description': 'Agent-Reach', 'builtin': false, 'transport': 'http', 'enabled': true,
           'env': {'SENCLAW_SPACE_APP_ID': 'reach'}, 'tools': [{'name': 'reach_search', 'description': 'z'}]},
        ],
      },
      '/api/hooks': {
        'hooks': {
          'PreToolUse': [
            {'matcher': 'Bash', 'hooks': [{'type': 'command', 'command': './guard.sh'}]},
          ],
          'Stop': [
            {'hooks': [{'type': 'command', 'command': 'notify-done'}]},
          ],
        },
      },
      '/api/kits/available': {
        'kits': [
          {'sourceId': 's', 'sourceName': 'SenClaw Hub', 'name': 'ak-engineer', 'description': 'Skill + agent cho quy trình code', 'version': '1.2.0', 'installable': true, 'installedVersion': '1.1.0'},
          {'sourceId': 's', 'sourceName': 'SenClaw Hub', 'name': 'marketing-vn', 'description': 'Copy, email, quảng cáo tiếng Việt', 'version': '0.4.0', 'installable': true, 'installedVersion': '0.4.0'},
          {'sourceId': 's', 'sourceName': 'SenClaw Hub', 'name': 'data-analyst', 'description': 'SQL, biểu đồ, báo cáo', 'version': '2.0.0', 'installable': true},
        ],
      },
      '/api/kits': {
        'kits': [
          {'id': 'ak-engineer', 'name': 'ak-engineer', 'version': '1.1.0', 'description': 'Skill + agent cho quy trình code', 'installedAt': '2026-11-20T08:00:00Z',
           'items': [for (var i = 0; i < 32; i++) {'type': 'skill', 'name': 's$i', 'status': 'created'}, for (var i = 0; i < 9; i++) {'type': 'agent', 'name': 'a$i', 'status': 'created'}],
           'params': {}},
          {'id': 'marketing-vn', 'name': 'marketing-vn', 'version': '0.4.0', 'description': 'Copy, email, quảng cáo tiếng Việt', 'installedAt': '2026-11-22T08:00:00Z',
           'items': [for (var i = 0; i < 8; i++) {'type': 'skill', 'name': 'm$i', 'status': 'created'}], 'params': {}},
        ],
      },
      '/api/patterns/catalog': {'catalog': <dynamic>[]},
      '/api/patterns': {
        'patterns': [
          {'name': 'summarize', 'source': 'fabric', 'description': 'Tóm tắt văn bản thành ý chính', 'writable': false},
          {'name': 'extract_wisdom', 'source': 'fabric', 'description': 'Rút ý hay, trích dẫn, bài học', 'writable': false},
          {'name': 'viet_email', 'source': 'của bạn', 'description': 'Viết email tiếng Việt lịch sự', 'writable': true},
          {'name': 'review_code', 'source': 'fabric', 'description': 'Rà code, liệt kê lỗi', 'writable': false},
        ],
        'sources': [
          {'id': 'fabric', 'name': 'fabric', 'kind': 'git', 'enabled': true, 'count': 3, 'url': 'https://github.com/danielmiessler/fabric', 'ref': 'main'},
          {'id': 'user', 'name': 'Của bạn', 'kind': 'user', 'enabled': true, 'count': 1},
        ],
        'strategies': <dynamic>[],
      },
    });

Future<void> _shot(WidgetTester tester, String name, String section) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await designShot(tester,
        name: name,
        child: const PluginsScreen(),
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(_api()),
          pluginsSectionProvider.overrideWith((ref) => section),
        ]);
}

void main() {
  testWidgets('Extensions', (t) => _shot(t, 'Extensions', 'skills'));
  testWidgets('ExtMcp', (t) => _shot(t, 'ExtMcp', 'mcp'));
  testWidgets('ExtHooks', (t) => _shot(t, 'ExtHooks', 'hooks'));
  testWidgets('ExtPatterns', (t) => _shot(t, 'ExtPatterns', 'patterns'));
  testWidgets('ExtKits', (t) => _shot(t, 'ExtKits', 'kits'));
}
