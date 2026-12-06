@Tags(['screenshot'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/prefs.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:senclaw_desktop/features/settings/settings_screen.dart';

import '../support/design_shot.dart';

const _sections = <String, String>{
  'signin': 'SettingsProviders',
  'general': 'SettingsGeneral',
  'appearance': 'SettingsAppearance',
  'memory': 'SettingsMemory',
  'browser': 'SettingsBrowser',
  'local-models': 'SettingsLocalModels',
  'runtime': 'SettingsRuntime',
  'sen-link': 'SettingsSLink',
  'llm': 'SettingsModels',
  'updates': 'SettingsUpdates',
  'channels': 'SettingsChannels',
  'agents': 'SettingsAgents',
  'rules': 'SettingsRules',
  'embedding': 'SettingsEmbedding',
  'decision': 'SettingsDecision',
  'user-profile': 'SettingsProfile',
  'lsp': 'SettingsLsp',
};

void main() {
  final only = const String.fromEnvironment('ONLY');
  for (final e in _sections.entries) {
    if (only.isNotEmpty && !only.split(',').contains(e.key)) continue;
    testWidgets('settings ${e.key}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final api = FixtureApi({
        '/api/system/version': {'version': '0.2.16', 'commit': 'abc1234'},
        '/api/sen-link/status': {
          'settings': {'enabled': false, 'name': 'MacBook của Benji', 'description': 'Máy chính', 'boardTitle': 'SLink', 'workspaceDir': '~/Projects', 'defaultAssignee': 'main', 'listenHost': '0.0.0.0', 'listenPort': 18791},
        },
        '/api/sen-link/peers': {
          'peers': [
            {'id': 'p1', 'name': 'Mac mini', 'address': '192.168.1.20:18791', 'status': 'online', 'autoRun': true, 'assignee': 'main'},
          ]
        },
        '/api/oauth/providers': {
          'providers': [
            {'id': 'anthropic', 'displayName': 'Anthropic', 'brandColor': '#D97757', 'brandMark': 'A', 'flow': 'auth_code_pkce'},
            {'id': 'gemini', 'displayName': 'Gemini', 'brandColor': '#4285F4', 'brandMark': 'G', 'flow': 'auth_code_pkce'},
            {'id': 'openai', 'displayName': 'OpenAI', 'brandColor': '#888888', 'brandMark': 'O', 'flow': 'device_code', 'requiresFixedPort': true},
          ]
        },
        '/api/oauth/accounts': {
          'accounts': [
            {'id': 'a1', 'provider': 'anthropic', 'label': 'OAuth · gói thuê bao', 'email': 'benji@example.com', 'expiresIn': 86400 * 6, 'hasRefreshToken': true},
            {'id': 'a2', 'provider': 'gemini', 'label': 'gemini', 'expiresIn': 1800, 'hasRefreshToken': true},
          ]
        },
        '/api/provider-catalog': {
          'providers': [
            {'id': 'groq', 'displayName': 'Groq', 'note': 'Llama và Qwen, tốc độ cao', 'brandColor': '#F55036', 'brandMark': 'Gq', 'signupUrl': 'https://console.groq.com', 'auth': 'api_key'},
            {'id': 'ollama', 'displayName': 'Ollama', 'note': 'Máy LAN, không cần key', 'brandColor': '#4CAF50', 'brandMark': 'L', 'auth': 'none', 'urlPlaceholder': 'host'},
          ]
        },
      });
      await designShot(tester,
          name: e.value,
          child: const SettingsScreen(),
          overrides: [
            apiClientProvider.overrideWithValue(api),
            prefsProvider.overrideWithValue(sp),
          ],
          before: (t, c) async {
            c.read(settingsSectionProvider.notifier).state = e.key;
            for (var i = 0; i < 8; i++) {
              await t.pump(const Duration(milliseconds: 150));
            }
          });
    });
  }

  testWidgets('apps manage', (tester) async {
    if (only.isNotEmpty && !only.split(',').contains('apps')) return;
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final api = FixtureApi({
      '/api/space/apps/updates': [
        {'id': 'email', 'installed': '1.2.0', 'latest': '1.3.0', 'hasUpdate': true},
      ],
      '/api/space/apps': [
        {'id': 'email', 'enabled': true, 'manifest': {'name': 'Email', 'description': 'Hộp thư, tự đồng bộ và gắn nhãn thư mới'}},
        {'id': 'ssh', 'enabled': true, 'manifest': {'name': 'SSH', 'description': 'Quản lý máy chủ, guard lệnh thông minh'}},
        {'id': 'oasis', 'enabled': true, 'manifest': {'name': 'Oasis', 'description': 'Engine local', 'integration': {'settings': true}}},
      ],
    });
    await designShot(tester,
        name: 'AppsManage',
        child: const SpaceAppsSection(),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          prefsProvider.overrideWithValue(sp),
        ],
        before: (t, c) async {
          for (var i = 0; i < 8; i++) {
            await t.pump(const Duration(milliseconds: 150));
          }
        });
  });
}
