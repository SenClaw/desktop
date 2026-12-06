@Tags(['screenshot'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/background/background_screen.dart';
import 'package:senclaw_desktop/features/background/background_providers.dart';
import 'package:senclaw_desktop/features/background/bg_processes.dart';
import 'package:senclaw_desktop/features/datagen/datagen_screen.dart';
import 'package:senclaw_desktop/features/plugins/widgets_panel.dart';
import 'package:senclaw_desktop/features/workflow/workflow_panel.dart';
import 'package:senclaw_desktop/widgets/section_scaffold.dart';

import '../support/design_shot.dart';
import '../support/fake_ws.dart';

Map<String, dynamic> _proc(String id, String desc, String cmd, String cwd, String status,
        {int? pid, List<int> ports = const [], int up = 0, String origin = 'spawned', String iso = '', int? exit, String chat = ''}) =>
    {
      'id': id, 'description': desc, 'command': cmd, 'cwd': cwd, 'status': status, 'origin': origin,
      'isolation': iso, 'pid': pid, 'pids': [?pid], 'ports': ports, 'uptimeSecs': up, 'exitCode': exit,
      'chatJid': chat,
    };

final _procs = {
  'tasks': [
    _proc('b1', 'Dev server web-app', 'npm run dev', '~/Projects/SenClaw/web-app', 'running',
        pid: 48211, ports: [5173], up: 4320, iso: 'seatbelt', chat: 'Sửa test parser fail'),
    _proc('b2', 'cargo watch -x test', 'cargo watch -x test', '~/Projects/SenClaw/senclaw', 'running',
        pid: 48102, up: 1440, origin: 'adopted', chat: 'Code v3 review'),
    _proc('b3', 'python -m http.server 8000', 'python -m http.server 8000', '~/Downloads/site', 'failed',
        origin: 'restored', iso: 'seatbelt', exit: 1, chat: 'Trang tĩnh'),
  ],
  'task': {'output': r'''$ npm run dev
  VITE v6.2.0  ready in 412 ms
  ➜  Local:   http://localhost:5173/
  ➜  press h + enter to show help
12:04:18 [vite] hmr update /src/chat/Composer.tsx'''},
};

void main() {
  testWidgets('AutoProcesses', (tester) async {
    final api = FixtureApi({'/api/bg-tasks': _procs});
    await designShot(tester,
        name: 'AutoProcesses',
        child: const Padding(padding: EdgeInsets.all(24), child: BgProcessesPanel()),
        overrides: [apiClientProvider.overrideWithValue(api)]);
  });

  testWidgets('AutoProcessesOpenLog', (tester) async {
    final api = FixtureApi({'/api/bg-tasks': _procs});
    await designShot(tester,
        name: 'AutoProcessesLog',
        darkOnly: true,
        child: const Padding(padding: EdgeInsets.all(24), child: BgProcessesPanel()),
        overrides: [apiClientProvider.overrideWithValue(api)],
        before: (t, _) async {
          await t.tap(find.text('Nhật ký').first);
          await t.pump(const Duration(milliseconds: 300));
        });
  });

  testWidgets('Automations', (tester) async {
    final ws = FakeWs();
    final api = FixtureApi({
      '/api/bg-tasks': {'tasks': <dynamic>[]},
      '/api/background/tasks': {
        'total': 4,
        'tasks': [
          {
            'id': 't1', 'owner_kind': 'user', 'owner_id': '', 'title': 'Nghiên cứu giá vàng tuần', 'job_kind': 'prompt',
            'prompt_kind': 'static', 'trigger_type': 'cron', 'trigger_value': '0 8 * * 1',
            'next_run': DateTime.now().add(const Duration(hours: 5)).toIso8601String(), 'status': 'active', 'prompt': 'Tổng hợp giá vàng SJC tuần qua.',
          },
          {
            'id': 't2', 'owner_kind': 'user', 'owner_id': '', 'title': 'Tóm tắt email sáng', 'job_kind': 'prompt',
            'trigger_type': 'cron', 'trigger_value': '0 7 * * *', 'consecutive_failures': 2, 'status': 'failed',
          },
          {
            'id': 't3', 'owner_kind': 'app', 'owner_id': 'email', 'title': 'Đồng bộ hộp thư', 'job_kind': 'prompt',
            'trigger_type': 'interval', 'trigger_value': '900', 'status': 'active',
            'next_run': DateTime.now().add(const Duration(minutes: 7)).toIso8601String(),
          },
          {
            'id': 't4', 'owner_kind': 'system', 'owner_id': '', 'title': 'Dọn bộ nhớ, gộp facts trùng', 'job_kind': 'native',
            'native_job': 'memory_decay', 'trigger_type': 'cron', 'trigger_value': '0 18 * * *', 'status': 'paused',
          },
        ],
      },
      '/api/background/stats': {
        'window': '7d',
        'totals': {'runs': 142, 'success': 130, 'error': 6, 'skipped': 6, 'running': 3, 'success_rate': 0.96,
          'avg_duration_ms': 41000, 'tokens_in': 900000, 'tokens_out': 300000},
        'attention': [
          {'task_id': 't2', 'title': 'Tóm tắt email sáng', 'status': 'failed', 'consecutive_failures': 2},
        ],
      },
      '/api/background/tasks/t1/runs': {
        'runs': [
          {'id': 'r1', 'task_id': 't1', 'status': 'success', 'started_at': '2026-12-01T08:00:00Z', 'duration_ms': 52000, 'result': 'Đã ghi báo cáo'},
          {'id': 'r2', 'task_id': 't1', 'status': 'error', 'started_at': '2026-11-24T08:00:00Z', 'duration_ms': 9000, 'error': 'provider trả 429'},
        ]
      },
    });
    await designShot(tester,
        name: 'Automations',
        child: const HubEmbed(child: BackgroundScreen()),
        overrides: [apiClientProvider.overrideWithValue(api), wsClientProvider.overrideWithValue(ws)],
        before: (t, c) async {
          c.read(bgSelectedTaskProvider.notifier).state = 't1';
          await t.pump(const Duration(milliseconds: 300));
        });
  });

  testWidgets('AutomationsWithProcesses', (tester) async {
    final ws = FakeWs();
    final api = FixtureApi({
      '/api/bg-tasks': _procs,
      '/api/background/tasks': {'total': 0, 'tasks': <dynamic>[]},
      '/api/background/stats': {'window': '7d', 'totals': {}, 'attention': <dynamic>[]},
    });
    await designShot(tester,
        name: 'AutomationsProcs',
        darkOnly: true,
        child: const HubEmbed(child: BackgroundScreen()),
        overrides: [apiClientProvider.overrideWithValue(api), wsClientProvider.overrideWithValue(ws)]);
  });

  testWidgets('Workflows', (tester) async {
    final api = FixtureApi({
      '/api/workflows/runs': {
        'runs': [
          for (final (i, st) in ['partial-failed', 'partial-failed', 'partial-failed', 'done', 'done'].indexed)
            {
              'id': 'r$i', 'workflowName': 'Đăng bài Facebook tuần', 'status': st, 'runDir': '/x',
              'createdAt': DateTime(2026, 12 - (i < 1 ? 0 : 1), [1, 24, 17, 10, 3][i], 9).toIso8601String(),
              'steps': [
                {'id': 'publish', 'kind': 'script', 'status': st == 'done' ? 'done' : 'failed'}
              ],
            }
        ]
      },
      '/api/workflows': {
        'workflows': [
          {
            'name': 'Đăng bài Facebook tuần', 'description': 'Nghiên cứu chủ đề → viết bài → duyệt → đăng', 'stepCount': 4,
            'inputs': [{'name': 'chủ đề', 'required': true}], 'workspace': '~/.senclaw/workflows/facebook-weekly.md',
            'steps': [
              {'id': 'Nghiên cứu chủ đề', 'kind': 'agent', 'persona': 'research', 'dependsOn': <String>[]},
              {'id': 'Viết bài', 'kind': 'agent', 'persona': 'writer', 'dependsOn': ['Nghiên cứu chủ đề']},
              {'id': 'Chờ bạn duyệt', 'kind': 'approval', 'dependsOn': ['Viết bài'], 'timeout': 86400},
              {'id': 'publish', 'kind': 'script', 'dependsOn': ['Chờ bạn duyệt']},
            ],
          },
          {'name': 'Báo cáo tuần senclaw', 'description': 'Gom commit → tóm tắt → gửi Telegram', 'stepCount': 3, 'inputs': <dynamic>[], 'steps': <dynamic>[]},
          {'name': 'Dọn inbox', 'description': 'Gắn nhãn thư → trả lời mẫu → báo cáo', 'stepCount': 3, 'inputs': <dynamic>[], 'steps': <dynamic>[]},
        ]
      },
    });
    await designShot(tester,
        name: 'Workflows',
        child: const WorkflowPanel(),
        overrides: [apiClientProvider.overrideWithValue(api)]);
  });

  testWidgets('AutoDatasets', (tester) async {
    Map<String, dynamic> job(String id, String name, String pipe, String state, int target, int acc,
            {int calls = 0, int max = 0, String? model, String? error, Map<String, dynamic>? prov}) =>
        {
          'jobId': id, 'name': name, 'pipeline': pipe, 'state': state, 'target': target, 'accepted': acc,
          'llmCalls': calls, 'maxLlmCalls': max, 'rejected': <String, int>{}, 'model': model, 'error': error,
          'startedAt': 1, 'provenance': prov,
        };
    final jobs = [
      job('j1', 'Toán lớp 5 tiếng Việt', 'math-word', 'running', 1000, 620, calls: 412, max: 2000, model: 'gemma-4-e4b'),
      job('j2', 'Hỏi đáp pháp luật', 'qa-rag', 'done', 500, 500, calls: 733, max: 1000, model: 'Claude Sonnet'),
      job('j3', 'Dịch EN→VI ngắn', 'translate', 'failed', 300, 40, calls: 88, max: 600, model: 'Gemini Flash', error: 'LLM_TIMEOUT sau 3 lần thử'),
    ];
    Map<String, dynamic> cat(String id, String title, String kind, String lang, int rows, String lic, bool installed, {String desc = ''}) => {
          'id': id, 'title': title, 'description': desc, 'kind': kind, 'lang': lang, 'rows': rows, 'license': lic,
          'attribution': 'Nguồn công khai', 'flags': <String, bool>{}, 'needsConsent': false, 'bundled': installed,
          'installed': installed, if (installed) 'dataset': id,
        };
    final api = FixtureApi({
      '/api/datagen/jobs': {'jobs': jobs},
      '/api/datagen/datasets': {'root': '/Users/benji/.senclaw/datasets', 'datasets': <dynamic>[]},
      '/api/datagen/catalog': {
        'entries': [
          cat('vimath', 'ViMath', 'problem_answer', 'vi', 12000, 'CC BY 4.0', true),
          cat('uit-viquad', 'UIT-ViQuAD', 'qa_context', 'vi', 23000, 'Nghiên cứu · cần đồng ý', false),
          cat('opus-en-vi', 'OPUS EN-VI', 'translation', 'en/vi', 1200000, 'CC BY', false),
          cat('gsm8k', 'GSM8K', 'problem_answer', 'en', 8800, 'MIT', true),
        ]
      },
    });
    await designShot(tester,
        name: 'AutoDatasets',
        child: const HubEmbed(child: DatagenScreen()),
        overrides: [apiClientProvider.overrideWithValue(api)]);
  });

  testWidgets('AppsWidgets', (tester) async {
    final api = FixtureApi({
      '/api/widgets': {
        'widgets': [
          {'id': 'weather.today', 'source': 'app:weather', 'kind': 'template', 'name': 'Thời tiết hôm nay',
            'description': 'Nhiệt độ, mưa, gió theo giờ', 'surfaces': ['dashboard', 'chat'], 'enabled': true},
          {'id': 'weather.week', 'source': 'app:weather', 'kind': 'template', 'name': 'Dự báo 7 ngày',
            'description': 'Biểu đồ nhiệt độ cả tuần', 'surfaces': ['dashboard'], 'enabled': false},
          {'id': 'email.unread', 'source': 'app:email', 'kind': 'template', 'name': 'Thư chưa đọc',
            'description': 'Đếm thư theo nhãn', 'surfaces': ['dashboard'], 'enabled': true},
          {'id': 'mindmap.recent', 'source': 'app:mindmap', 'kind': 'url', 'name': 'Sơ đồ gần nhất',
            'description': '', 'surfaces': <String>[], 'enabled': false},
        ]
      },
      '/api/defaults': {'openLink': 'system-browser', 'media': 'inline-widget', 'search': 'browser', 'searchEngine': 'google', 'note': 'space-notes'},
      '/api/space/apps': [
        {'id': 'weather', 'name': 'Weather', 'enabled': true, 'manifest': {'name': 'Weather', 'icon': 'W'}},
        {'id': 'email', 'name': 'Email', 'enabled': true, 'manifest': {'name': 'Email', 'icon': 'E'}},
      ],
    });
    await designShot(tester,
        name: 'AppsWidgets',
        child: const WidgetsManagePanel(),
        overrides: [apiClientProvider.overrideWithValue(api)]);
  });
}
