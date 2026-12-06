// Plugins → Widget (desktop) — quản lý widget chat/dashboard + luồng mặc định.
// Parity với web `WidgetsPanel.tsx`: danh mục từ GET /api/widgets (bật/tắt
// từng widget qua PUT /api/widgets/:id) + luồng mặc định GET/PUT /api/defaults
// (mở link / media / search / note). Lưu default xong thì làm mới luôn cache
// ChatLinkFlow để hành vi click link trong chat đổi ngay, không chờ restart.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';
import '../chat/flow_defaults.dart';
import '../space/space_providers.dart' show SpaceApp, spaceAppsProvider;

// ── Models ──────────────────────────────────────────────────────────────────

class WidgetInfo {
  final String id;
  final String source; // builtin | app:<id> | plugin:<name>
  final String kind; // template | url
  final String name;
  final String description;
  final List<String> surfaces;
  final bool enabled;

  const WidgetInfo(this.id, this.source, this.kind, this.name,
      this.description, this.surfaces, this.enabled);

  factory WidgetInfo.fromJson(Map<String, dynamic> j) => WidgetInfo(
        '${j['id'] ?? ''}',
        '${j['source'] ?? ''}',
        '${j['kind'] ?? ''}',
        '${j['name'] ?? ''}',
        '${j['description'] ?? ''}',
        [
          for (final s in (j['surfaces'] as List? ?? const [])) '$s',
        ],
        j['enabled'] != false,
      );
}

/// Providers carry no BuildContext — translate through the global L10n.
String get _oldDaemonMsg => L10n.global.t(
    'This daemon does not serve /api/widgets yet — rebuild and restart the daemon.');

// ── Providers ───────────────────────────────────────────────────────────────

final widgetCatalogProvider = FutureProvider<List<WidgetInfo>>((ref) async {
  final r = await ref.read(apiClientProvider).get('/api/widgets');
  // Daemon cũ trả trang SPA cho /api lạ → ApiClient trả String, không phải Map.
  if (r is! Map || r['widgets'] is! List) {
    throw Exception(_oldDaemonMsg);
  }
  return (r['widgets'] as List)
      .whereType<Map>()
      .map((e) => WidgetInfo.fromJson(e.cast<String, dynamic>()))
      .toList();
});

final flowDefaultsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final r = await ref.read(apiClientProvider).get('/api/defaults');
  if (r is! Map || r['openLink'] is! String) {
    throw Exception(_oldDaemonMsg);
  }
  return r.cast<String, dynamic>();
});

/// Id các Space App đang cài & bật — quyết định option mini-browser/search-app
/// có chọn được không (app cài rồi mới có nghĩa).
final installedAppIdsProvider = FutureProvider<Set<String>>((ref) async {
  final r = await ref.read(apiClientProvider).get('/api/space/apps');
  if (r is! List) return const {};
  return {
    for (final a in r.whereType<Map>())
      if (a['enabled'] != false) '${a['id'] ?? ''}',
  };
});

// ── Panel ───────────────────────────────────────────────────────────────────

class WidgetsManagePanel extends ConsumerWidget {
  const WidgetsManagePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final catalog = ref.watch(widgetCatalogProvider);
    return ListView(
      padding: const EdgeInsets.all(AppTokens.s24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('Widgets from your apps that you can place on Home.'),
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
            ),
            ScButton.icon(
              tooltip: context.tr('Reload'),
              icon: Icons.refresh,
              onPressed: () {
                ref.invalidate(widgetCatalogProvider);
                ref.invalidate(flowDefaultsProvider);
                ref.invalidate(installedAppIdsProvider);
                ref.invalidate(spaceAppsProvider);
              },
            ),
          ],
        ),
        const SizedBox(height: AppTokens.s16),
        catalog.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppTokens.s24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => ScCard(
            borderColor: c.warning.withValues(alpha: 0.4),
            padding: const EdgeInsets.all(AppTokens.s12),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: c.warning),
                const SizedBox(width: AppTokens.s8),
                Expanded(
                  child: Text('$e'.replaceFirst('Exception: ', ''),
                      style: TextStyle(color: c.textSecondary, fontSize: 12)),
                ),
              ],
            ),
          ),
          data: (list) => list.isEmpty
              ? ScEmpty(message: context.tr('No widgets yet.'))
              : _Sections(list: list),
        ),
        const SizedBox(height: AppTokens.s16),
        const _DefaultsCard(),
      ],
    );
  }
}

// ── Sections (one per source) ───────────────────────────────────────────────

class _Sections extends ConsumerWidget {
  const _Sections({required this.list});
  final List<WidgetInfo> list;

  /// Apps first (catalog order), then built-in, then plugins and the rest.
  static int _rank(String source) => source.startsWith('app:')
      ? 0
      : source == 'builtin'
          ? 1
          : 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bySource = <String, List<WidgetInfo>>{};
    for (final w in list) {
      bySource.putIfAbsent(w.source, () => []).add(w);
    }
    final sources = bySource.keys.toList()
      ..sort((a, b) => _rank(a).compareTo(_rank(b)));
    final installed = ref.watch(installedAppIdsProvider).valueOrNull;
    final apps = ref.watch(spaceAppsProvider).valueOrNull ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in sources)
          _SourceSection(
            source: s,
            widgets: bySource[s]!,
            app: s.startsWith('app:')
                ? apps.where((a) => a.id == s.substring(4)).firstOrNull
                : null,
            // Unknown while the app list is loading/failed: no false warning.
            notInstalled: s.startsWith('app:') &&
                installed != null &&
                !installed.contains(s.substring(4)),
          ),
      ],
    );
  }
}

class _SourceSection extends StatelessWidget {
  const _SourceSection({
    required this.source,
    required this.widgets,
    required this.app,
    required this.notInstalled,
  });
  final String source;
  final List<WidgetInfo> widgets;
  final SpaceApp? app;
  final bool notInstalled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isApp = source.startsWith('app:');
    final title = isApp
        ? (app?.name ?? source.substring(4))
        : source == 'builtin'
            ? context.tr('Built-in')
            : source.startsWith('plugin:')
                ? context.trArgs('Plugin {name}', {'name': source.substring(7)})
                : source;
    final icon = (app?.icon ?? '').trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ScLetterIcon(source,
                  letter: icon.isNotEmpty
                      ? icon
                      : (title.isEmpty ? '?' : title.substring(0, 1))),
              const SizedBox(width: 10),
              Flexible(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
              if (notInstalled) ...[
                const SizedBox(width: AppTokens.s8),
                ScPill(context.tr('App not installed'), tone: ScTone.warning),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: AppTokens.s12,
            runSpacing: AppTokens.s12,
            children: [
              for (final w in widgets) _WidgetCard(info: w, dimmed: notInstalled)
            ],
          ),
        ],
      ),
    );
  }
}

// ── Widget card ─────────────────────────────────────────────────────────────

class _WidgetCard extends ConsumerStatefulWidget {
  const _WidgetCard({required this.info, this.dimmed = false});
  final WidgetInfo info;
  final bool dimmed;
  @override
  ConsumerState<_WidgetCard> createState() => _WidgetCardState();
}

class _WidgetCardState extends ConsumerState<_WidgetCard> {
  bool _busy = false;

  Future<void> _toggle(bool enabled) async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).put(
            '/api/widgets/${Uri.encodeComponent(widget.info.id)}',
            body: {'enabled': enabled},
          );
      ref.invalidate(widgetCatalogProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.trArgs('Save failed: {e}', {'e': e}))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = widget.info;
    return SizedBox(
      width: 320,
      child: Opacity(
        opacity: widget.dimmed && !w.enabled ? 0.7 : 1,
        child: ScCard(
          selected: w.enabled,
          padding: const EdgeInsets.all(AppTokens.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(w.name.isNotEmpty ? w.name : w.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: w.enabled ? c.textPrimary : c.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (w.enabled) ...[
                    ScPill(context.tr('Enabled'), tone: ScTone.accent),
                    const SizedBox(width: AppTokens.s8),
                  ],
                  _busy
                      ? const SizedBox(
                          width: 42,
                          height: 26,
                          child: Center(
                              child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))))
                      : SizedBox(
                          width: 42,
                          height: 26,
                          child: Transform.scale(
                            scale: 0.8,
                            alignment: Alignment.centerRight,
                            child: Switch(
                                value: w.enabled, onChanged: (v) => _toggle(v)),
                          ),
                        ),
                ],
              ),
              const SizedBox(height: AppTokens.s8),
              // The catalog carries no rendered preview, so the box shows what
              // the widget is (its kind) at a fixed height.
              SizedBox(
                height: 84,
                width: double.infinity,
                child: ScDashedBorder(
                  radius: AppTokens.rLg,
                  child: Center(
                    child: Text(w.kind,
                        style: TextStyle(color: c.textMuted, fontSize: 13)),
                  ),
                ),
              ),
              if (w.description.isNotEmpty) ...[
                const SizedBox(height: AppTokens.s8),
                Text(w.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textSecondary, fontSize: 12.5)),
              ],
              if (w.surfaces.isNotEmpty) ...[
                const SizedBox(height: AppTokens.s8),
                Wrap(
                  spacing: AppTokens.s6,
                  runSpacing: AppTokens.s4,
                  children: [
                    for (final s in w.surfaces)
                      ScPill(s, tone: s == 'chat' ? ScTone.cyan : ScTone.neutral),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Defaults card ───────────────────────────────────────────────────────────

class _DefaultsCard extends ConsumerWidget {
  const _DefaultsCard();

  Future<void> _save(
      BuildContext context, WidgetRef ref, String key, String value) async {
    try {
      await ref
          .read(apiClientProvider)
          .put('/api/defaults', body: {key: value});
      ref.invalidate(flowDefaultsProvider);
      // Chat link taps read the ChatLinkFlow static cache — refresh it now so
      // the new "Open link" default applies without restarting the app.
      await ChatLinkFlow.prefetch(ref.read(appConfigProvider).httpBase,
          force: true,
          authHeaders: ref.read(appConfigProvider).authHeaders);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.trArgs('Save failed: {e}', {'e': e}))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final defaults = ref.watch(flowDefaultsProvider);
    final apps = ref.watch(installedAppIdsProvider).valueOrNull ?? const {};
    final hasMiniBrowser = apps.contains('mini-browser');
    final hasSearchApp = apps.contains('search');

    return defaults.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(AppTokens.s16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        '$e'.replaceFirst('Exception: ', ''),
        style: TextStyle(color: c.textMuted, fontSize: 12),
      ),
      data: (d) => ScGroupCard(
        title: context.tr('Default flows'),
        icon: Icons.tune,
        children: [
          ScRow(
            label: context.tr('Open link'),
            description: hasMiniBrowser
                ? null
                : context.tr('install the mini-browser app to open '
                    'inside SenClaw'),
            control: _dropdown(context, '${d['openLink']}', [
              ('system-browser', context.tr('System browser'), true),
              ('new-tab', context.tr('New tab (web UI)'), true),
              ('mini-browser', context.tr('Mini Browser (inside SenClaw)'),
                  hasMiniBrowser),
            ], (v) => _save(context, ref, 'openLink', v)),
          ),
          ScRow(
            label: context.tr('Media'),
            control: _dropdown(context, '${d['media']}', [
              ('inline-widget', context.tr('Play inline in chat (widget)'), true),
              ('mini-browser', 'Mini Browser', hasMiniBrowser),
              ('system-browser', context.tr('System browser'), true),
            ], (v) => _save(context, ref, 'media', v)),
          ),
          ScRow(
            label: context.tr('Search'),
            description: hasSearchApp
                ? null
                : context.tr('install the search app for federated search'),
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dropdown(context, '${d['search']}', [
                  ('browser', 'browser_search (SERP)', true),
                  ('search-app', context.tr('App Search (federated)'),
                      hasSearchApp),
                ], (v) => _save(context, ref, 'search', v)),
                const SizedBox(width: AppTokens.s8),
                _dropdown(context, '${d['searchEngine']}', [
                  ('google', 'Google', true),
                  ('bing', 'Bing', true),
                ], (v) => _save(context, ref, 'searchEngine', v)),
              ],
            ),
          ),
          ScRow(
            label: context.tr('Note'),
            description: context.tr(
                'These defaults go into the agent system prompt ("User '
                'defaults") and drive what a link tap does. Messaging '
                'channels always get a text summary instead of the widget.'),
            control: _dropdown(context, '${d['note']}', [
              ('space-notes', 'Space Notes', true),
              ('wiki', 'Wiki (wiki_write)', true),
              ('memory', 'Memory (memory_save)', true),
            ], (v) => _save(context, ref, 'note', v)),
          ),
        ],
      ),
    );
  }

  Widget _dropdown(
    BuildContext context,
    String value,
    List<(String, String, bool)> options,
    void Function(String) onChanged,
  ) {
    final c = context.colors;
    // A stored value whose option is unavailable (app uninstalled later) must
    // still render — add it as a disabled-looking entry instead of crashing
    // the DropdownButton value assertion.
    final known = options.any((o) => o.$1 == value);
    return DropdownButton<String>(
      value: known ? value : null,
      hint: known ? null : Text(value),
      isDense: true,
      style: TextStyle(color: c.textPrimary, fontSize: 12),
      items: [
        for (final (v, label, enabled) in options)
          DropdownMenuItem(
            value: v,
            enabled: enabled,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: enabled ? c.textPrimary : c.textMuted)),
          ),
      ],
      onChanged: (v) {
        if (v != null && v != value) onChanged(v);
      },
    );
  }
}
