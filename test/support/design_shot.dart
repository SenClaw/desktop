// Renders a screen to PNG so it can be compared with its design artboard.
// Used only by tests tagged `screenshot` (skipped in the normal suite); run one
// with:
//   flutter test --tags screenshot --run-skipped test/design_shots/<file>.dart
// Images land in $DESIGN_SHOTS_DIR (or build/design_shots) as
// `<name>-dark.png` and `<name>-light.png`.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:senclaw_desktop/core/config/app_config.dart';
import 'package:senclaw_desktop/core/i18n/l10n.dart';
import 'package:senclaw_desktop/core/transport/api_client.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';

/// An [ApiClient] that answers from a route table. A key matches when the
/// request path (without query) equals it or starts with it; the longest key
/// wins. Keys may be prefixed with a method (`'POST /api/x'`). Unknown GETs get
/// an empty list, other unknown calls an empty map.
class FixtureApi implements ApiClient {
  FixtureApi(this.routes);
  final Map<String, Object?> routes;
  final calls = <String>[];

  Object? _answer(String method, String path) {
    final p = path.split('?').first;
    calls.add('$method $p');
    String? best;
    for (final k in routes.keys) {
      final parts = k.split(' ');
      final m = parts.length == 2 ? parts[0] : null;
      final kp = parts.last;
      if (m != null && m != method) continue;
      if (p == kp || p.startsWith(kp)) {
        if (best == null || kp.length > best.split(' ').last.length) best = k;
      }
    }
    if (best != null) {
      final v = routes[best];
      return v is Object? Function(String) ? v(p) : v;
    }
    return method == 'GET' ? <dynamic>[] : <String, dynamic>{};
  }

  @override
  void updateConfig(AppConfig config) {}

  @override
  Future<dynamic> get(String path,
          {Map<String, dynamic>? query, Duration? timeout}) async =>
      _answer('GET', path);
  @override
  Future<dynamic> post(String path, {Object? body, Duration? timeout}) async =>
      _answer('POST', path);
  @override
  Future<dynamic> put(String path, {Object? body}) async => _answer('PUT', path);
  @override
  Future<dynamic> patch(String path, {Object? body}) async =>
      _answer('PATCH', path);
  @override
  Future<dynamic> delete(String path, {Object? body}) async =>
      _answer('DELETE', path);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

bool _fontsLoaded = false;

/// Roboto (ships with the Flutter SDK, covers Vietnamese) instead of the
/// test font, whose boxes make a screenshot unreadable.
Future<void> loadShotFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  final root = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  // The app's font stack starts with system families the test engine lacks;
  // Roboto stands in under each name so no text falls back to glyph boxes.
  for (final family in ['Roboto', 'FlutterTest', 'Ahem', '-apple-system', 'BlinkMacSystemFont',
      'SF Pro Text', '.SF NS', 'Segoe UI', 'SFMono-Regular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Bold']) {
      final f = File('${dir.path}/Roboto-$w.ttf');
      if (f.existsSync()) {
        loader.addFont(Future.value(f.readAsBytesSync().buffer.asByteData()));
      }
    }
    await loader.load();
  }
  final icons = File('${dir.path}/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')
          ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData())))
        .load();
  }
  final mono = FontLoader('RobotoMono');
  final m = File('${dir.path}/RobotoMono-Regular.ttf');
  if (m.existsSync()) {
    mono.addFont(Future.value(m.readAsBytesSync().buffer.asByteData()));
    await mono.load();
  }
}

/// Answers the fixed-name plugin channels the chat composer and audio code
/// touch on mount (record, audioplayers), so a screen that owns an
/// AudioRecorder renders without MissingPluginException.
void mockPluginChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in [
    'com.llfbandit.record/messages',
    'xyz.luan/audioplayers',
    'xyz.luan/audioplayers.global',
    'xyz.luan/audioplayers.global/events',
  ]) {
    m.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }
}

ThemeData _shotTheme(ThemeData t) => t.copyWith(
    textTheme: t.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: t.primaryTextTheme.apply(fontFamily: 'Roboto'));

String get shotsDir =>
    Platform.environment['DESIGN_SHOTS_DIR'] ?? 'build/design_shots';

/// Pumps [child] (one screen, without the rail) at [size] in the dark and the
/// light theme and writes `<name>-dark.png` / `<name>-light.png`.
/// [overrides] usually include `apiClientProvider.overrideWithValue(FixtureApi(..))`.
/// [routes] are extra go_router pages for screens that navigate.
Future<void> designShot(
  WidgetTester tester, {
  required String name,
  required Widget child,
  List<Override> overrides = const [],
  Size size = const Size(1364, 900),
  String lang = 'vi',
  Future<void> Function(WidgetTester, ProviderContainer)? before,
  bool darkOnly = false,
}) async {
  await loadShotFonts();
  await initializeDateFormatting();
  mockPluginChannels();
  AppTheme.debugFontFamily = 'Roboto';
  addTearDown(() => AppTheme.debugFontFamily = null);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  L10n.global = L10n(lang);
  addTearDown(() => L10n.global = const L10n('en'));

  for (final dark in darkOnly ? [true] : [true, false]) {
    // Port 9 (discard) on loopback: a widget that opens its own socket (the
    // dock Terminal) must never reach a real daemon on the default ports.
    final container = ProviderContainer(overrides: [
      appConfigProvider.overrideWith((ref) =>
          const AppConfig(host: '127.0.0.1', uiPort: 9, wsPort: 9)),
      ...overrides,
    ]);
    addTearDown(container.dispose);
    final key = GlobalKey();
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, _) => RepaintBoundary(
              key: key, child: Scaffold(body: child))),
      GoRoute(path: '/:rest(.*)', builder: (_, _) => const SizedBox()),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('vi')],
        localizationsDelegates: const [
          L10nDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: _shotTheme(dark ? AppTheme.dark() : AppTheme.light()),
        routerConfig: router,
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (before != null) await before(tester, container);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final out = File('$shotsDir/$name-${dark ? 'dark' : 'light'}.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
    // A closed WebSocket keeps a 5 s close timeout; let it run out.
    await tester.pump(const Duration(seconds: 6));
  }
}

/// The provider the shots replace most often, re-exported for convenience.
final shotApiProvider = apiClientProvider;
