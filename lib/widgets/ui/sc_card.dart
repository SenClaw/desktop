import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Surface card: 12 radius, hairline border, padding 16. [selected] swaps the
/// border for the accent, [onTap] makes it clickable, [raised] is for a card
/// that sits on another card.
class ScCard extends StatelessWidget {
  const ScCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppTokens.s16),
    this.selected = false,
    this.raised = false,
    this.onTap,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool selected;
  final bool raised;
  final VoidCallback? onTap;

  /// Overrides the border (a danger group).
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(AppTokens.rXl);
    return Material(
      color: raised ? c.surfaceRaised : c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
              color: selected ? c.accent : (borderColor ?? c.border))),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Dashed rounded outline around [child] (empty states, add cards).
class ScDashedBorder extends StatelessWidget {
  const ScDashedBorder({
    super.key,
    required this.child,
    this.radius = AppTokens.rXl,
    this.strokeWidth = 1.5,
    this.color,
  });

  final Widget child;
  final double radius;
  final double strokeWidth;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return CustomPaint(
      foregroundPainter: _DashedPainter(
          color: color ?? c.borderStrong, radius: radius, width: strokeWidth),
      child: child,
    );
  }
}

class _DashedPainter extends CustomPainter {
  _DashedPainter({required this.color, required this.radius, required this.width});
  final Color color;
  final double radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final rect = (Offset.zero & size).deflate(width / 2);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    for (final PathMetric m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPainter o) =>
      o.color != color || o.radius != radius || o.width != width;
}

/// Dashed "+ Add" card.
class ScAddCard extends StatelessWidget {
  const ScAddCard({super.key, required this.label, required this.onTap, this.minHeight = 120});
  final String label;
  final VoidCallback? onTap;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ScDashedBorder(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.rXl),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Text(label,
                  style: TextStyle(color: c.textSecondary, fontSize: 13)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Label, big value, caption.
class ScStatCard extends StatelessWidget {
  const ScStatCard({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.raised = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final String? caption;
  final bool raised;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ScCard(
      raised: raised,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 13)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  color: valueColor ?? c.textPrimary,
                  fontSize: 22,
                  height: 1.3,
                  fontWeight: FontWeight.w700)),
          if (caption != null) ...[
            const SizedBox(height: 4),
            Text(caption!, style: TextStyle(color: c.textMuted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

/// Square tinted letter tile; the tint comes from [seed] so the same name
/// always gets the same color. [size] 32 (default) or 22.
class ScLetterIcon extends StatelessWidget {
  const ScLetterIcon(this.seed, {super.key, this.size = 32, this.letter});
  final String seed;
  final double size;

  /// Overrides the first letter of [seed].
  final String? letter;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    var h = 0;
    for (final u in seed.codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    final hue = (h % 360).toDouble();
    final bg = dark
        ? HSLColor.fromAHSL(1, hue, 0.38, 0.28)
        : HSLColor.fromAHSL(1, hue, 0.60, 0.90);
    final fg = dark
        ? HSLColor.fromAHSL(1, hue, 0.75, 0.72)
        : HSLColor.fromAHSL(1, hue, 0.55, 0.32);
    final text = (letter ?? (seed.trim().isEmpty ? '?' : seed.trim().substring(0, 1)))
        .toUpperCase();
    final small = size < 28;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: bg.toColor(),
          borderRadius: BorderRadius.circular(small ? 6 : 8)),
      child: Text(text,
          style: TextStyle(
              color: fg.toColor(),
              fontSize: small ? 11 : 14,
              height: 1,
              fontWeight: FontWeight.w700)),
    );
  }
}
