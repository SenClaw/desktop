import 'package:flutter/material.dart';
import '../core/i18n/l10n.dart';
import '../theme/tokens.dart';

/// Marks a subtree as hosted inside a hub page's tab (`lib/app/hub_page.dart`).
/// [SectionScaffold] reads it to drop its own title — the hub's header and the
/// selected tab already name the page — while keeping its subtitle and actions.
class HubEmbed extends InheritedWidget {
  const HubEmbed({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HubEmbed>() != null;

  @override
  bool updateShouldNotify(HubEmbed oldWidget) => false;
}

/// Standard page chrome: a header bar with title + optional actions, then body.
/// Inside a hub tab ([HubEmbed]) the title is left out; the bar keeps the
/// subtitle and actions, and disappears when it has neither.
class SectionScaffold extends StatelessWidget {
  const SectionScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    required this.body,
    this.keepTitleInHub = false,
  });

  /// Keep the title even inside a hub tab — for a detail page whose title is
  /// the item's own name (a project, a board), which the tab does not say.
  final bool keepTitleInHub;

  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final embedded = HubEmbed.of(context) && !keepTitleInHub;
    final hasActions = actions != null && actions!.isNotEmpty;
    if (embedded) {
      if (subtitle == null && !hasActions) return body;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.s24),
            decoration: BoxDecoration(
              color: c.bg,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    subtitle ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ),
                if (hasActions) ...[
                  const SizedBox(width: AppTokens.s16),
                  ...actions!,
                ],
              ],
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.s24),
          decoration: BoxDecoration(
            color: c.bg,
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              // Flexible, not a bare Column + Spacer: a long subtitle claimed
              // its full intrinsic width and pushed `actions` past the right
              // edge (RenderFlex overflow) on anything but a wide window.
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 20,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textMuted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (actions != null && actions!.isNotEmpty) ...[
                const SizedBox(width: AppTokens.s16),
                ...actions!,
              ],
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

/// Lightweight placeholder for feature areas not yet migrated. Records which
/// migration phase the feature lands in.
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.feature, required this.phase});
  final String feature;
  final String phase;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.construction_outlined, size: 40, color: c.textMuted),
          const SizedBox(height: AppTokens.s12),
          Text(
            context.trArgs('{feature} — migration {phase}',
                {'feature': feature, 'phase': phase}),
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: AppTokens.s4),
          Text(
            context.tr('Scaffolded. Implementation tracked in the migration plan.'),
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
