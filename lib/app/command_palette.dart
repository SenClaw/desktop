import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/i18n/l10n.dart';
import '../features/chat/agents_provider.dart' show selectedJidProvider;
import '../features/chat/groups_provider.dart';
import '../features/settings/settings_nav.dart';
import '../features/settings/settings_screen.dart' show settingsSectionProvider;
import '../theme/tokens.dart';
import 'nav.dart';

/// One thing the palette can open.
class PaletteEntry {
  const PaletteEntry(this.title, this.kind, this.icon, this.run,
      {this.extra = ''});
  final String title;

  /// Shown on the right: Page, Settings, Session…
  final String kind;
  final IconData icon;
  /// Runs after the palette closed, so it gets the router and the provider
  /// container rather than the palette's own (disposed) context.
  final void Function(GoRouter router, ProviderContainer container) run;

  /// Extra words the search matches.
  final String extra;
}

/// Hub tabs worth jumping to directly: (path, hub label, tab label).
const _hubTabs = [
  ('/projects?tab=boards', 'Projects', 'Boards'),
  ('/projects?tab=teams', 'Projects', 'Teams'),
  ('/projects?tab=templates', 'Projects', 'Board templates'),
  ('/space?tab=notes', 'Space', 'Notes'),
  ('/space?tab=calendar', 'Space', 'Calendar'),
  ('/space?tab=wiki', 'Space', 'Wiki'),
  ('/space?tab=knowledge', 'Space', 'Knowledge'),
  ('/apps?tab=widgets', 'Apps', 'Widgets'),
  ('/apps?tab=manage', 'Apps', 'Manage'),
  ('/automations?tab=schedules', 'Automations', 'Schedules'),
  ('/automations?tab=workflows', 'Automations', 'Workflows'),
  ('/automations?tab=processes', 'Automations', 'Processes'),
  ('/automations?tab=datasets', 'Automations', 'Datasets'),
  ('/status?tab=usage', 'Status', 'Usage'),
];

List<PaletteEntry> _entries(BuildContext context, WidgetRef ref) {
  final t = context.tr;
  return [
    for (final s in [...navSections, ...navFooterSections, navSettings])
      PaletteEntry(t(s.label), t('Page'), s.icon,
          (r, _) => r.go(s.path),
          extra: s.label),
    PaletteEntry(t('Status'), t('Page'), Icons.circle_outlined,
        (r, _) => r.go('/status'),
        extra: 'status daemon diagnostics logs'),
    for (final (path, hub, tab) in _hubTabs)
      PaletteEntry('${t(hub)} › ${t(tab)}', t('Page'), Icons.tab_outlined,
          (r, _) => r.go(path),
          extra: '$hub $tab'),
    for (final (group, items) in settingsGroups)
      for (final item in items)
        PaletteEntry('${t('Settings')} › ${t(item.label)}', t('Settings'),
            item.icon, (r, c) {
          c.read(settingsSectionProvider.notifier).state = item.firstKey;
          r.go('/settings');
        }, extra: '$group ${item.label} ${item.keywords}'),
    for (final g in ref.read(groupsProvider))
      PaletteEntry(g.name, t('Session'), Icons.forum_outlined, (r, c) {
        c.read(selectedJidProvider.notifier).state = g.jid;
        r.go('/chat');
      }),
  ];
}

/// ⌘K / Ctrl+K: type to find any page, hub tab, settings section or session
/// and open it. Enter opens the highlighted row; ↑/↓ move.
Future<void> showCommandPalette(BuildContext context) => showDialog<void>(
      context: context,
      barrierColor: Colors.black38,
      builder: (_) => const _CommandPalette(),
    );

class _CommandPalette extends ConsumerStatefulWidget {
  const _CommandPalette();

  @override
  ConsumerState<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends ConsumerState<_CommandPalette> {
  String _query = '';
  int _index = 0;

  List<PaletteEntry> _matches(List<PaletteEntry> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all.where((e) => e.kind == context.tr('Page')).toList();
    return all
        .where((e) =>
            e.title.toLowerCase().contains(q) || e.extra.toLowerCase().contains(q))
        .take(40)
        .toList();
  }

  void _open(PaletteEntry e) {
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    Navigator.of(context).pop();
    e.run(router, container);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = _matches(_entries(context, ref));
    final sel = shown.isEmpty ? 0 : _index.clamp(0, shown.length - 1);
    return Align(
      alignment: const Alignment(0, -0.55),
      child: Material(
        color: c.surface,
        elevation: 12,
        borderRadius: BorderRadius.circular(AppTokens.rXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      setState(() => _index = (sel + 1).clamp(0, shown.length - 1)),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      setState(() => _index = (sel - 1).clamp(0, shown.length - 1)),
                },
                child: TextField(
                  key: const ValueKey('command-palette-field'),
                  autofocus: true,
                  onChanged: (v) => setState(() {
                    _query = v;
                    _index = 0;
                  }),
                  onSubmitted: (_) {
                    if (shown.isNotEmpty) _open(shown[sel]);
                  },
                  style: TextStyle(fontSize: 15, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: context.tr('Go to a page, setting or session…'),
                    hintStyle: TextStyle(color: c.textMuted, fontSize: 15),
                    prefixIcon: Icon(Icons.search, color: c.textMuted),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        vertical: AppTokens.s16, horizontal: AppTokens.s8),
                  ),
                ),
              ),
              Container(height: 1, color: c.border),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(AppTokens.s24),
                        child: Text(context.tr('Nothing matches'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: c.textMuted)),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding:
                            const EdgeInsets.symmetric(vertical: AppTokens.s6),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final e = shown[i];
                          final on = i == sel;
                          return InkWell(
                            onTap: () => _open(e),
                            child: Container(
                              color: on ? c.accentSoft : Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppTokens.s16,
                                  vertical: AppTokens.s8),
                              child: Row(children: [
                                Icon(e.icon,
                                    size: 16,
                                    color: on ? c.accent : c.textMuted),
                                const SizedBox(width: AppTokens.s12),
                                Expanded(
                                  child: Text(e.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: on ? c.accent : c.textPrimary,
                                          fontSize: 13.5)),
                                ),
                                Text(e.kind,
                                    style: TextStyle(
                                        color: c.textMuted, fontSize: 11.5)),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
