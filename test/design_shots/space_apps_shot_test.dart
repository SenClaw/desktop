@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:senclaw_desktop/core/prefs.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/cognitive/facts_panel.dart';
import 'package:senclaw_desktop/features/space/space_providers.dart';
import 'package:senclaw_desktop/features/space/space_screen.dart';
import 'package:senclaw_desktop/features/wiki/wiki_screen.dart';

import 'package:senclaw_desktop/widgets/section_scaffold.dart';

import '../support/design_shot.dart';

Map<String, dynamic> _app(String id, String name, String desc) => {
      'id': id,
      'enabled': true,
      'manifest': {'name': name, 'description': desc, 'icon': '🧩', 'url': '/'},
    };

String _iso(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();

void main() {
  testWidgets('Apps', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = FixtureApi({
      '/api/space/apps': [
        _app('email', 'Email', 'guard: smart'),
        _app('ssh', 'SSH', ''),
        _app('reach', 'Reach', ''),
        _app('kaen', 'Kaen', ''),
        _app('fb', 'Facebook Pro', ''),
        _app('oasis', 'Oasis', ''),
        _app('mind', 'Mindmap', ''),
        _app('weather', 'Weather', 'có widget'),
        _app('db', 'DB Manager', ''),
      ],
    });
    await designShot(tester,
        name: 'Apps',
        child: const HubEmbed(child: SpaceAppsScreen()),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          prefsProvider.overrideWithValue(prefs),
        ],
        before: (t, container) async {
          final apps = await container.read(spaceAppsProvider.future);
          for (final a in apps.take(3)) {
            container.read(runningAppsProvider.notifier).open(a);
          }
          container.read(runningAppsProvider.notifier).background();
          await t.pump(const Duration(milliseconds: 200));
        });
  });

  testWidgets('Schedules', (tester) async {
    final api = FixtureApi({
      '/api/space/schedules': [
        {
          'id': 'g1', 'label': 'Giá vàng hằng ngày',
          'prompt': 'Tìm kiếm lấy chi tiết giá vàng hôm nay — truy cập và trích xuất bảng giá SJC, PNJ và giá thế giới, so với hôm qua.',
          'schedule_type': 'cron', 'schedule_value': '30 12 * * *', 'status': 'active',
          'next_run': _iso(const Duration(hours: 2)),
          'last_run': _iso(const Duration(hours: -22)), 'last_status': 'success',
        },
        {
          'id': 'w1', 'label': 'Báo cáo tuần senclaw',
          'prompt': 'Tổng hợp commit, card xong, việc còn lại',
          'schedule_type': 'cron', 'schedule_value': '0 8 * * 1', 'status': 'active',
          'next_run': _iso(const Duration(days: 2)),
        },
        {
          'id': 'n1', 'label': 'Nhắc uống nước', 'prompt': 'Nhắn một câu ngắn',
          'schedule_type': 'cron', 'schedule_value': '0 9 * * 1-5', 'status': 'paused',
        },
      ],
    });
    await designShot(tester,
        name: 'Schedules',
        child: const HubEmbed(child: SchedulesPanel()),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          factChatTitlesProvider.overrideWithValue({
            'schedule:g1': 'Giá vàng hôm nay',
            'schedule:w1': 'senclaw · báo cáo',
          }),
        ],
        before: (t, _) async {
          await t.tap(find.text('Giá vàng hằng ngày'));
          await t.pump(const Duration(milliseconds: 200));
        });
  });

  testWidgets('SpaceNotes', (tester) async {
    int ms(Duration d) =>
        DateTime.now().subtract(d).millisecondsSinceEpoch;
    final api = FixtureApi({
      '/api/space/notes': [
        {'id': 'n1', 'title': 'Họp sprint 06/12', 'body': 'Chốt rail mới, Settings nhóm 4 phần, todo strip\n\n## Việc tiếp theo\n\n- [x] Settings nhóm 4 phần, có ô tìm\n- [x] Dải todo trên ô nhập chat\n- [ ] Chuỗi thinking — chờ API daemon\n- [ ] Build bản release và cài lại',
          'tags': ['họp', 'senclaw'], 'pinned': false, 'created_at': ms(const Duration(hours: 3)), 'updated_at': ms(const Duration(hours: 3))},
        {'id': 'n2', 'title': 'Ý tưởng: thinking chain', 'body': 'Gắn mỗi bước nghĩ với mục todo...', 'tags': ['ý-tưởng'], 'pinned': false, 'created_at': ms(const Duration(days: 1)), 'updated_at': ms(const Duration(days: 1))},
        {'id': 'n3', 'title': 'Danh sách đọc tháng 12', 'body': 'Designing Data-Intensive Apps', 'tags': ['đọc'], 'pinned': false, 'created_at': ms(const Duration(days: 3)), 'updated_at': ms(const Duration(days: 3))},
        {'id': 'n4', 'title': 'Dọn ổ đĩa', 'body': '~/Library/Caches 14 GB, Docker...', 'tags': <String>[], 'pinned': false, 'created_at': ms(const Duration(days: 7)), 'updated_at': ms(const Duration(days: 7))},
      ],
    });
    await designShot(tester,
        name: 'SpaceNotes',
        child: const HubEmbed(child: NotesScreen()),
        overrides: [apiClientProvider.overrideWithValue(api)],
        before: (t, _) async {
          await t.tap(find.text('Họp sprint 06/12'));
          await t.pump(const Duration(milliseconds: 400));
        });
  });

  testWidgets('SpaceCalendar', (tester) async {
    final today = DateTime.now();
    int at(int dayOffset, int h, [int m = 0]) => DateTime(today.year, today.month, today.day + dayOffset, h, m).millisecondsSinceEpoch;
    final api = FixtureApi({
      '/api/space/calendar/events': [
        {'id': 'e1', 'title': 'Họp sprint', 'start_at': at(0, 9), 'end_at': at(0, 10), 'all_day': false, 'location': 'Google Meet'},
        {'id': 'e2', 'title': 'Gọi Lan về hợp đồng', 'start_at': at(0, 14), 'end_at': at(0, 14, 30), 'all_day': false},
        {'id': 'e3', 'title': 'Họp khách', 'start_at': at(-2, 10), 'end_at': at(-2, 11), 'all_day': false},
        {'id': 'e4', 'title': 'Báo cáo tuần', 'start_at': at(2, 8), 'end_at': at(2, 9), 'all_day': false},
        {'id': 'e5', 'title': 'Deadline v0.3', 'start_at': at(5, 0), 'end_at': at(5, 23, 59), 'all_day': true},
      ],
      '/api/space/schedules': [],
    });
    await designShot(tester,
        name: 'SpaceCalendar',
        child: const HubEmbed(child: CalendarScreen()),
        overrides: [apiClientProvider.overrideWithValue(api)]);
  });

  testWidgets('SpaceWiki', (tester) async {
    final api = FixtureApi({
      '/api/wiki/tree': {
        'tree': [
          {'name': 'senclaw', 'path': 'senclaw', 'type': 'dir', 'children': [
            {'name': 'Kiến trúc daemon', 'path': 'senclaw/a.md', 'type': 'file'},
            {'name': 'Quy trình cài app thật', 'path': 'senclaw/b.md', 'type': 'file'},
            {'name': 'Runtime protocol', 'path': 'senclaw/c.md', 'type': 'file'},
          ]},
          {'name': 'kaen', 'path': 'kaen', 'type': 'dir', 'children': []},
          {'name': 'nghiên-cứu', 'path': 'nc', 'type': 'dir', 'children': []},
        ],
      },
      '/api/wiki/stats': {'totalFiles': 58, 'totalDirs': 4, 'byTag': []},
      '/api/wiki/tags': {'tags': ['senclaw', 'build']},
      '/api/wiki/file': {
        'content': '# Quy trình cài app thật\n\n## 1. Sao lưu\n\nSao lưu 4 DB bằng sqlite3 -readonly .backup.\n\n## 2. Build\n\n```\nflutter build macos --release\n```\n\n## 3. Thay app\n\nDừng app và daemon.',
      },
    });
    await designShot(tester,
        name: 'SpaceWiki',
        child: const HubEmbed(child: WikiScreen()),
        overrides: [apiClientProvider.overrideWithValue(api)],
        before: (t, container) async {
          await t.tap(find.text('senclaw'));
          await t.pump(const Duration(milliseconds: 200));
          await t.tap(find.text('Quy trình cài app thật'));
          await t.pump(const Duration(milliseconds: 400));
        });
  });
}
