import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Page title (20/700) with a muted subtitle and trailing [actions].
/// [compact] is the in-tab header (15/600). Callers own the outer padding.
class ScPageHeader extends StatelessWidget {
  const ScPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: c.textPrimary,
                fontSize: compact ? 15 : 20,
                height: 1.3,
                fontWeight: compact ? FontWeight.w600 : FontWeight.w700)),
        if (subtitle != null)
          Text(subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: c.textMuted, fontSize: compact ? 12 : 13, height: 1.4)),
      ],
    );
    if (actions.isEmpty) return text;
    // Actions keep their natural width at the right edge; they wrap only when
    // they would take more than 60% of the row.
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: text),
          const SizedBox(width: AppTokens.s12),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppTokens.s8,
              runSpacing: AppTokens.s8,
              children: actions,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small uppercase muted group label (10.5).
class ScSectionLabel extends StatelessWidget {
  const ScSectionLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(
          color: color ?? context.colors.textMuted,
          fontSize: 10.5,
          letterSpacing: 0.74,
          fontWeight: FontWeight.w600));
}
