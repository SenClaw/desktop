import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/i18n/l10n.dart';
import '../theme/tokens.dart';
import '../widgets/section_scaffold.dart' show HubEmbed;
import 'command_palette.dart' show showCommandPalette;

/// One tab of a [HubPage]. [key] is what `?tab=` carries in the URL.
class HubTab {
  const HubTab({
    required this.key,
    required this.label,
    required this.builder,
    this.badge = 0,
  });
  final String key;
  final String label;
  final WidgetBuilder builder;

  /// A count shown beside the label (0 hides it).
  final int badge;
}

/// A rail destination that groups several screens under one header and a tab
/// row: Space (notes, calendar, wiki, knowledge), Apps, Automations, Status,
/// Projects. Which tab shows is `?tab=<key>` on [basePath], so every tab can be
/// deep-linked and the old per-screen routes redirect straight to it.
class HubPage extends StatelessWidget {
  const HubPage({
    super.key,
    required this.title,
    required this.basePath,
    required this.tabs,
    required this.current,
    this.subtitle,
    this.searchHint,
  });

  final String title;

  /// When set, a search box at the header's right that opens the command
  /// palette (⌘K), worded for what this hub holds.
  final String? searchHint;
  final String? subtitle;
  final String basePath;
  final List<HubTab> tabs;

  /// The `?tab=` value; an unknown or missing one falls back to the first tab.
  final String? current;

  /// The header (title, subtitle line, tab row) plus its bottom border. Fixed,
  /// so what the shell lays over a hub's body — a running Space App — can
  /// leave the header and its tabs reachable.
  static const double headerHeight = 104;

  /// Reads the `?tab=` query parameter of the current route.
  static String? tabOf(GoRouterState state) => state.uri.queryParameters['tab'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = tabs.firstWhere(
      (t) => t.key == current,
      orElse: () => tabs.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: c.bg,
          height: headerHeight - 1,
          padding: const EdgeInsets.fromLTRB(
            AppTokens.s24,
            AppTokens.s16,
            AppTokens.s24,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  TextStyle(color: c.textMuted, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (searchHint != null) HubSearchBox(hint: searchHint!),
                ],
              ),
              const Spacer(),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final t in tabs)
                      _HubTabButton(
                        tab: t,
                        active: t.key == active.key,
                        onTap: () => context.go('$basePath?tab=${t.key}'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(height: 1, color: c.border),
        Expanded(
          child: HubEmbed(
            child: KeyedSubtree(
              key: ValueKey('$basePath/${active.key}'),
              child: active.builder(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _HubTabButton extends StatelessWidget {
  const _HubTabButton({
    required this.tab,
    required this.active,
    required this.onTap,
  });
  final HubTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s12,
          vertical: AppTokens.s8,
        ),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? c.accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(tab.label),
              style: TextStyle(
                color: active ? c.accent : c.textSecondary,
                fontSize: 13,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            if (tab.badge > 0) ...[
              const SizedBox(width: AppTokens.s6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: AppTokens.success.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppTokens.rFull),
                ),
                child: Text(
                  '${tab.badge}',
                  style: const TextStyle(
                    color: AppTokens.success,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Looks like a search field; opens the command palette, which searches
/// everything (notes, wiki, facts, apps, chats).
/// The header search box: a 300px field that opens the command palette.
class HubSearchBox extends StatelessWidget {
  const HubSearchBox({super.key, required this.hint});
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      key: const ValueKey('hub-search'),
      onTap: () => showCommandPalette(context),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: 300,
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: c.border),
        ),
        child: Row(children: [
          Icon(Icons.search, size: 15, color: c.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(context.tr(hint),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          ),
          Text('⌘K', style: TextStyle(color: c.textMuted, fontSize: 11)),
        ]),
      ),
    );
  }
}
