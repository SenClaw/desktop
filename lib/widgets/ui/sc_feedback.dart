import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import 'sc_card.dart';
import 'sc_style.dart';

/// 6-high progress bar with optional [trailing] text ("620/1000", mono).
class ScProgress extends StatelessWidget {
  const ScProgress({
    super.key,
    required this.value,
    this.tone = ScTone.accent,
    this.trailing,
  });

  /// 0..1.
  final double value;
  final ScTone tone;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        height: 6,
        color: c.textPrimary.withValues(alpha: 0.08),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          child: Container(color: tone.fg(c)),
        ),
      ),
    );
    if (trailing == null) return bar;
    return Row(
      children: [
        Expanded(child: bar),
        const SizedBox(width: AppTokens.s12),
        Text(trailing!, style: scMono(size: 12, color: c.textPrimary)),
      ],
    );
  }
}

/// Dashed empty-state box with a centered [message] and an optional [action].
class ScEmpty extends StatelessWidget {
  const ScEmpty({super.key, required this.message, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: double.infinity,
      child: ScDashedBorder(
        radius: AppTokens.rTable,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.5)),
              if (action != null) ...[
                const SizedBox(height: AppTokens.s8),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

final _levelRe = RegExp(r'\b(WARN(?:ING)?|ERROR)\b');

/// Monospace log text (11.5). `WARN` is amber and `ERROR` red. Selectable,
/// scrolls on both axes; [maxHeight] caps it.
class ScLogView extends StatelessWidget {
  const ScLogView({super.key, required this.text, this.maxHeight});
  final String text;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = scMono(size: 11.5, color: c.textSecondary, height: 1.6);
    final spans = <TextSpan>[];
    var last = 0;
    for (final m in _levelRe.allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      spans.add(TextSpan(
          text: m.group(0),
          style: TextStyle(
              color: m.group(1) == 'ERROR' ? c.danger : c.warning)));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    final body = SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText.rich(TextSpan(style: base, children: spans)),
      ),
    );
    return Container(
      width: double.infinity,
      constraints: maxHeight == null ? null : BoxConstraints(maxHeight: maxHeight!),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.logBg,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: maxHeight == null
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText.rich(TextSpan(style: base, children: spans)))
          : body,
    );
  }
}
