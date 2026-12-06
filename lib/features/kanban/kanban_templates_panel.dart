import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../models/kanban_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';
import '../projects/project_widgets.dart' show CardGrid;
import 'kanban_providers.dart';

enum _TplFilter { all, builtin, custom }

/// Projects → Board templates: manage the reusable column templates used when
/// creating boards. Builtins are read-only; custom templates can be created,
/// edited, imported (paste exported JSON) and exported (copy to clipboard).
class KanbanTemplatesPanel extends ConsumerStatefulWidget {
  const KanbanTemplatesPanel({super.key});

  @override
  ConsumerState<KanbanTemplatesPanel> createState() =>
      _KanbanTemplatesPanelState();
}

class _KanbanTemplatesPanelState extends ConsumerState<KanbanTemplatesPanel> {
  _TplFilter _filter = _TplFilter.all;

  @override
  Widget build(BuildContext context) {
    final templates = ref.watch(kanbanTemplatesProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTokens.s24, AppTokens.s16, AppTokens.s24, 0),
        child: Row(children: [
          Expanded(
            child: ScPageHeader(
              compact: true,
              title: context.tr('Board templates'),
              subtitle: context.tr('Reusable column sets for new boards'),
            ),
          ),
          const SizedBox(width: AppTokens.s12),
          ScButton.icon(
            tooltip: context.tr('Reload'),
            icon: Icons.refresh,
            onPressed: () => ref.invalidate(kanbanTemplatesProvider),
          ),
          const SizedBox(width: AppTokens.s8),
          ScButton(
            onPressed: () => _showImportDialog(context, ref),
            label: context.tr('Import'),
          ),
          const SizedBox(width: AppTokens.s8),
          ScButton(
            variant: ScButtonVariant.primary,
            onPressed: () => _showEditor(context, ref, null),
            icon: Icons.add,
            label: context.tr('New template'),
          ),
        ]),
      ),
      Expanded(
        child: templates.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) => _body(context, list),
        ),
      ),
    ]);
  }

  Widget _body(BuildContext context, List<KanbanTemplate> list) {
    final builtinN = list.where((t) => t.builtin).length;
    final counts = {
      _TplFilter.all: list.length,
      _TplFilter.builtin: builtinN,
      _TplFilter.custom: list.length - builtinN,
    };
    final labels = {
      _TplFilter.all: context.tr('All'),
      _TplFilter.builtin: context.tr('Built-in'),
      _TplFilter.custom: context.tr('Yours'),
    };
    final shown = [
      for (final t in list)
        if (_filter == _TplFilter.all ||
            (_filter == _TplFilter.builtin) == t.builtin)
          t,
    ];
    return ListView(
      padding: const EdgeInsets.all(AppTokens.s24),
      children: [
        ScFilterBar(chips: [
          for (final f in _TplFilter.values)
            ScFilterChip(
              label: labels[f]!,
              count: counts[f],
              selected: _filter == f,
              onTap: () => setState(() => _filter = f),
            ),
        ]),
        const SizedBox(height: AppTokens.s16),
        CardGrid(children: [
          for (final t in shown) _TemplateCard(template: t),
          ScAddCard(
            label: '+ ${context.tr('New template')}',
            minHeight: 120,
            onTap: () => _showEditor(context, ref, null),
          ),
        ]),
      ],
    );
  }
}

class _TemplateCard extends ConsumerWidget {
  const _TemplateCard({required this.template});
  final KanbanTemplate template;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final cols = template.columns;
    return ScCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Row(children: [
              // Builtin names/descriptions are authored English from the
              // daemon; custom ones are user data and stay verbatim.
              Flexible(
                child: Text(
                    template.builtin
                        ? context.tr(template.name)
                        : template.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: AppTokens.s8),
              if (template.builtin)
                ScPill(context.tr('builtin'))
              else
                ScPill(context.tr('custom'), tone: ScTone.accent),
            ]),
          ),
          Text(context.trArgs('{n} columns', {'n': cols.length}),
              style: scMono(size: 11, color: c.textMuted)),
        ]),
        if (template.description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                template.builtin
                    ? context.tr(template.description)
                    : template.description,
                style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          ),
        const SizedBox(height: AppTokens.s12),
        Wrap(
          spacing: 4,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (int i = 0; i < cols.length; i++) ...[
              if (i > 0)
                Icon(Icons.arrow_forward, size: 12, color: c.textMuted),
              _ColumnPill(column: cols[i]),
            ],
          ],
        ),
        const SizedBox(height: AppTokens.s12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ScButton(
              size: ScButtonSize.sm,
              label: context.tr('Export JSON'),
              onPressed: () => _export(context, template)),
          if (template.builtin)
            ScButton(
                size: ScButtonSize.sm,
                label: context.tr('Duplicate'),
                onPressed: () =>
                    _showEditor(context, ref, template, clone: true))
          else ...[
            ScButton(
                size: ScButtonSize.sm,
                label: context.tr('Edit'),
                onPressed: () => _showEditor(context, ref, template)),
            ScButton(
                size: ScButtonSize.sm,
                label: context.tr('Duplicate'),
                onPressed: () =>
                    _showEditor(context, ref, template, clone: true)),
            ScButton(
                size: ScButtonSize.sm,
                variant: ScButtonVariant.danger,
                label: context.tr('Delete'),
                onPressed: () => _confirmDelete(context, ref, template)),
          ],
        ]),
      ]),
    );
  }
}

/// A column of a template: its colour square and title (the kit has no pill
/// with a leading swatch).
class _ColumnPill extends StatelessWidget {
  const _ColumnPill({required this.column});
  final KanbanTemplateColumn column;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = _parseColor(column.color) ?? c.textMuted;
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: c.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(column.title,
            style: TextStyle(color: c.textPrimary, fontSize: 12)),
        if (column.wipLimit != null) ...[
          const SizedBox(width: 6),
          Text('WIP ${column.wipLimit}',
              style: TextStyle(color: c.textMuted, fontSize: 10)),
        ],
      ]),
    );
  }
}

Color? _parseColor(String? hex) {
  if (hex == null) return null;
  var h = hex.replaceAll('#', '').trim();
  if (h.length == 6) h = 'FF$h';
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(v);
}

// ── Export / import ─────────────────────────────────────────────────────────

void _export(BuildContext context, KanbanTemplate t) {
  final json = const JsonEncoder.withIndent('  ').convert(t.toJson());
  Clipboard.setData(ClipboardData(text: json));
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.trArgs(
          'Copied "{name}" template JSON to clipboard', {'name': t.name}))));
}

Future<void> _showImportDialog(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final ctl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (dctx) => AlertDialog(
      backgroundColor: dctx.colors.surface,
      title: Text(dctx.tr('Import template')),
      content: SizedBox(
        width: 480,
        child: TextField(
          controller: ctl,
          autofocus: true,
          maxLines: 12,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: InputDecoration(
              hintText: dctx.tr('Paste exported template JSON…'),
              border: const OutlineInputBorder()),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(dctx.tr('Cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(dctx.tr('Import'))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final j = json.decode(ctl.text) as Map<String, dynamic>;
    final t = KanbanTemplate.fromJson(j);
    if (t.name.trim().isEmpty || t.columns.isEmpty) {
      throw L10n.global.t('Template needs a name and at least one column');
    }
    await ref
        .read(kanbanApiProvider)
        .saveTemplate(t.name, t.description, t.columns);
    messenger.showSnackBar(SnackBar(
        content:
            Text(L10n.global.tArgs('Imported "{name}"', {'name': t.name}))));
  } catch (e) {
    messenger.showSnackBar(SnackBar(
        content: Text(L10n.global.tArgs('Import failed: {e}', {'e': e}))));
  }
}

Future<void> _confirmDelete(
    BuildContext context, WidgetRef ref, KanbanTemplate t) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dctx) => AlertDialog(
      backgroundColor: dctx.colors.surface,
      title: Text(dctx.trArgs('Delete "{name}"?', {'name': t.name})),
      content: Text(dctx.tr('This custom template will be removed. Boards '
          'already created from it are not affected.')),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(dctx.tr('Cancel'))),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTokens.danger),
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(dctx.tr('Delete'))),
      ],
    ),
  );
  if (ok == true) {
    await ref.read(kanbanApiProvider).deleteTemplate(t.id);
  }
}

// ── Editor ──────────────────────────────────────────────────────────────────

const _roles = [
  'triage',
  'todo',
  'ready',
  'in_progress',
  'blocked',
  'done',
  'custom',
];

class _EditableColumn {
  _EditableColumn(this.title, this.role, this.color, this.wip);
  String title;
  String role;
  String? color;
  int? wip;
}

Future<void> _showEditor(
    BuildContext context, WidgetRef ref, KanbanTemplate? existing,
    {bool clone = false}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _TemplateEditorDialog(existing: existing, clone: clone),
  );
}

class _TemplateEditorDialog extends ConsumerStatefulWidget {
  const _TemplateEditorDialog({this.existing, this.clone = false});
  final KanbanTemplate? existing;
  final bool clone;

  @override
  ConsumerState<_TemplateEditorDialog> createState() =>
      _TemplateEditorDialogState();
}

class _TemplateEditorDialogState extends ConsumerState<_TemplateEditorDialog> {
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final List<_EditableColumn> _cols;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(
        text: e == null ? '' : (widget.clone ? '${e.name} copy' : e.name));
    _desc = TextEditingController(text: e?.description ?? '');
    _cols = e == null
        ? [
            _EditableColumn('To Do', 'todo', '#64748b', null),
            _EditableColumn('In Progress', 'in_progress', '#3b82f6', null),
            _EditableColumn('Done', 'done', '#22c55e', null),
          ]
        : [
            for (final col in e.columns)
              _EditableColumn(col.title, col.role, col.color, col.wipLimit),
          ];
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final columns = [
      for (final c in _cols)
        if (c.title.trim().isNotEmpty)
          KanbanTemplateColumn(c.title.trim(), c.role, c.color, c.wip),
    ];
    if (_name.text.trim().isEmpty || columns.isEmpty) {
      messenger.showSnackBar(SnackBar(
          content: Text(
              context.tr('A name and at least one column are required'))));
      return;
    }
    try {
      await ref
          .read(kanbanApiProvider)
          .saveTemplate(_name.text.trim(), _desc.text.trim(), columns);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(L10n.global.tArgs('Save failed: {e}', {'e': e}))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = widget.existing == null || widget.clone
        ? context.tr('New template')
        : context.tr('Edit template');
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(title),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(
                  labelText: context.tr('Name'),
                  hintText: context.tr('e.g. Marketing sprint')),
            ),
            const SizedBox(height: AppTokens.s8),
            TextField(
              controller: _desc,
              decoration:
                  InputDecoration(labelText: context.tr('Description')),
            ),
            const SizedBox(height: AppTokens.s16),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(context.tr('COLUMNS'),
                  style: TextStyle(
                      color: c.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6)),
            ),
            const SizedBox(height: AppTokens.s8),
            for (int i = 0; i < _cols.length; i++) _columnRow(context, i),
            const SizedBox(height: AppTokens.s8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _cols.add(
                    _EditableColumn('New column', 'custom', '#94a3b8', null))),
                icon: const Icon(Icons.add, size: 16),
                label: Text(context.tr('Add column')),
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel'))),
        FilledButton(onPressed: _save, child: Text(context.tr('Save'))),
      ],
    );
  }

  Widget _columnRow(BuildContext context, int i) {
    final col = _cols[i];
    final color = _parseColor(col.color) ?? context.colors.textMuted;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Row(children: [
        Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: AppTokens.s8),
        Expanded(
          flex: 3,
          child: TextField(
            controller: TextEditingController(text: col.title)
              ..selection =
                  TextSelection.collapsed(offset: col.title.length),
            decoration: InputDecoration(
                isDense: true, hintText: context.tr('Title')),
            onChanged: (v) => col.title = v,
          ),
        ),
        const SizedBox(width: AppTokens.s8),
        Expanded(
          flex: 2,
          child: DropdownButton<String>(
            value: _roles.contains(col.role) ? col.role : 'custom',
            isExpanded: true,
            items: [
              for (final r in _roles)
                DropdownMenuItem(value: r, child: Text(r)),
            ],
            onChanged: (v) => setState(() => col.role = v ?? 'custom'),
          ),
        ),
        const SizedBox(width: AppTokens.s8),
        SizedBox(
          width: 56,
          child: TextField(
            controller: TextEditingController(text: col.wip?.toString() ?? '')
              ..selection = TextSelection.collapsed(
                  offset: (col.wip?.toString() ?? '').length),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(isDense: true, hintText: 'WIP'),
            onChanged: (v) => col.wip = int.tryParse(v.trim()),
          ),
        ),
        IconButton(
          tooltip: context.tr('Remove'),
          iconSize: 16,
          onPressed: _cols.length <= 1
              ? null
              : () => setState(() => _cols.removeAt(i)),
          icon: const Icon(Icons.close),
        ),
      ]),
    );
  }
}
