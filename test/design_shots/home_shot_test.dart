@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/prefs.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/dashboard/dashboard_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/design_shot.dart';
import '../support/fake_ws.dart';

void main() {
  testWidgets('Home', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final ws = FakeWs();
    final now = DateTime.now();
    int at(int h, int m) =>
        DateTime(now.year, now.month, now.day, h, m).millisecondsSinceEpoch;
    final api = FixtureApi({
      '/api/browser-agent/approvals': {
        'approvals': [
          {
            'approval_id': 'a1', 'task_id': 't1', 'chat': 'Session Đặt lịch',
            'goal': 'Gửi form “Đặt lịch khám”', 'action': 'Gửi form “Đặt lịch khám”',
            'operation': 'CLICK', 'driver': 'chrome', 'waiting_secs': 240,
          }
        ]
      },
      '/api/background/stats': {
        'window': '7d',
        'attention': [
          {'task_id': 'b1', 'title': 'Tóm tắt email sáng', 'status': 'active', 'consecutive_failures': 2}
        ]
      },
      '/api/space/calendar/events': [
        {'id': 'e1', 'title': 'Họp sprint', 'start_at': at(9, 0), 'end_at': at(10, 0)},
        {'id': 'e2', 'title': 'Gọi Lan về hợp đồng', 'start_at': at(14, 0), 'end_at': at(15, 0)},
      ],
      '/api/space/schedules': [
        {'id': 's1', 'label': 'Giá vàng hằng ngày', 'next_run': DateTime(now.year, now.month, now.day, 12, 30).toIso8601String()},
      ],
      '/api/projects': [
        {
          'id': 'p1', 'name': 'Dự án senclaw', 'root': '/x', 'description': '',
          'factsWrite': 'project', 'inheritCommon': true, 'createdAt': 1, 'updatedAt': 5,
          'archivedAt': null, 'chatCount': 4, 'rootExists': true, 'hasClaudeMd': false, 'isGit': true,
        }
      ],
      '/api/space/apps': [
        for (final n in ['Email', 'SSH', 'Kaen', 'Reach'])
          {'id': n.toLowerCase(), 'name': n, 'manifest': {'icon': n[0]}}
      ],
    });
    await designShot(
      tester,
      name: 'Home',
      child: const DashboardScreen(),
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api),
        wsClientProvider.overrideWithValue(ws),
      ],
      before: (t, container) async {
        ws.emit({
          'type': 'groups',
          'groups': [
            {'jid': 'web:a', 'name': 'Thiết kế lại UI desktop', 'lastActivity': now.millisecondsSinceEpoch - 720000, 'unread': 0},
            {'jid': 'web:b', 'name': 'Giá vàng hôm nay', 'lastActivity': now.millisecondsSinceEpoch - 3600000, 'unread': 2},
          ],
        });
        await t.pump(const Duration(milliseconds: 200));
        await t.pump(const Duration(milliseconds: 200));
      },
    );
  });
}
