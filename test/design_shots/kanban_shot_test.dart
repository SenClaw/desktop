@Tags(['screenshot'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/kanban/kanban_providers.dart';
import 'package:senclaw_desktop/features/kanban/kanban_screen.dart';
import 'package:senclaw_desktop/features/projects/projects_provider.dart';

import '../support/design_shot.dart';
import '../support/fake_ws.dart';

Map<String, dynamic> _card(int id, int col, String title,
        {String? priority, List<String> labels = const [], String? assignee, int total = 0, int done = 0, bool isDone = false}) =>
    {'id': id, 'column_id': col, 'title': title, 'description': '', 'priority': priority, 'assignee': assignee, 'labels': labels, 'done': isDone, 'comment_count': 0, 'open_deps': 0, 'child_total': total, 'child_done': done};

Map<String, dynamic> _col(int id, String title, String role, String color, List<Map<String, dynamic>> cards) =>
    {'id': id, 'title': title, 'role': role, 'color': color, 'cards': cards};

final _columns = [
  _col(1, 'Backlog', 'todo', '#8C8C8C', [
    _card(11, 1, 'Settings: mục Suy nghĩ & todo', labels: ['chờ daemon']),
    _card(12, 1, 'Web-app: rail mới', labels: ['web']),
    _card(13, 1, 'Chuỗi thinking trong dock', labels: ['chờ API']),
  ]),
  _col(2, 'Ready', 'ready', '#FAAD14', [
    _card(14, 2, 'Build release và cài lại', priority: 'high'),
    _card(15, 2, 'Thiết kế màn MCP servers'),
  ]),
  _col(3, 'Doing', 'in_progress', '#5BBFE8', [
    _card(16, 3, 'Space: Ghi chú theo canvas', priority: 'medium', assignee: 'worker-1', total: 4, done: 2),
    _card(17, 3, 'Lịch: dòng thời gian ngày', assignee: 'worker-2', total: 3, done: 1),
  ]),
  _col(4, 'Done', 'done', '#73D13D', [
    _card(18, 4, 'Knowledge: thẻ fact + chi tiết', labels: ['xong'], isDone: true),
    _card(19, 4, 'Launcher: Đang chạy / Tất cả', labels: ['xong'], isDone: true),
  ]),
];

List<Map<String, dynamic>> _boards() => [
      {'id': 1, 'title': 'Desktop redesign', 'description': '', 'project_id': 'p1', 'column_count': 4, 'card_count': 9, 'effective_workspace_dir': '~/Projects/SenClaw/desktop'},
      {'id': 2, 'title': 'Thinking + todo', 'description': '', 'project_id': 'p1', 'column_count': 4, 'card_count': 8},
      {'id': 3, 'title': 'Reach P5-P7', 'description': '', 'project_id': 'p2', 'column_count': 4, 'card_count': 9},
    ];

FixtureApi _api() => FixtureApi({
      '/api/projects': {'projects': [
        {'id': 'p1', 'name': 'senclaw', 'root': '~/x'},
        {'id': 'p2', 'name': 'app-reach', 'root': '~/y'},
      ]},
      '/api/kanban/boards': _boards(),
      '/api/kanban/board': {'columns': _columns},
      '/api/kanban/activity': {'running': [_card(16, 3, 'Space: Ghi chú theo canvas')], 'recent': []},
      '/api/kanban/card': {
        'card': {..._card(16, 3, 'Space: Ghi chú theo canvas', priority: 'medium', assignee: 'worker-1', labels: ['thinking high']), 'description': 'Danh sách bên trái có nhãn #hashtag, trình soạn bên phải, gắn với sự kiện và dự án.'},
        'comments': [
          {'id': 1, 'author': 'worker-1', 'body': 'Giữ RichText ở dòng phụ để test cũ vẫn chạy.', 'kind': 'comment', 'created_at': 1792300000},
        ],
        'links': [],
      },
    });

void main() {
  final ov = (FixtureApi api) => [
        apiClientProvider.overrideWithValue(api),
        wsClientProvider.overrideWithValue(FakeWs()),
      ];

  testWidgets('Projects', (tester) async {
    await designShot(tester,
        name: 'Projects', child: const KanbanScreen(), overrides: ov(_api()));
  });

  testWidgets('BoardDetail', (tester) async {
    await designShot(tester,
        name: 'BoardDetail',
        child: const KanbanScreen(),
        overrides: [
          ...ov(_api()),
          openBoardProvider.overrideWith((ref) => 1),
        ],
        before: (tester, container) async {
          // Open the card the artboard shows.
          await tester.tap(find.textContaining('Ghi chú theo canvas').first);
          await tester.pump(const Duration(milliseconds: 300));
        });
  });
}
