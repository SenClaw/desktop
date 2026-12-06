import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// One column of a [ScTableCard]: a fixed [width], or a share of the rest by
/// [flex].
class ScTableColumn {
  const ScTableColumn(this.label, {this.flex = 1, this.width});
  final String label;
  final int flex;
  final double? width;
}

class _TableScope extends InheritedWidget {
  const _TableScope({required this.columns, required super.child});
  final List<ScTableColumn> columns;

  static List<ScTableColumn> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TableScope>()?.columns ??
      const [];

  @override
  bool updateShouldNotify(_TableScope old) => old.columns != columns;
}

Widget _cellBox(ScTableColumn? col, Widget child) {
  final padded = Padding(padding: const EdgeInsets.only(right: 12), child: child);
  return col?.width != null
      ? SizedBox(width: col!.width, child: padded)
      : Expanded(flex: col?.flex ?? 1, child: padded);
}

/// Bordered table card: an UPPER 11 header row from [columns] (skipped when
/// empty), then [rows] (usually [ScTableRow]s) divided by hairlines. Scrolls
/// sideways when narrower than [minWidth].
class ScTableCard extends StatelessWidget {
  const ScTableCard({
    super.key,
    this.columns = const [],
    required this.rows,
    this.minWidth = 0,
  });

  final List<ScTableColumn> columns;
  final List<Widget> rows;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Widget content = _TableScope(
      columns: columns,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (columns.isNotEmpty)
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: rows.isEmpty
                  ? null
                  : BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.border))),
              child: Row(
                children: [
                  for (final col in columns)
                    _cellBox(
                      col,
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(col.label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: c.textMuted,
                                fontSize: 11,
                                letterSpacing: 0.66,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                ],
              ),
            ),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.border),
            rows[i],
          ],
        ],
      ),
    );
    final Widget table = minWidth <= 0
        ? content
        : LayoutBuilder(builder: (context, box) {
            if (box.maxWidth >= minWidth) return content;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: minWidth, child: content),
            );
          });
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rTable),
      ),
      child: table,
    );
  }
}

/// A row of a [ScTableCard]; [cells] line up with the card's columns.
/// [expanded] shows under the row (details), [selected] tints it.
class ScTableRow extends StatelessWidget {
  const ScTableRow({
    super.key,
    required this.cells,
    this.onTap,
    this.selected = false,
    this.expanded,
  });

  final List<Widget> cells;
  final VoidCallback? onTap;
  final bool selected;
  final Widget? expanded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final columns = _TableScope.of(context);
    final row = Container(
      color: selected ? c.accentSoft : null,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            _cellBox(
              i < columns.length ? columns[i] : null,
              Align(alignment: Alignment.centerLeft, child: cells[i]),
            ),
        ],
      ),
    );
    final tappable =
        onTap == null ? row : InkWell(onTap: onTap, child: row);
    if (expanded == null) return tappable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tappable,
        Divider(height: 1, thickness: 1, color: c.border),
        expanded!,
      ],
    );
  }
}
