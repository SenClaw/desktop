@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/kanban/kanban_templates_panel.dart';

import '../support/design_shot.dart';

void main() {
  testWidgets('BoardTemplates', (tester) async {
    final api = FixtureApi({
      '/api/kanban/templates': [
        {
          'id': 'software', 'name': 'Phần mềm', 'description': 'Quy trình code có review', 'builtin': true,
          'columns': [
            {'title': 'Backlog', 'color': '#8C8C8C'},
            {'title': 'Đang làm', 'color': '#5BBFE8'},
            {'title': 'Review', 'color': '#FAAD14'},
            {'title': 'Xong', 'color': '#73D13D'},
          ]
        },
        {
          'id': 'support', 'name': 'Hỗ trợ khách', 'description': 'Ticket theo trạng thái khách', 'builtin': false,
          'columns': [
            {'title': 'Mới'}, {'title': 'Đang xử lý'}, {'title': 'Đóng'},
          ]
        },
      ],
    });
    await designShot(tester,
        name: 'BoardTemplates',
        child: const KanbanTemplatesPanel(),
        overrides: [apiClientProvider.overrideWithValue(api)]);
    // ignore: avoid_print
    print(api.calls);
  });
}
