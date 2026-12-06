import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import 'sc_card.dart';
import 'sc_header.dart';
import 'sc_style.dart';

/// A group card of a settings section or a detail pane: a small uppercase
/// muted heading, then [children] (usually [ScRow]s) divided by thin lines.
/// [danger] gives it the red border and heading of a "Danger zone".
class ScGroupCard extends StatelessWidget {
  const ScGroupCard({
    super.key,
    this.title,
    this.description,
    required this.children,
    this.danger = false,
    this.divided = true,
    this.trailing,
    this.icon,
    this.raised = false,
  });

  final String? title;

  /// A small icon before the heading.
  final IconData? icon;

  /// A muted line under the heading.
  final String? description;
  final List<Widget> children;
  final bool danger;

  /// Draw a thin line between the children. Off for free-form content.
  final bool divided;

  /// Sits at the right end of the heading line (a reload or add button).
  final Widget? trailing;

  /// For a group on top of a card.
  final bool raised;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final headColor = danger ? c.danger : c.textMuted;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppTokens.s16),
      child: ScCard(
        raised: raised,
        borderColor: danger ? c.danger.withValues(alpha: 0.35) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null || trailing != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s4),
                child: Row(
                  children: [
                    if (icon != null && title != null) ...[
                      Icon(icon, size: 14, color: headColor),
                      const SizedBox(width: AppTokens.s8),
                    ],
                    if (title != null)
                      Expanded(child: ScSectionLabel(title!, color: headColor))
                    else
                      const Spacer(),
                    ?trailing,
                  ],
                ),
              ),
            if (description != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s4),
                child: Text(description!,
                    style: TextStyle(color: c.textMuted, fontSize: 12)),
              ),
            for (var i = 0; i < children.length; i++) ...[
              if (divided && i > 0) Divider(height: 1, color: c.border),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// One row of a [ScGroupCard]: label (500) and a muted 12px description on the
/// left, the [control] on the right. [stacked] puts the control under the text
/// instead, for a wide field. [below] adds free-form content under the row.
class ScRow extends StatelessWidget {
  const ScRow({
    super.key,
    required this.label,
    this.description,
    this.control,
    this.below,
    this.stacked = false,
  });

  final String label;
  final String? description;
  final Widget? control;
  final Widget? below;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                color: c.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w500)),
        if (description != null && description!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(description!,
                style: TextStyle(color: c.textMuted, fontSize: 12)),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (control == null)
            text
          else if (stacked) ...[
            text,
            const SizedBox(height: AppTokens.s8),
            control!,
          ] else
            Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: AppTokens.s16),
                Flexible(flex: 0, child: control!),
              ],
            ),
          if (below != null) ...[
            const SizedBox(height: AppTokens.s8),
            below!,
          ],
        ],
      ),
    );
  }
}

/// A [ScRow] whose control is a switch.
class ScSwitchRow extends StatelessWidget {
  const ScSwitchRow({
    super.key,
    required this.label,
    this.description,
    required this.value,
    required this.onChanged,
    this.below,
  });

  final String label;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? below;

  @override
  Widget build(BuildContext context) => ScRow(
        label: label,
        description: description,
        below: below,
        control: SizedBox(
          width: 42,
          height: 26,
          child: Transform.scale(
            scale: 0.8,
            alignment: Alignment.centerRight,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ),
      );
}

/// Muted [label] column and a value ([value] text, or any [child]).
class ScKeyValue extends StatelessWidget {
  const ScKeyValue({
    super.key,
    required this.label,
    this.value,
    this.child,
    this.mono = false,
    this.labelWidth = 100,
  }) : assert(value != null || child != null);

  final String label;
  final String? value;
  final Widget? child;
  final bool mono;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(label,
                style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: child ??
                SelectableText(value!,
                    style: mono
                        ? scMono(size: 12, color: c.textPrimary)
                        : TextStyle(color: c.textPrimary, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
