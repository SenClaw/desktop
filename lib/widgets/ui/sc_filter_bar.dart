import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Chips in a wrapping row (they keep their own width) and an optional
/// [trailing] widget — usually a [ScSearchField] — pushed to the right.
class ScFilterBar extends StatelessWidget {
  const ScFilterBar({super.key, this.chips = const [], this.trailing});
  final List<Widget> chips;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final wrap = Wrap(
      spacing: AppTokens.s8,
      runSpacing: AppTokens.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: chips,
    );
    if (trailing == null) return wrap;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: Align(alignment: Alignment.centerLeft, child: wrap)),
        const SizedBox(width: AppTokens.s12),
        trailing!,
      ],
    );
  }
}

/// 32-high search input with a leading magnifier. [width] null fills the row.
class ScSearchField extends StatelessWidget {
  const ScSearchField({
    super.key,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.hint,
    this.width = 200,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? hint;
  final double? width;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTokens.rInput),
        borderSide: BorderSide(color: color));
    final field = SizedBox(
      height: 32,
      width: width,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        autofocus: autofocus,
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(color: c.textPrimary, fontSize: 13, height: 1.2),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: c.surface,
          hintText: hint,
          hintStyle: TextStyle(color: c.textMuted, fontSize: 13, height: 1.2),
          prefixIcon: Icon(Icons.search, size: 15, color: c.textMuted),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 32, minHeight: 32),
          contentPadding: const EdgeInsets.only(right: 12),
          border: border(c.borderStrong),
          enabledBorder: border(c.borderStrong),
          focusedBorder: border(c.accent),
        ),
      ),
    );
    return field;
  }
}
