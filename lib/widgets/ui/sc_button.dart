import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

enum ScButtonVariant { primary, normal, danger, ghost }

enum ScButtonSize { md, sm }

/// The one button. [label] and/or [icon]; no [label] makes a square icon
/// button. A null [onPressed] disables it. Sizes to its content.
class ScButton extends StatelessWidget {
  const ScButton({
    super.key,
    this.label,
    this.icon,
    required this.onPressed,
    this.variant = ScButtonVariant.normal,
    this.size = ScButtonSize.md,
    this.tooltip,
  }) : assert(label != null || icon != null);

  /// Square icon-only button.
  const ScButton.icon({
    super.key,
    required IconData this.icon,
    required this.onPressed,
    this.variant = ScButtonVariant.normal,
    this.size = ScButtonSize.md,
    this.tooltip,
  }) : label = null;

  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final ScButtonVariant variant;
  final ScButtonSize size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sm = size == ScButtonSize.sm;
    final height = sm ? 26.0 : 30.0;
    final (bg, border, fg) = switch (variant) {
      ScButtonVariant.primary => (c.accent, c.accent, c.onAccent),
      ScButtonVariant.normal => (c.surface, c.borderStrong, c.textPrimary),
      ScButtonVariant.danger => (c.surface, c.borderStrong, c.danger),
      ScButtonVariant.ghost =>
        (Colors.transparent, Colors.transparent, c.textPrimary),
    };
    final style = TextStyle(
      color: fg,
      fontSize: sm ? 12 : 12.5,
      fontWeight:
          variant == ScButtonVariant.primary ? FontWeight.w600 : FontWeight.w400,
      height: 1.2,
    );
    final iconSize = sm ? 13.0 : 14.0;
    final content = label == null
        ? Icon(icon, size: iconSize + 1, color: fg)
        : Padding(
            padding: EdgeInsets.symmetric(horizontal: sm ? 9 : 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: iconSize, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(label!, maxLines: 1, style: style),
              ],
            ),
          );
    Widget button = Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: Material(
        color: bg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          side: BorderSide(color: border),
        ),
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: height,
                maxHeight: height,
                minWidth: label == null ? height : 0),
            child: Center(widthFactor: 1, child: content),
          ),
        ),
      ),
    );
    if (tooltip != null) button = Tooltip(message: tooltip!, child: button);
    return button;
  }
}
