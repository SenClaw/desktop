@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/cognitive/cognitive_screen.dart';
import 'package:senclaw_desktop/features/cognitive/facts_panel.dart';

import '../support/design_shot.dart';

int _ago(Duration d) =>
    DateTime.now().subtract(d).millisecondsSinceEpoch ~/ 1000;

Map<String, dynamic> _fact(String id, String kind, String text,
        {String origin = '', Duration ago = const Duration(hours: 2), int proof = 1}) =>
    {
      'id': id,
      'kind': kind,
      'text': text,
      'occurredStart': null,
      'occurredEnd': null,
      'mentionedAt': _ago(ago),
      'entities': <String>[],
      'proofCount': proof,
      'supersededBy': null,
      'origin': origin,
      'source': 'reflection',
    };

void main() {
  testWidgets('KnowledgeFacts', (tester) async {
    final api = FixtureApi({
      '/api/memory/facts/banks': {
        'banks': [
          {'bank': 'main', 'current': 1204, 'replaced': 0, 'lastMentionedAt': 1790000000},
          {'bank': 'project:senclaw', 'current': 40, 'replaced': 2, 'lastMentionedAt': 1790000000},
        ]
      },
      '/api/memory/facts': {
        'facts': [
          _fact('1', 'world', 'Thích báo cáo ngắn, bỏ ngữ pháp thừa, câu hỏi mở để cuối',
              origin: 'web:ui', proof: 7),
          _fact('2', 'world', 'Mac 460 GB, ổ đầy lại sau vài ngày',
              origin: 'web:disk', ago: const Duration(days: 3)),
          _fact('3', 'experience', 'senclaw: daemon Rust, client Flutter + React, runtime tách thành sen-*',
              origin: 'schedule:abc-123', ago: const Duration(days: 5)),
          _fact('4', 'world', 'Daemon thật chạy cổng 18788/18789, test dùng cổng khác',
              origin: 'web:watch', ago: const Duration(days: 7)),
          _fact('5', 'world', 'Viết giao diện cả tiếng Anh và tiếng Việt',
              origin: 'web:i18n', ago: const Duration(days: 14)),
        ]
      },
      '/api/cognitive/stats': {'nodes_total': 171, 'edges': 388},
      '/api/cognitive/spaces': {'spaces': []},
    });
    await designShot(tester,
        name: 'KnowledgeFacts',
        child: const CognitiveScreen(),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          factChatTitlesProvider.overrideWithValue({
            'web:ui': 'Thiết kế lại UI',
            'web:disk': 'Dọn ổ đĩa',
            'web:watch': 'Fix watch storm',
            'web:i18n': 'i18n',
          }),
        ]);
  });

  Future<void> shot(WidgetTester tester, String name, String tab, Map<String, Object?> extra) async {
    final api = FixtureApi({
      '/api/memory/facts/banks': {'banks': []},
      '/api/cognitive/stats': {'nodes_total': 171, 'edges': 388},
      '/api/cognitive/spaces': {'spaces': []},
      '/api/cognitive/full-graph': {
        'nodes': [
          for (final (i, k) in ['person', 'project', 'tech', 'model', 'place', 'feature'].indexed)
            {'id': 'n$i', 'kind': k, 'name': 'Nút $k', 'summary': 'Mô tả $k'},
        ],
        'edges': [
          {'src': 'n0', 'dst': 'n1', 'predicate': 'làm', 'strength': 0.9},
          {'src': 'n1', 'dst': 'n2', 'predicate': 'dùng', 'strength': 0.5},
        ],
      },
      '/api/cognitive/top-nodes': {
        'nodes': [
          {'id': 'a', 'kind': 'entity', 'name': 'SenClaw', 'summary': 'Daemon Rust'},
          {'id': 'b', 'kind': 'summary', 'name': '', 'summary': 'Người dùng thích báo cáo ngắn'},
        ]
      },
      ...extra,
    });
    await designShot(tester,
        name: name,
        child: const CognitiveScreen(),
        overrides: [apiClientProvider.overrideWithValue(api)],
        before: (t, _) async {
          await t.tap(find.text(tab));
          for (var i = 0; i < 5; i++) {
            await t.pump(const Duration(milliseconds: 200));
          }
        });
  }

  testWidgets('KnowledgeGraph', (tester) => shot(tester, 'KnowledgeGraph', 'Đồ thị', {}));
  testWidgets('KnowledgeData', (tester) => shot(tester, 'KnowledgeData', 'Dữ liệu', {}));
}
