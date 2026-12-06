import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Semantic color of a pill, dot, progress bar or stat.
enum ScTone { ok, danger, warning, accent, cyan, purple, neutral }

extension ScToneColors on ScTone {
  /// Foreground (text, dot, bar fill).
  Color fg(AppColors c) => switch (this) {
        ScTone.ok => c.success,
        ScTone.danger => c.danger,
        ScTone.warning => c.warning,
        ScTone.accent => c.accent,
        ScTone.cyan => c.cyan,
        ScTone.purple => c.purple,
        ScTone.neutral => c.textSecondary,
      };

  /// Soft background behind [fg].
  Color bg(AppColors c) => switch (this) {
        ScTone.neutral => c.textPrimary.withValues(alpha: 0.08),
        _ => fg(c).withValues(alpha: 0.15),
      };
}

const List<String> _monoFallback = [
  'SF Mono',
  'Menlo',
  'Consolas',
  'Roboto Mono',
  'monospace',
];

/// Monospace text style (ids, paths, numbers, logs).
TextStyle scMono({
  double size = 12,
  Color? color,
  FontWeight? weight,
  double? height,
}) =>
    TextStyle(
      fontFamily: AppTokens.fontMono,
      fontFamilyFallback: _monoFallback,
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
    );
