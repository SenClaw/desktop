import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import 'sc_style.dart';

/// Status pill: 20 high, fully rounded, soft tone background.
class ScPill extends StatelessWidget {
  const ScPill(this.label,
      {super.key, this.tone = ScTone.neutral, this.mono = false})
      : color = null;

  /// A pill in an arbitrary [color] (a value that comes from data).
  const ScPill.colored(this.label, Color this.color,
      {super.key, this.mono = false})
      : tone = ScTone.neutral;

  final String label;
  final ScTone tone;
  final Color? color;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? tone.fg(c);
    final bg = color != null ? color!.withValues(alpha: 0.15) : tone.bg(c);
    final base = TextStyle(color: fg, fontSize: 11, height: 1.2);
    // Center(widthFactor: 1) keeps the pill as wide as its text even under
    // loose constraints (a Container with alignment would fill them).
    return DecoratedBox(
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(AppTokens.rFull)),
      child: ConstrainedBox(
        constraints: const BoxConstraints.tightFor(height: 20),
        child: Center(
          widthFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono ? scMono(size: 11, color: fg, height: 1.2) : base),
          ),
        ),
      ),
    );
  }
}

/// 8px status dot with an optional label.
class ScStatusDot extends StatelessWidget {
  const ScStatusDot({super.key, this.tone = ScTone.ok, this.label});
  final ScTone tone;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
            color: tone == ScTone.neutral ? c.textMuted : tone.fg(c),
            shape: BoxShape.circle));
    if (label == null) return dot;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: 6),
        Flexible(
          child: Text(label!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textPrimary, fontSize: 13)),
        ),
      ],
    );
  }
}
