import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Widest a settings section grows; wider windows leave the rest empty.
const double kSettingsMaxWidth = 860;

/// A group card of a settings section: a small uppercase muted heading, then
/// [children] (usually [SettingsRow]s) divided by thin lines. [danger] gives it
/// the red border and heading of a "Danger zone".
class SettingsGroupCard extends StatelessWidget {
  const SettingsGroupCard({
    super.key,
    this.title,
    this.description,
    required this.children,
    this.danger = false,
    this.divided = true,
    this.trailing,
    this.icon,
  });

  final String? title;

  /// A small icon before the heading.
  final IconData? icon;

  /// A muted line under the heading, for a group whose purpose is not obvious.
  final String? description;
  final List<Widget> children;
  final bool danger;

  /// Draw a thin line between the children. Off for free-form content.
  final bool divided;

  /// Sits at the right end of the heading line (a reload or add button).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final headColor = danger ? AppTokens.danger : c.textMuted;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppTokens.s16),
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(
            color: danger ? AppTokens.danger.withValues(alpha: 0.3) : c.border),
        borderRadius: BorderRadius.circular(AppTokens.rXl),
      ),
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
                    Expanded(
                      child: Text(title!.toUpperCase(),
                          style: TextStyle(
                              color: headColor,
                              fontSize: 12,
                              letterSpacing: 0.6,
                              fontWeight: FontWeight.w600)),
                    )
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
    );
  }
}

/// One row of a [SettingsGroupCard]: label (500) and a muted 12px description
/// on the left, the [control] on the right. [stacked] puts the control under the
/// text instead, for a wide field. [below] adds free-form content (a notice, an
/// error) under the row.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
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
                color: c.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w500)),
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

/// A [SettingsRow] whose control is a switch.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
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
  Widget build(BuildContext context) => SettingsRow(
        label: label,
        description: description,
        below: below,
        control: Switch(value: value, onChanged: onChanged),
      );
}
