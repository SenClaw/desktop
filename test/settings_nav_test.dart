import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/app/nav.dart';
import 'package:senclaw_desktop/features/settings/settings_nav.dart';

void main() {
  group('settings sidebar', () {
    test('every section key belongs to exactly one entry', () {
      final keys = [
        for (final (_, items) in settingsGroups)
          for (final i in items)
            for (final (k, _) in i.leaves) k,
      ];
      expect(keys.toSet().length, keys.length);
      // The keys other screens jump to (openRuntimeSettings, Updates, …).
      for (final k in ['updates', 'runtime', 'decision', 'local-models']) {
        expect(keys, contains(k));
      }
    });

    test('a merged entry opens on the tab a shortcut asked for', () {
      expect(settingsItemFor('runtime').label, 'On-device');
      expect(settingsItemFor('local-models').label, 'On-device');
      expect(settingsItemFor('signin').label, 'Providers');
      expect(settingsItemFor('tts').label, 'Voice');
      expect(settingsItemFor('nope').label, 'General');
    });

    test('search matches labels, tab names, keywords and the shown text', () {
      final onDevice = settingsItemFor('runtime');
      String vi(String s) => s == 'On-device' ? 'Trên máy' : s;
      expect(settingsItemMatches(onDevice, 'gguf', vi), isTrue);
      expect(settingsItemMatches(onDevice, 'local models', vi), isTrue);
      expect(settingsItemMatches(onDevice, 'trên máy', vi), isTrue);
      expect(settingsItemMatches(onDevice, 'telegram', vi), isFalse);
      expect(settingsItemMatches(onDevice, '', vi), isTrue);
    });
  });

  group('rail', () {
    test('screens with a route of their own light their hub', () {
      final projects = navSections.firstWhere((s) => s.path == '/projects');
      final automations =
          navSections.firstWhere((s) => s.path == '/automations');
      expect(projects.isActive('/cowork'), isTrue);
      expect(automations.isActive('/workflow-runs'), isTrue);
      expect(automations.isActive('/chat'), isFalse);
    });

    test('six work destinations, Extensions at the foot', () {
      expect(navSections.map((s) => s.path), [
        '/dashboard',
        '/chat',
        '/projects',
        '/space',
        '/apps',
        '/automations',
      ]);
      expect(navFooterSections.single.path, '/extensions');
    });
  });
}
