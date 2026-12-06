@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/plugins/cowork_panel.dart';

import '../support/design_shot.dart';

Map<String, dynamic> _team(String id, String name, List<String> roles) => {
      'id': id,
      'name': name,
      'manager_folder': 'lead',
      'members': [for (final r in roles) {'folder': r.toLowerCase(), 'role': r}],
    };

List<Map<String, dynamic>> _tasks(int done, int total, {bool active = false}) => [
      for (var i = 0; i < total; i++)
        {'id': 't$i', 'title': 'Việc $i', 'status': i < done ? 'done' : (active && i == done ? 'in_progress' : 'todo'), 'priority': 'medium'},
    ];

void main() {
  testWidgets('Teams', (tester) async {
    final api = FixtureApi({
      '/api/cowork/teams': [
        _team('t1', 'Nghiên cứu thị trường cà phê', ['Lead', 'Researcher', 'Writer']),
        _team('t2', 'Review PR desktop', ['Lead', 'Reviewer']),
      ],
      '/api/cowork/teams/t1/tasks': _tasks(6, 11, active: true),
      '/api/cowork/teams/t2/tasks': _tasks(4, 4),
    });
    await designShot(tester,
        name: 'Teams',
        child: const CoworkPanel(),
        overrides: [apiClientProvider.overrideWithValue(api)]);
  });
}
