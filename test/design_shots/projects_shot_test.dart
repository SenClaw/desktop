@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/projects/projects_provider.dart';
import 'package:senclaw_desktop/features/projects/projects_screen.dart';

import '../support/design_shot.dart';

final _projects = [
  {'id': 'p1', 'name': 'senclaw', 'root': '~/Projects/SenClaw', 'description': 'Daemon Rust, client Flutter + React, runtime tách thành sen-*', 'chatCount': 12, 'isGit': true, 'hasClaudeMd': true, 'rootExists': true, 'createdAt': 1792300000000, 'updatedAt': 1792300000000},
  {'id': 'p2', 'name': 'app-reach', 'root': '~/Projects/SenClaw/app-reach', 'description': 'Space App đọc web, V2EX, Bilibili', 'chatCount': 3, 'isGit': true, 'rootExists': true},
  {'id': 'p3', 'name': 'kaen', 'root': '~/Projects/SenClaw/app-kaen', 'description': 'Đồng bộ từ vựng với Kaizen', 'chatCount': 2, 'rootExists': false},
];

FixtureApi _api() => FixtureApi({
      '/api/projects': {'projects': _projects},
      '/api/projects/p1': _projects.first,
      '/api/projects/p1/chats': {
        'chats': [
          {'jid': 'a', 'name': 'Sửa test parser fail', 'groupType': 'code', 'lastActive': '2026-10-19T08:05:00Z', 'folder': 'x'},
          {'jid': 'b', 'name': 'Thiết kế lại UI desktop', 'groupType': 'chat', 'lastActive': '2026-10-19T07:05:00Z', 'folder': 'x'},
          {'jid': 'c', 'name': 'Refactor auth', 'groupType': 'code', 'lastActive': '2026-10-17T07:05:00Z', 'folder': 'x'},
        ]
      },
    });

void main() {
  testWidgets('ProjectsList', (tester) async {
    await designShot(tester,
        name: 'ProjectsList',
        child: const ProjectsScreen(),
        overrides: [apiClientProvider.overrideWithValue(_api())]);
  });

  testWidgets('ProjectDetail', (tester) async {
    await designShot(tester,
        name: 'ProjectDetail',
        child: const ProjectsScreen(),
        overrides: [
          apiClientProvider.overrideWithValue(_api()),
          openProjectProvider.overrideWith((ref) => 'p1'),
        ]);
  });
}
