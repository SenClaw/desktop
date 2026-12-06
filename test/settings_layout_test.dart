import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/features/settings/settings_layout.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';

void main() {
  testWidgets('group card shows an uppercase heading, rows and a danger zone',
      (tester) async {
    var on = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => Column(children: [
            SettingsGroupCard(title: 'Startup', children: [
              SettingsSwitchRow(
                  label: 'Launch at login',
                  description: 'Runs hidden in the tray',
                  value: on,
                  onChanged: (v) => setState(() => on = v)),
              const SettingsRow(
                  label: 'Address', control: SizedBox(width: 80, height: 20)),
            ]),
            const SettingsGroupCard(
                title: 'Danger zone', danger: true, children: [
              SettingsRow(label: 'Reset'),
            ]),
          ]),
        ),
      ),
    ));
    expect(find.text('STARTUP'), findsOneWidget);
    expect(find.text('DANGER ZONE'), findsOneWidget);
    expect(find.text('Runs hidden in the tray'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(on, isTrue);
    expect(tester.takeException(), isNull);
  });
}
