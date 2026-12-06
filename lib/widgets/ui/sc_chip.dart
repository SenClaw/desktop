import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Filter chip ("Running 3"). 28 high and as wide as its text — never stretches
/// to its parent, so lay chips out in a [ScFilterBar] / Wrap, not a Column.
class ScFilterChip extends StatelessWidget {
  const ScFilterChip({
    super.key,
    required this.label,
    this.count,
    this.selected = false,
    required this.onTap,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = count == null ? label : '$label $count';
    return Material(
      color: selected ? c.accentSoft : Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: StadiumBorder(
          side: BorderSide(
              color: selected ? c.accent.withValues(alpha: 0.4) : c.borderStrong)),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints.tightFor(height: 28),
          child: Center(
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Text(text,
                  maxLines: 1,
                  style: TextStyle(
                      color: selected ? c.accent : c.textSecondary,
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
            ),
          ),
        ),
      ),
    );
  }
}

class ScSegment<T> {
  const ScSegment(this.value, this.label);
  final T value;
  final String label;
}

/// Compact joined toggle (Graph / Data / Facts).
class ScSegmented<T> extends StatelessWidget {
  const ScSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  final List<ScSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: c.borderStrong),
        borderRadius: BorderRadius.circular(AppTokens.rInput),
      ),
      child: IntrinsicWidth(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in segments)
              InkWell(
                onTap: () => onChanged(s.value),
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  color: s.value == value ? c.accentSoft : Colors.transparent,
                  child: Text(s.label,
                      maxLines: 1,
                      style: TextStyle(
                          color: s.value == value ? c.accent : c.textSecondary,
                          fontSize: 12,
                          height: 1.2,
                          fontWeight: s.value == value
                              ? FontWeight.w600
                              : FontWeight.w400)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
