import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/features/diagnostics/diagnostics_screen.dart';

void main() {
  test('log lines are classified by their level token', () {
    expect(logLevelOf('18:04:40 WARN  llm: retry 1/3'), LogLevel.warn);
    expect(logLevelOf('18:05:02 ERROR mcp: refused'), LogLevel.error);
    expect(logLevelOf('18:02:11 INFO  gateway listening'), LogLevel.all);
    expect(logLevelOf('warning-free build'), LogLevel.all);
  });
}
