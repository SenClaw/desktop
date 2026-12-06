import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/i18n/l10n.dart';
import 'app_health_gate.dart';
import '../../core/transport/connection.dart';
import '../../models/space_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/note_body.dart';
import '../../widgets/embedded_web.dart';
import '../../widgets/schedule_editor.dart';
import '../../widgets/section_scaffold.dart';
import 'app_install_dialog.dart';
import 'app_search.dart';
import 'event_link.dart';
import 'note_inline_editor.dart';
import 'note_tags.dart';
import 'space_providers.dart';

/// The host theme as the Space-app bridge string ('dark' | 'light'). Passed to
/// [embeddedWebView], which delivers it to the app via postMessage (the app's
/// URL stays stable, so a theme switch doesn't reload the frame).
String _embedTheme(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';

/// Top-level Notes screen (was the Space → Notes tab). Rail item `/notes`.
class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      SectionScaffold(title: context.tr('Notes'), body: const _NotesTab());
}

/// Top-level Calendar screen (was the Space → Calendar tab). Rail item
/// `/calendar`.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      SectionScaffold(title: context.tr('Calendar'), body: const _CalendarTab());
}

/// Schedules manager, surfaced as a Plugins section (was the Space →
/// Schedules tab). Cowork moved to Plugins too, so Space no longer exists.
class SchedulesPanel extends StatelessWidget {
  const SchedulesPanel({super.key});

  @override
  Widget build(BuildContext context) => SectionScaffold(
      title: context.tr('Schedules'), body: const _SchedulesTab());
}

// ── Notes ─────────────────────────────────────────────────────────────────
class _NotesTab extends ConsumerStatefulWidget {
  const _NotesTab();
  @override
  ConsumerState<_NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends ConsumerState<_NotesTab> {
  String? _selectedId;
  String _query = '';
  String? _tagFilter;

  bool _matches(SpaceNote n) {
    if (_tagFilter != null && !n.tags.contains(_tagFilter)) return false;
    if (_query.isEmpty) return true;
    return n.title.toLowerCase().contains(_query) ||
        n.body.toLowerCase().contains(_query) ||
        n.tags.any((t) => t.toLowerCase().contains(_query));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final notesAsync = ref.watch(notesProvider);
    final allNotes = notesAsync.valueOrNull ?? const <SpaceNote>[];

    return Row(
      children: [
        SizedBox(
          width: 320,
          child: Container(
            color: c.sidebar,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppTokens.s12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          decoration: InputDecoration(
                            hintText: context.tr('Search notes…'),
                            prefixIcon: const Icon(Icons.search, size: 16),
                          ),
                          onChanged: (v) => setState(() => _query = v.toLowerCase()),
                        ),
                      ),
                      const SizedBox(width: AppTokens.s8),
                      IconButton.filled(
                        tooltip: context.tr('New note'),
                        icon: const Icon(Icons.add, size: 18),
                        onPressed: () => _editNote(context, ref, null),
                      ),
                    ],
                  ),
                ),
                _tagFilterBar(allNotes),
                Expanded(
                  child: notesAsync.when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (notes) {
                      final filtered = notes.where(_matches).toList()
                        ..sort((a, b) =>
                            (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0));
                      if (filtered.isEmpty) {
                        return Center(
                          child: Text(
                              _tagFilter != null
                                  ? context.trArgs('No notes tagged #{tag}',
                                      {'tag': _tagFilter})
                                  : context.tr('No notes'),
                              style: TextStyle(color: c.textMuted)),
                        );
                      }
                      return ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final n = filtered[i];
                          final sel = n.id == _selectedId;
                          return _NoteListItem(
                            note: n,
                            selected: sel,
                            onTap: () => setState(() => _selectedId = n.id),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(width: 1, color: c.border),
        Expanded(
          child: notesAsync.maybeWhen(
            data: (notes) {
              final note = notes.where((n) => n.id == _selectedId).firstOrNull;
              if (note == null) {
                return Center(
                  child: Text(context.tr('Select a note'),
                      style: TextStyle(color: c.textMuted)),
                );
              }
              return _NoteView(
                note: note,
                onPin: () =>
                    ref.read(spaceApiProvider).setPinned(note.id, !note.pinned),
                onDelete: () async {
                  await ref.read(spaceApiProvider).deleteNote(note.id);
                  setState(() => _selectedId = null);
                },
                onSave: (title, body, tags) => ref
                    .read(spaceApiProvider)
                    .updateNote(note.id, title, body, tags),
                onTagTap: (t) => setState(
                    () => _tagFilter = _tagFilter == t ? null : t),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  /// Horizontal, scrollable "All / #tag" chips derived from every note's tags.
  /// Clicking one filters the list; clicking the active one clears it.
  Widget _tagFilterBar(List<SpaceNote> notes) {
    final tags = <String>{};
    for (final n in notes) {
      tags.addAll(n.tags);
    }
    if (tags.isEmpty) return const SizedBox.shrink();
    final sorted = tags.toList()..sort();
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
            AppTokens.s12, 0, AppTokens.s12, AppTokens.s4),
        children: [
          _FilterChip(
              label: context.tr('All'),
              active: _tagFilter == null,
              onTap: () => setState(() => _tagFilter = null)),
          for (final t in sorted) ...[
            const SizedBox(width: 6),
            _FilterChip(
                label: '#$t',
                active: _tagFilter == t,
                onTap: () =>
                    setState(() => _tagFilter = _tagFilter == t ? null : t)),
          ],
        ],
      ),
    );
  }

  Future<void> _editNote(BuildContext context, WidgetRef ref, SpaceNote? note) =>
      showDialog(context: context, builder: (_) => _NoteEditor(note: note));
}

/// One row of the notes list: bold title, one-line muted snippet, and a
/// "date · #tags" meta line (tags in the accent colour).
class _NoteListItem extends StatelessWidget {
  const _NoteListItem(
      {required this.note, required this.selected, required this.onTap});
  final SpaceNote note;
  final bool selected;
  final VoidCallback onTap;

  /// First non-empty body line with the common Markdown markers stripped.
  static String _snippet(String body) {
    for (final raw in body.split('\n')) {
      final line = raw
          .replaceAll(RegExp(r'^\s*(#{1,6}\s+|[-*+]\s+(\[[ xX]\]\s+)?|>\s+|\d+\.\s+)'), '')
          .replaceAll(RegExp(r'[*_`]'), '')
          .trim();
      if (line.isNotEmpty) return line;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final snippet = _snippet(note.body);
    final ts = note.updatedAt > 0 ? note.updatedAt : note.createdAt;
    final date = ts > 0
        ? DateFormat('d MMM')
            .format(DateTime.fromMillisecondsSinceEpoch(ts))
        : '';
    final tags = note.tags.map((t) => '#$t').join(' ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.rMd),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s12, vertical: AppTokens.s12),
        margin: const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: 2),
        decoration: BoxDecoration(
          color: selected ? c.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          border: Border.all(color: selected ? c.accent : Colors.transparent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (note.pinned)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(Icons.push_pin, size: 12, color: c.accent),
                  ),
                Expanded(
                  child: Text(
                      note.title.isEmpty ? context.tr('(untitled)') : note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      )),
                ),
              ],
            ),
            if (snippet.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(snippet,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12.5)),
              ),
            if (date.isNotEmpty || tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: date),
                    if (date.isNotEmpty && tags.isNotEmpty)
                      const TextSpan(text: ' · '),
                    TextSpan(text: tags, style: TextStyle(color: c.accent)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textMuted, fontSize: 11.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NoteView extends StatelessWidget {
  const _NoteView(
      {required this.note,
      required this.onPin,
      required this.onDelete,
      required this.onSave,
      this.onTagTap});
  final SpaceNote note;
  final VoidCallback onPin;
  final VoidCallback onDelete;

  /// Debounced autosave from the inline editor: `(title, bodyMarkdown, tags)`.
  final void Function(String title, String body, List<String> tags) onSave;

  /// Tapping one of the note's tag chips (filters the list by that tag).
  final ValueChanged<String>? onTagTap;

  @override
  Widget build(BuildContext context) {
    // Pin/delete live inside the editor's toolbar row — no separate action
    // bar, the editor owns the whole pane. Key by note id so switching notes
    // rebuilds the editor state (document + autosave guards) cleanly — edits
    // never bleed across.
    return NoteInlineEditor(
      key: ValueKey(note.id),
      note: note,
      onSave: onSave,
      onTagTap: onTagTap,
      onPin: onPin,
      onDelete: onDelete,
    );
  }
}

class _NoteEditor extends ConsumerStatefulWidget {
  const _NoteEditor({this.note});
  final SpaceNote? note;
  @override
  ConsumerState<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends ConsumerState<_NoteEditor> {
  late final TextEditingController _title =
      TextEditingController(text: widget.note?.title ?? '');
  late final TextEditingController _body =
      TextEditingController(text: widget.note?.body ?? '');
  final TextEditingController _tagInput = TextEditingController();
  late List<String> _tagList = normaliseTags(widget.note?.tags ?? const []);
  bool _preview = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _tagInput.dispose();
    super.dispose();
  }

  /// Commit whatever is typed in the tag input (comma/space separated) as chips.
  void _commitTags() {
    final added = normaliseTags(_tagInput.text.split(RegExp(r'[,\s]+')));
    if (added.isNotEmpty) {
      setState(() => _tagList = normaliseTags([..._tagList, ...added]));
    }
    _tagInput.clear();
  }

  Future<void> _save() async {
    _commitTags(); // fold any half-typed tag into the list first
    // Explicit chips + `#hashtags` written in the body, normalised & deduped.
    final tags = normaliseTags([..._tagList, ...extractBodyTags(_body.text)]);
    final api = ref.read(spaceApiProvider);
    if (widget.note == null) {
      await api.createNote(_title.text, _body.text, tags);
    } else {
      await api.updateNote(widget.note!.id, _title.text, _body.text, tags);
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _setBody(String text, TextSelection selection) {
    _body.value = TextEditingValue(text: text, selection: selection);
    setState(() {}); // keep the live preview / toolbar state in sync
  }

  /// Wrap the current selection (or a `text` placeholder) with [token], e.g.
  /// `**bold**`. Used for bold / italic.
  void _wrap(String token) {
    final text = _body.text;
    final sel = _body.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);
    final inner = selected.isEmpty ? 'text' : selected;
    final next = text.replaceRange(start, end, '$token$inner$token');
    _setBody(
      next,
      TextSelection(
          baseOffset: start + token.length,
          extentOffset: start + token.length + inner.length),
    );
  }

  /// Toggle a line-level [prefix] (`- [ ] `, `- `, `## `) on the caret's line.
  void _linePrefix(String prefix) {
    final text = _body.text;
    final sel = _body.selection;
    final caret = sel.isValid ? sel.start : text.length;
    final lineStart = caret <= 0 ? 0 : text.lastIndexOf('\n', caret - 1) + 1;
    var lineEnd = text.indexOf('\n', lineStart);
    if (lineEnd == -1) lineEnd = text.length;
    final line = text.substring(lineStart, lineEnd);
    final String newLine;
    final int delta;
    if (line.startsWith(prefix)) {
      newLine = line.substring(prefix.length);
      delta = -prefix.length;
    } else {
      newLine = '$prefix$line';
      delta = prefix.length;
    }
    final next = text.replaceRange(lineStart, lineEnd, newLine);
    final newCaret =
        (caret + delta).clamp(lineStart, lineStart + newLine.length);
    _setBody(next, TextSelection.collapsed(offset: newCaret));
  }

  Widget _toolBtn(IconData icon, String tip, VoidCallback onTap) {
    final c = context.colors;
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 500),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.rSm),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 17, color: c.textSecondary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                  widget.note == null
                      ? context.tr('New note')
                      : context.tr('Edit note'),
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTokens.s12),
              TextField(
                  controller: _title,
                  decoration:
                      InputDecoration(hintText: context.tr('Title'))),
              const SizedBox(height: AppTokens.s8),
              Align(
                alignment: Alignment.centerRight,
                child: SegmentedButton<bool>(
                  style:
                      const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [
                    ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.edit_outlined, size: 14),
                        label: Text(context.tr('Edit'))),
                    ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.visibility_outlined, size: 14),
                        label: Text(context.tr('Preview'))),
                  ],
                  selected: {_preview},
                  onSelectionChanged: (s) =>
                      setState(() => _preview = s.first),
                ),
              ),
              const SizedBox(height: AppTokens.s8),
              // Keep-style quick-format toolbar (edit mode only).
              if (!_preview)
                Container(
                  margin: const EdgeInsets.only(bottom: AppTokens.s8),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: c.sidebar,
                    borderRadius: BorderRadius.circular(AppTokens.rSm),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      _toolBtn(Icons.check_box_outlined,
                          context.tr('Checklist item'),
                          () => _linePrefix('- [ ] ')),
                      _toolBtn(Icons.format_list_bulleted,
                          context.tr('Bullet list'), () => _linePrefix('- ')),
                      _toolBtn(Icons.title, context.tr('Heading'),
                          () => _linePrefix('## ')),
                      const SizedBox(width: 2),
                      Container(width: 1, height: 18, color: c.border),
                      const SizedBox(width: 2),
                      _toolBtn(Icons.format_bold, context.tr('Bold'),
                          () => _wrap('**')),
                      _toolBtn(Icons.format_italic, context.tr('Italic'),
                          () => _wrap('_')),
                    ],
                  ),
                ),
              Expanded(
                child: _preview
                    ? Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppTokens.s12),
                        decoration: BoxDecoration(
                          color: c.sidebar,
                          borderRadius: BorderRadius.circular(AppTokens.rMd),
                          border: Border.all(color: c.border),
                        ),
                        child: SingleChildScrollView(
                          child: _body.text.trim().isEmpty
                              ? Text(context.tr('(empty)'),
                                  style: TextStyle(
                                      color: c.textMuted,
                                      fontStyle: FontStyle.italic))
                              // Interactive preview: ticking a box here edits
                              // the body being saved.
                              : NoteBody(
                                  _body.text,
                                  style: TextStyle(
                                      color: c.textPrimary, height: 1.5),
                                  onChanged: (nb) => _setBody(nb,
                                      TextSelection.collapsed(offset: nb.length)),
                                ),
                        ),
                      )
                    : TextField(
                        controller: _body,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        decoration: InputDecoration(
                            hintText: context.tr(
                                'Body — Markdown, or “- [ ] task” for a checklist…')),
                      ),
              ),
              const SizedBox(height: AppTokens.s8),
              _TagEditor(
                tags: _tagList,
                controller: _tagInput,
                onSubmit: _commitTags,
                onRemove: (t) =>
                    setState(() => _tagList = _tagList.where((x) => x != t).toList()),
              ),
              const SizedBox(height: 4),
              Text(context.tr('#hashtags in the body become labels on save.'),
                  style: TextStyle(color: c.textMuted, fontSize: 11)),
              const SizedBox(height: AppTokens.s16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(context.tr('Cancel'))),
                  const SizedBox(width: AppTokens.s8),
                  FilledButton(
                      onPressed: _save, child: Text(context.tr('Save'))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A selectable pill in the sidebar tag-filter bar.
class _FilterChip extends StatelessWidget {
  const _FilterChip(
      {required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.rFull),
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.s12, vertical: 5),
          decoration: BoxDecoration(
            color: active ? c.accent : c.surfaceAlt,
            borderRadius: BorderRadius.circular(AppTokens.rFull),
            border: Border.all(color: active ? c.accent : c.border),
          ),
          child: Text(label,
              style: TextStyle(
                color: active ? Colors.white : c.textSecondary,
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              )),
        ),
      ),
    );
  }
}

/// Keep-style tag editor: existing tags as removable chips + an inline field
/// that commits on Enter (or comma / space). Sits in the note editor dialog.
class _TagEditor extends StatelessWidget {
  const _TagEditor(
      {required this.tags,
      required this.controller,
      required this.onSubmit,
      required this.onRemove});
  final List<String> tags;
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border.all(color: c.border),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.label_outline, size: 16, color: c.textMuted),
          for (final t in tags)
            Container(
              padding: const EdgeInsets.only(left: AppTokens.s8, right: 2),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(AppTokens.rFull),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('#$t',
                      style: TextStyle(
                          color: c.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                  InkWell(
                    onTap: () => onRemove(t),
                    borderRadius: BorderRadius.circular(AppTokens.rFull),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Icons.close, size: 13, color: c.accent),
                    ),
                  ),
                ],
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 90, maxWidth: 160),
            child: TextField(
              controller: controller,
              style: TextStyle(color: c.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: tags.isEmpty
                    ? context.tr('Add label…')
                    : context.tr('Add…'),
                hintStyle: TextStyle(color: c.textMuted, fontSize: 13),
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (v) {
                // Commit as soon as a separator is typed (Keep behaviour).
                if (v.endsWith(',') || v.endsWith(' ')) onSubmit();
              },
              onSubmitted: (_) => onSubmit(),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Calendar ────────────────────────────────────────────────────────────
class _CalendarTab extends ConsumerStatefulWidget {
  const _CalendarTab();
  @override
  ConsumerState<_CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends ConsumerState<_CalendarTab> {
  bool _monthView = true;
  String _query = '';
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = _dateOnly(DateTime.now());

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _matches(SpaceEvent e) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return e.title.toLowerCase().contains(q) ||
        (e.description ?? '').toLowerCase().contains(q) ||
        (e.location ?? '').toLowerCase().contains(q);
  }

  void _goToday() => setState(() {
        final now = DateTime.now();
        _month = DateTime(now.year, now.month);
        _selected = _dateOnly(now);
      });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final events = ref.watch(eventsProvider);
    final fmt = DateFormat('EEE d MMM · HH:mm');
    // Searching forces the list view (the grid can't show match context well).
    final searching = _query.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s16, AppTokens.s12, AppTokens.s16, 0),
          child: Row(
            children: [
              if (_monthView && !searching) ...[
                IconButton(
                  tooltip: context.tr('Previous month'),
                  icon: const Icon(Icons.chevron_left, size: 20),
                  onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1)),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 130),
                  child: Text(DateFormat('MMMM yyyy').format(_month),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: context.tr('Next month'),
                  icon: const Icon(Icons.chevron_right, size: 20),
                  onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1)),
                ),
                OutlinedButton(
                  onPressed: _goToday,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.textSecondary,
                    side: BorderSide(color: c.border),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.rLg)),
                  ),
                  child: Text(context.tr('Today')),
                ),
              ],
              const SizedBox(width: AppTokens.s8),
              // Search events.
              SizedBox(
                width: 220,
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: context.tr('Search events…'),
                    prefixIcon: const Icon(Icons.search, size: 16),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 14),
                            onPressed: () => setState(() => _query = ''),
                          ),
                  ),
                ),
              ),
              const Spacer(),
              SegmentedButton<bool>(
                style:
                    const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(
                      value: true, icon: Icon(Icons.grid_view, size: 16)),
                  ButtonSegment(
                      value: false, icon: Icon(Icons.view_list, size: 16)),
                ],
                selected: {_monthView},
                onSelectionChanged: (s) =>
                    setState(() => _monthView = s.first),
              ),
              const SizedBox(width: AppTokens.s8),
              IconButton(
                tooltip: context.tr('Reload events'),
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: () => ref.invalidate(eventsProvider),
              ),
              const SizedBox(width: AppTokens.s8),
              FilledButton.icon(
                onPressed: () => showDialog(
                    context: context,
                    builder: (_) => _EventEditor(
                        initialDay: _monthView && !searching ? _selected : null)),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(context.tr('New event')),
                style: FilledButton.styleFrom(
                  backgroundColor: context.colors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.s16, vertical: AppTokens.s12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.rXl)),
                  textStyle: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: events.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (list) {
              final filtered = list.where(_matches).toList();
              if (_monthView && !searching) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _MonthGrid(
                        month: _month,
                        events: filtered,
                        selected: _selected,
                        onSelect: (d) => setState(() => _selected = d),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          0, AppTokens.s16, AppTokens.s16, AppTokens.s16),
                      child: SizedBox(
                        width: 320,
                        child: _DayPanel(day: _selected, events: filtered),
                      ),
                    ),
                  ],
                );
              }
              if (filtered.isEmpty) {
                return Center(
                  child: Text(
                      searching
                          ? context.tr('No matching events')
                          : context.tr('No upcoming events'),
                      style: TextStyle(color: c.textMuted)),
                );
              }
              final sorted = [...filtered]
                ..sort((a, b) => a.startAt.compareTo(b.startAt));
              return ListView.builder(
                padding: const EdgeInsets.all(AppTokens.s16),
                itemCount: sorted.length,
                itemBuilder: (_, i) {
                  final e = sorted[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: AppTokens.s8),
                    padding: const EdgeInsets.all(AppTokens.s12),
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border.all(color: c.border),
                      borderRadius: BorderRadius.circular(AppTokens.rMd),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.event, size: 16, color: c.accent),
                        const SizedBox(width: AppTokens.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.title,
                                  style: TextStyle(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w600)),
                              Text(
                                  e.allDay
                                      ? context.tr('All day')
                                      : fmt.format(e.start),
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 12)),
                            ],
                          ),
                        ),
                        // An event that points at a Space-App screen (today's
                        // lesson, a board, a report) opens it directly.
                        if (isInternalAppLink(e.link))
                          IconButton(
                            tooltip: context.trArgs('Open {target}', {
                              'target': e.linkAppId ?? context.tr('content')
                            }),
                            icon: Icon(Icons.open_in_new,
                                size: 16, color: c.accent),
                            onPressed: () async {
                              final err =
                                  await openEventLink(context, ref, e.link);
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(err)));
                              }
                            },
                          ),
                        IconButton(
                          tooltip: context.tr('Edit'),
                          icon: Icon(Icons.edit_outlined,
                              size: 16, color: c.textSecondary),
                          onPressed: () => showDialog(
                              context: context,
                              builder: (_) => _EventEditor(existing: e)),
                        ),
                        IconButton(
                          tooltip: context.tr('Delete'),
                          icon: const Icon(Icons.delete_outline,
                              size: 16, color: AppTokens.danger),
                          onPressed: () =>
                              ref.read(spaceApiProvider).deleteEvent(e.id),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Colour of an event chip / bar: events that open a Space-App screen are
/// app-linked, every other event is a plain calendar event.
Color _eventColor(AppColors c, SpaceEvent e) =>
    isInternalAppLink(e.link) ? AppTokens.brandAlt : c.accent;

/// A month calendar grid (6 weeks × 7 days) with event chips per day. Week
/// starts on Sunday to match the web CalendarView. Cells are at least 90px
/// tall; the grid scrolls when the window is shorter than six of them.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid(
      {required this.month,
      required this.events,
      required this.selected,
      required this.onSelect});
  final DateTime month;
  final List<SpaceEvent> events;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  static const int _maxChips = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = DateTime(month.year, month.month);
    // weekday(): Mon=1..Sun=7 → Sunday-first offset.
    final lead = first.weekday % 7;
    final gridStart = first.subtract(Duration(days: lead));
    final today = DateTime.now();

    // Bucket events by yyyy-mm-dd, earliest first.
    final byDay = <String, List<SpaceEvent>>{};
    for (final e in [...events]..sort((a, b) => a.startAt.compareTo(b.startAt))) {
      final d = e.start;
      byDay.putIfAbsent('${d.year}-${d.month}-${d.day}', () => []).add(e);
    }

    const dow = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return Padding(
      padding: const EdgeInsets.all(AppTokens.s16),
      child: Column(
        children: [
          Row(
            children: [
              for (final d in dow)
                Expanded(
                  child: Center(
                    child: Text(context.tr(d),
                        style: TextStyle(
                            color: c.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.s4),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final rowH = (box.maxHeight / 6).clamp(90.0, double.infinity);
              return SingleChildScrollView(
                child: Column(
                  children: [
                    for (var w = 0; w < 6; w++)
                      SizedBox(
                        height: rowH,
                        child: Row(
                          children: [
                            for (var d = 0; d < 7; d++)
                              Expanded(
                                child: _cell(
                                    context,
                                    c,
                                    gridStart.add(Duration(days: w * 7 + d)),
                                    today,
                                    byDay),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, AppColors c, DateTime day, DateTime today,
      Map<String, List<SpaceEvent>> byDay) {
    final inMonth = day.month == month.month;
    final isToday = day.year == today.year &&
        day.month == today.month &&
        day.day == today.day;
    final isSel = day.year == selected.year &&
        day.month == selected.month &&
        day.day == selected.day;
    final dayEvents = byDay['${day.year}-${day.month}-${day.day}'] ?? const [];
    final dim = inMonth ? 1.0 : 0.45;
    return InkWell(
      onTap: () => onSelect(DateTime(day.year, day.month, day.day)),
      borderRadius: BorderRadius.circular(AppTokens.rSm),
      child: Container(
        margin: const EdgeInsets.all(1),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: inMonth ? c.surface : c.surface.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AppTokens.rSm),
          border: Border.all(
              color: isSel ? c.accent : c.border, width: isSel ? 1.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: isToday
                  ? BoxDecoration(color: c.accent, shape: BoxShape.circle)
                  : null,
              child: Text('${day.day}',
                  style: TextStyle(
                      color: isToday
                          ? Colors.white
                          : (inMonth ? c.textSecondary : c.textMuted),
                      fontSize: 11.5,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w500)),
            ),
            const SizedBox(height: 2),
            for (final e in dayEvents.take(_maxChips))
              Opacity(
                opacity: dim,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 2),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: _eventColor(c, e).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: _eventColor(c, e),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500)),
                ),
              ),
            if (dayEvents.length > _maxChips)
              Text('+${dayEvents.length - _maxChips}',
                  style: TextStyle(color: c.textMuted, fontSize: 10)),
          ],
        ),
      ),
    );
  }
}

/// Right-hand card of the calendar: the selected day's events with a coloured
/// bar, time, title and the per-item open / edit / delete actions.
class _DayPanel extends ConsumerWidget {
  const _DayPanel({required this.day, required this.events});
  final DateTime day;
  final List<SpaceEvent> events;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final items = events
        .where((e) =>
            e.start.year == day.year &&
            e.start.month == day.month &&
            e.start.day == day.day)
        .toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    final fmt = DateFormat('HH:mm');
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTokens.s16, AppTokens.s12, AppTokens.s8, AppTokens.s8),
            child: Row(children: [
              Expanded(
                child: Text(DateFormat('EEE, d MMM yyyy').format(day),
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: context.tr('New event'),
                icon: const Icon(Icons.add, size: 18),
                onPressed: () => showDialog(
                    context: context,
                    builder: (_) => _EventEditor(initialDay: day)),
              ),
            ]),
          ),
          Divider(height: 1, color: c.border),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(context.tr('No events on this day.'),
                        style: TextStyle(color: c.textMuted)))
                : ListView(
                    padding: const EdgeInsets.all(AppTokens.s12),
                    children: [
                      for (final e in items)
                        Container(
                          margin: const EdgeInsets.only(bottom: AppTokens.s8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.s8, vertical: AppTokens.s8),
                          decoration: BoxDecoration(
                            color: c.surfaceAlt,
                            borderRadius: BorderRadius.circular(AppTokens.rMd),
                          ),
                          child: IntrinsicHeight(
                            child: Row(children: [
                              Container(
                                  width: 3,
                                  decoration: BoxDecoration(
                                      color: _eventColor(c, e),
                                      borderRadius: BorderRadius.circular(2))),
                              const SizedBox(width: AppTokens.s8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        e.allDay
                                            ? context.tr('All day')
                                            : '${fmt.format(e.start)} – ${fmt.format(DateTime.fromMillisecondsSinceEpoch(e.endAt))}',
                                        style: TextStyle(
                                            color: c.textMuted, fontSize: 11.5)),
                                    Text(e.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: c.textPrimary,
                                            fontWeight: FontWeight.w600)),
                                    if (e.location != null &&
                                        e.location!.isNotEmpty)
                                      Text(e.location!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: c.textMuted,
                                              fontSize: 11.5)),
                                  ],
                                ),
                              ),
                              if (isInternalAppLink(e.link))
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: context.trArgs('Open {target}', {
                                    'target':
                                        e.linkAppId ?? context.tr('content')
                                  }),
                                  icon: Icon(Icons.open_in_new,
                                      size: 16, color: c.accent),
                                  onPressed: () async {
                                    final err = await openEventLink(
                                        context, ref, e.link);
                                    if (err != null && context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(err)));
                                    }
                                  },
                                ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: context.tr('Edit'),
                                icon: Icon(Icons.edit_outlined,
                                    size: 16, color: c.textSecondary),
                                onPressed: () => showDialog(
                                    context: context,
                                    builder: (_) => _EventEditor(existing: e)),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: context.tr('Delete'),
                                icon: const Icon(Icons.delete_outline,
                                    size: 16, color: AppTokens.danger),
                                onPressed: () => ref
                                    .read(spaceApiProvider)
                                    .deleteEvent(e.id),
                              ),
                            ]),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Tapping a day in the month grid opens this — the events on that day with
/// edit / delete, plus a "New event" shortcut. Stays live off [eventsProvider].
class _DayEventsDialog extends ConsumerWidget {
  const _DayEventsDialog({required this.day});
  final DateTime day;

  bool _sameDay(DateTime a) =>
      a.year == day.year && a.month == day.month && a.day == day.day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final all = ref.watch(eventsProvider).valueOrNull ?? const [];
    final events = all.where((e) => _sameDay(e.start)).toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    final fmt = DateFormat('HH:mm');
    return AlertDialog(
      backgroundColor: c.surface,
      title: Row(children: [
        Expanded(
          child: Text(DateFormat('EEE, d MMM yyyy').format(day),
              style: const TextStyle(fontSize: 16)),
        ),
        IconButton(
          tooltip: context.tr('New event'),
          icon: const Icon(Icons.add, size: 18),
          onPressed: () => showDialog(
              context: context,
              builder: (_) => _EventEditor(initialDay: day)),
        ),
      ]),
      content: SizedBox(
        width: 380,
        child: events.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: AppTokens.s16),
                child: Text(context.tr('No events on this day.'),
                    style: TextStyle(color: c.textMuted)),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final e in events)
                    Container(
                      margin: const EdgeInsets.only(bottom: AppTokens.s8),
                      padding: const EdgeInsets.all(AppTokens.s12),
                      decoration: BoxDecoration(
                        border: Border.all(color: c.border),
                        borderRadius: BorderRadius.circular(AppTokens.rMd),
                      ),
                      child: Row(children: [
                        Container(
                            width: 4,
                            height: 36,
                            decoration: BoxDecoration(
                                color: c.accent,
                                borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: AppTokens.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w600)),
                              Text(
                                  e.allDay
                                      ? context.tr('All day')
                                      : '${fmt.format(e.start)} – ${fmt.format(DateTime.fromMillisecondsSinceEpoch(e.endAt))}',
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 12)),
                              if (e.location != null &&
                                  e.location!.isNotEmpty)
                                Text(e.location!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: c.textMuted, fontSize: 12)),
                            ],
                          ),
                        ),
                        // An event that points at a Space-App screen (today's
                        // lesson, a board, a report) opens it directly.
                        if (isInternalAppLink(e.link))
                          IconButton(
                            tooltip: context.trArgs('Open {target}', {
                              'target': e.linkAppId ?? context.tr('content')
                            }),
                            icon: Icon(Icons.open_in_new,
                                size: 16, color: c.accent),
                            onPressed: () async {
                              final err =
                                  await openEventLink(context, ref, e.link);
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(err)));
                              }
                            },
                          ),
                        IconButton(
                          tooltip: context.tr('Edit'),
                          icon: Icon(Icons.edit_outlined,
                              size: 16, color: c.textSecondary),
                          onPressed: () => showDialog(
                              context: context,
                              builder: (_) => _EventEditor(existing: e)),
                        ),
                        IconButton(
                          tooltip: context.tr('Delete'),
                          icon: const Icon(Icons.delete_outline,
                              size: 16, color: AppTokens.danger),
                          onPressed: () =>
                              ref.read(spaceApiProvider).deleteEvent(e.id),
                        ),
                      ]),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('Close'))),
      ],
    );
  }
}

/// Public entry to the new-event editor (used by the Dashboard's events panel).
Future<void> showCreateEventDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _EventEditor());

/// Public entry to a day's events (used by the Dashboard mini-calendar).
Future<void> showDayEventsDialog(BuildContext context, DateTime day) =>
    showDialog(context: context, builder: (_) => _DayEventsDialog(day: day));

/// Public entry to the new-note editor (used by the Dashboard quick actions).
Future<void> showCreateNoteDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _NoteEditor());

class _EventEditor extends ConsumerStatefulWidget {
  const _EventEditor({this.existing, this.initialDay});
  /// When set, the dialog edits this event (PUT) instead of creating one.
  final SpaceEvent? existing;
  /// When creating, pre-seed the date to this day (from the calendar grid).
  final DateTime? initialDay;
  @override
  ConsumerState<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends ConsumerState<_EventEditor> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();
  late DateTime _start;
  late DateTime _end;
  bool _allDay = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _title.text = e.title;
      _description.text = e.description ?? '';
      _location.text = e.location ?? '';
      _allDay = e.allDay;
      _start = DateTime.fromMillisecondsSinceEpoch(e.startAt);
      _end = e.endAt > e.startAt
          ? DateTime.fromMillisecondsSinceEpoch(e.endAt)
          : _start.add(const Duration(hours: 1));
    } else if (widget.initialDay != null) {
      // Creating for a specific calendar day → default 09:00–10:00 that day.
      final d = widget.initialDay!;
      _start = DateTime(d.year, d.month, d.day, 9);
      _end = _start.add(const Duration(hours: 1));
    } else {
      final now = DateTime.now();
      // Default to the next full hour, 1-hour duration.
      final base = DateTime(now.year, now.month, now.day, now.hour + 1);
      _start = base;
      _end = base.add(const Duration(hours: 1));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return null;
    if (_allDay) return DateTime(d.year, d.month, d.day);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    return DateTime(d.year, d.month, d.day, t?.hour ?? initial.hour,
        t?.minute ?? initial.minute);
  }

  Future<void> _editStart() async {
    final picked = await _pick(_start);
    if (picked == null) return;
    setState(() {
      final dur = _end.difference(_start);
      _start = picked;
      // Keep the original duration; never let end fall before start.
      _end = _start.add(dur.isNegative ? const Duration(hours: 1) : dur);
    });
  }

  Future<void> _editEnd() async {
    final picked = await _pick(_end);
    if (picked == null) return;
    setState(() => _end =
        picked.isBefore(_start) ? _start.add(const Duration(hours: 1)) : picked);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final start =
        _allDay ? DateTime(_start.year, _start.month, _start.day) : _start;
    final end = _allDay
        ? DateTime(_end.year, _end.month, _end.day).add(const Duration(days: 1))
        : _end;
    try {
      final api = ref.read(spaceApiProvider);
      final desc =
          _description.text.trim().isEmpty ? null : _description.text.trim();
      final loc = _location.text.trim().isEmpty ? null : _location.text.trim();
      if (widget.existing != null) {
        await api.updateEvent(
          id: widget.existing!.id,
          title: _title.text.trim(),
          startAt: start.millisecondsSinceEpoch,
          endAt: end.millisecondsSinceEpoch,
          allDay: _allDay,
          description: desc,
          location: loc,
        );
      } else {
        await api.createEvent(
          title: _title.text.trim(),
          startAt: start.millisecondsSinceEpoch,
          endAt: end.millisecondsSinceEpoch,
          allDay: _allDay,
          description: desc,
          location: loc,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.trArgs('Failed: {e}', {'e': e}))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final df = _allDay
        ? DateFormat('EEE d MMM yyyy')
        : DateFormat('EEE d MMM yyyy · HH:mm');
    final canSave = _title.text.trim().isNotEmpty && !_saving;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.rXl)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppTokens.rMd),
                    ),
                    child: Icon(Icons.event, color: c.accent, size: 20),
                  ),
                  const SizedBox(width: AppTokens.s12),
                  Text(
                      widget.existing == null
                          ? context.tr('New event')
                          : context.tr('Edit event'),
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: AppTokens.s20),
              TextField(
                controller: _title,
                autofocus: true,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: context.tr('Title'),
                  hintText: context.tr('What is it?'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              TextField(
                controller: _description,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: context.tr('Description'),
                  hintText: context.tr('Optional notes…'),
                  border: const OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              TextField(
                controller: _location,
                decoration: InputDecoration(
                  labelText: context.tr('Location'),
                  hintText: context.tr('Optional'),
                  prefixIcon: const Icon(Icons.place_outlined, size: 18),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppTokens.s16),
              // All-day toggle.
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s12, vertical: AppTokens.s4),
                decoration: BoxDecoration(
                  color: c.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppTokens.rMd),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.today_outlined, size: 16, color: c.textSecondary),
                    const SizedBox(width: AppTokens.s8),
                    Text(context.tr('All day'),
                        style: TextStyle(color: c.textPrimary, fontSize: 13)),
                    const Spacer(),
                    Switch(
                      value: _allDay,
                      onChanged: (v) => setState(() => _allDay = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              _DateField(
                  label: context.tr('Starts'),
                  value: df.format(_start),
                  onTap: _editStart),
              const SizedBox(height: AppTokens.s8),
              _DateField(
                  label: context.tr('Ends'),
                  value: df.format(_end),
                  onTap: _editEnd),
              const SizedBox(height: AppTokens.s24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(context.tr('Cancel'))),
                  const SizedBox(width: AppTokens.s8),
                  FilledButton.icon(
                    onPressed: canSave ? _save : null,
                    icon: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.check, size: 16),
                    label: Text(context.tr('Create')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tappable date/time row used by the event editor.
class _DateField extends StatelessWidget {
  const _DateField(
      {required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.rMd),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s12, vertical: AppTokens.s12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Text(label,
                  style: TextStyle(color: c.textMuted, fontSize: 13)),
            ),
            Icon(Icons.event, size: 16, color: c.accent),
            const SizedBox(width: AppTokens.s8),
            Expanded(
              child: Text(value,
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500)),
            ),
            Icon(Icons.edit_outlined, size: 14, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

// ── Apps (embedded Space apps) ────────────────────────────────────────────
/// The Apps launcher: a grid of installed apps (home). Tapping one launches it
/// into [RunningAppsLayer], which the shell keeps mounted across navigation so
/// apps keep running in the background (Android task model).
class SpaceAppsScreen extends ConsumerStatefulWidget {
  const SpaceAppsScreen({super.key});

  @override
  ConsumerState<SpaceAppsScreen> createState() => _SpaceAppsScreenState();
}

class _SpaceAppsScreenState extends ConsumerState<SpaceAppsScreen> {
  /// Lọc lưới launcher tại chỗ. Bỏ dấu, nên "kho" ra "Quản lý Kho".
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final apps = ref.watch(spaceAppsProvider);
    final run = ref.watch(runningAppsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s24, AppTokens.s16, AppTokens.s16, AppTokens.s12),
          decoration:
              BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
          child: Row(children: [
            // Inside the Apps hub its header already says Apps.
            if (!HubEmbed.of(context)) ...[
              Text(context.tr('Apps'),
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(width: AppTokens.s12),
            ],
            if (run.running.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s8, vertical: 2),
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(AppTokens.rFull),
                ),
                child: Text(
                    context.trArgs(
                        '{n} running', {'n': run.running.length}),
                    style: TextStyle(color: c.accent, fontSize: 11)),
              ),
            const Spacer(),
            SizedBox(
              width: 220,
              height: AppTokens.controlHeight,
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(color: c.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 16, color: c.textMuted),
                  hintText: context.tr('Search apps…'),
                  hintStyle: TextStyle(color: c.textMuted, fontSize: 13),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTokens.rMd)),
                ),
              ),
            ),
            const SizedBox(width: AppTokens.s8),
            FilledButton.icon(
              onPressed: () => showAppInstallDialog(context),
              icon: const Icon(Icons.add, size: 16),
              label: Text(context.tr('Install app')),
            ),
            const SizedBox(width: AppTokens.s4),
            IconButton(
              tooltip: context.tr('Reload apps'),
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: () => ref.invalidate(spaceAppsProvider),
            ),
          ]),
        ),
        Expanded(
          child: apps.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (all) {
              final installed =
                  all.where((a) => a.showInLauncher).toList(growable: false);
              final list = installed
                  .where((a) =>
                      searchMatches([a.name, a.description, a.id], _query))
                  .toList(growable: false);
              if (installed.isEmpty) {
                return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(context.tr('No apps installed'),
                        style: TextStyle(color: c.textMuted)),
                    const SizedBox(height: AppTokens.s12),
                    FilledButton.icon(
                      onPressed: () => showAppInstallDialog(context),
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(context.tr('Install app')),
                    ),
                  ]),
                );
              }
              if (list.isEmpty) {
                return Center(
                    child: Text(context.tr('No app matches that search'),
                        style: TextStyle(color: c.textMuted)));
              }
              final runningApps =
                  list.where((a) => run.isRunning(a.id)).toList(growable: false);
              final idleApps =
                  list.where((a) => !run.isRunning(a.id)).toList(growable: false);
              return ListView(
                padding: const EdgeInsets.all(AppTokens.s24),
                children: [
                  if (runningApps.isNotEmpty)
                    _AppSection(title: context.tr('Running'), apps: runningApps),
                  if (runningApps.isNotEmpty && idleApps.isNotEmpty)
                    const SizedBox(height: AppTokens.s24),
                  if (idleApps.isNotEmpty)
                    _AppSection(title: context.tr('All'), apps: idleApps),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// A heading plus a wrapped row of launcher tiles.
class _AppSection extends StatelessWidget {
  const _AppSection({required this.title, required this.apps});
  final String title;
  final List<SpaceApp> apps;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                color: c.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: AppTokens.s12),
        Wrap(
          spacing: AppTokens.s16,
          runSpacing: AppTokens.s16,
          children: [
            for (final app in apps)
              SizedBox(
                  key: ValueKey('app-tile-${app.id}'),
                  width: 220,
                  height: 132,
                  child: _AppTile(app: app)),
          ],
        ),
      ],
    );
  }
}

/// One launcher card: icon, name, status line. Running cards get an accent
/// border and an inline terminate button. Right-click (or long-press) opens a
/// context menu: start/stop by state, pin to dashboard, app info & details.
class _AppTile extends ConsumerWidget {
  const _AppTile({required this.app});
  final SpaceApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final ctl = ref.read(runningAppsProvider.notifier);
    final running = ref.watch(runningAppsProvider).isRunning(app.id);
    final pinned = ref.watch(pinnedAppsProvider).contains(app.id);
    final desc = app.description.trim();
    return GestureDetector(
      onSecondaryTapDown: (d) =>
          showAppContextMenu(context, ref, app, d.globalPosition),
      onLongPressStart: (d) =>
          showAppContextMenu(context, ref, app, d.globalPosition),
      child: InkWell(
        onTap: () => ctl.open(app),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: running ? c.accent : c.border),
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.all(AppTokens.s16),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(AppTokens.rLg),
                    ),
                    child: Text(app.icon, style: const TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  Text(app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: AppTokens.s4),
                  Row(children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: running ? AppTokens.success : c.textMuted,
                          shape: BoxShape.circle),
                    ),
                    const SizedBox(width: AppTokens.s6),
                    Text(context.tr(running ? 'running' : 'stopped'),
                        style: TextStyle(
                            color: running ? AppTokens.success : c.textMuted,
                            fontSize: 12)),
                    if (desc.isNotEmpty) ...[
                      const SizedBox(width: AppTokens.s6),
                      Expanded(
                        child: Text(desc,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(color: c.textMuted, fontSize: 12)),
                      ),
                    ],
                  ]),
                ],
              ),
              if (pinned)
                Positioned(
                  top: 0,
                  right: running ? 22 : 0,
                  child: Icon(Icons.push_pin, size: 13, color: c.accent),
                ),
              if (running)
                Positioned(
                  top: 0,
                  right: 0,
                  child: InkWell(
                    onTap: () => ctl.close(app.id),
                    borderRadius: BorderRadius.circular(AppTokens.rFull),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Icons.close, size: 15, color: c.textMuted),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Right-click / long-press menu for a Space app tile. Actions adapt to the
/// app's running state (Start vs. Stop/Restart).
Future<void> showAppContextMenu(
    BuildContext context, WidgetRef ref, SpaceApp app, Offset pos) async {
  final c = context.colors;
  final ctl = ref.read(runningAppsProvider.notifier);
  final running = ref.read(runningAppsProvider).isRunning(app.id);
  final pinned = ref.read(pinnedAppsProvider).contains(app.id);
  final overlay =
      Overlay.of(context).context.findRenderObject() as RenderBox;

  final choice = await showMenu<String>(
    context: context,
    color: c.surface,
    position: RelativeRect.fromRect(
        pos & const Size(40, 40), Offset.zero & overlay.size),
    items: [
      if (running) ...[
        PopupMenuItem(
            value: 'stop',
            child: _MenuRow(Icons.stop_circle_outlined, context.tr('Stop'),
                color: AppTokens.danger)),
        PopupMenuItem(
            value: 'restart',
            child: _MenuRow(Icons.restart_alt, context.tr('Restart'))),
      ] else
        PopupMenuItem(
            value: 'start',
            child: _MenuRow(Icons.play_arrow, context.tr('Start'))),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'pin',
        child: _MenuRow(
            pinned ? Icons.push_pin : Icons.push_pin_outlined,
            pinned
                ? context.tr('Unpin from dashboard')
                : context.tr('Pin to dashboard')),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
          value: 'info',
          child: _MenuRow(Icons.info_outline, context.tr('App info'))),
      PopupMenuItem(
          value: 'details',
          child: _MenuRow(Icons.tune, context.tr('Details'))),
    ],
  );
  if (choice == null || !context.mounted) return;

  switch (choice) {
    case 'start':
      ctl.open(app);
    case 'stop':
      ctl.close(app.id);
    case 'restart':
      await ref
          .read(apiClientProvider)
          .post('/api/space/apps/${app.id}/restart');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context
                .trArgs('Restarting {name}…', {'name': app.name}))));
      }
    case 'pin':
      ref.read(pinnedAppsProvider.notifier).toggle(app.id);
    case 'info':
      showDialog(context: context, builder: (_) => _AppInfoDialog(app: app));
    case 'details':
      showDialog(context: context, builder: (_) => _AppDetailsDialog(app: app));
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, {this.color});
  final IconData icon;
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? c.textPrimary;
    return Row(
      children: [
        Icon(icon, size: 16, color: color ?? c.textSecondary),
        const SizedBox(width: AppTokens.s12),
        Text(label, style: TextStyle(color: fg, fontSize: 13)),
      ],
    );
  }
}

/// Friendly "App info" card — icon, name, description, status.
class _AppInfoDialog extends ConsumerWidget {
  const _AppInfoDialog({required this.app});
  final SpaceApp app;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final running = ref.watch(runningAppsProvider).isRunning(app.id);
    return Dialog(
      backgroundColor: c.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(app.icon, style: const TextStyle(fontSize: 40)),
                  const SizedBox(width: AppTokens.s16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(app.name,
                            style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: AppTokens.s4),
                        Row(children: [
                          _Badge(
                            running
                                ? context.tr('Running')
                                : context.tr('Stopped'),
                            running ? AppTokens.success : c.textMuted,
                          ),
                          const SizedBox(width: AppTokens.s8),
                          _Badge(
                            app.enabled
                                ? context.tr('Enabled')
                                : context.tr('Disabled'),
                            app.enabled ? AppTokens.brand : AppTokens.danger,
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.s16),
              Text(
                app.description.isEmpty
                    ? context.tr('No description provided.')
                    : app.description,
                style: TextStyle(color: c.textSecondary, height: 1.5),
              ),
              const SizedBox(height: AppTokens.s20),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(context.tr('Close'))),
                    const SizedBox(width: AppTokens.s8),
                    FilledButton.icon(
                      onPressed: () {
                        ref.read(runningAppsProvider.notifier).open(app);
                        Navigator.of(context).pop();
                      },
                      icon: Icon(running ? Icons.open_in_full : Icons.play_arrow,
                          size: 16),
                      label: Text(
                          running ? context.tr('Open') : context.tr('Start')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Technical "Details" dialog — id, URL, integration state.
class _AppDetailsDialog extends ConsumerWidget {
  const _AppDetailsDialog({required this.app});
  final SpaceApp app;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final running = ref.watch(runningAppsProvider).isRunning(app.id);
    return Dialog(
      backgroundColor: c.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.trArgs('{name} · details', {'name': app.name}),
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTokens.s16),
              _DetailRow('ID', app.id),
              if (app.version.isNotEmpty)
                _DetailRow(context.tr('Version'), app.version),
              _DetailRow(
                  context.tr('Status'),
                  running ? context.tr('Running') : context.tr('Stopped')),
              _DetailRow(context.tr('Enabled'),
                  app.enabled ? context.tr('Yes') : context.tr('No')),
              _DetailRow('URL', app.url),
              if (app.permissions.isNotEmpty) ...[
                const SizedBox(height: AppTokens.s12),
                Text(context.tr('PERMISSIONS'),
                    style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5)),
                const SizedBox(height: AppTokens.s6),
                Wrap(spacing: AppTokens.s6, runSpacing: AppTokens.s6, children: [
                  for (final p in app.permissions) _AppTag(p),
                ]),
              ],
              if (app.mcpServers.isNotEmpty) ...[
                const SizedBox(height: AppTokens.s12),
                Text(context.tr('MCP SERVERS'),
                    style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5)),
                const SizedBox(height: AppTokens.s6),
                Wrap(spacing: AppTokens.s6, runSpacing: AppTokens.s6, children: [
                  for (final s in app.mcpServers) _AppTag(s),
                ]),
              ],
              const SizedBox(height: AppTokens.s20),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.tr('Close'))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small pill for a permission / MCP-server name in the app details dialog.
class _AppTag extends StatelessWidget {
  const _AppTag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: 3),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTokens.rFull),
        border: Border.all(color: c.border),
      ),
      child: Text(text,
          style: TextStyle(
              color: c.textSecondary,
              fontSize: 11,
              fontFamily: AppTokens.fontMono)),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label,
                style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
          Expanded(
            child: SelectableText(value,
                style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13,
                    fontFamily: AppTokens.fontMono)),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppTokens.rFull),
      ),
      child: Text(text,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

/// The persistent layer of running apps, mounted by the shell. An
/// [IndexedStack] keeps every running app's web view alive; the shell makes
/// this visible only on /apps when an app is active, so apps keep running in
/// the background while the user is elsewhere.
class RunningAppsLayer extends ConsumerWidget {
  const RunningAppsLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(runningAppsProvider);
    if (run.running.isEmpty) return const SizedBox.shrink();
    final idx = run.activeId == null
        ? 0
        : run.running.indexWhere((a) => a.id == run.activeId);
    return IndexedStack(
      index: idx < 0 ? 0 : idx,
      children: [for (final a in run.running) _RunningAppView(app: a)],
    );
  }
}

class _RunningAppView extends ConsumerWidget {
  const _RunningAppView({required this.app});
  final SpaceApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final ctl = ref.read(runningAppsProvider.notifier);
    return Container(
      color: c.bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.s12, vertical: AppTokens.s6),
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border))),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.tr('Back to apps (keep running)'),
                  icon: const Icon(Icons.grid_view_outlined, size: 18),
                  onPressed: ctl.background,
                ),
                const SizedBox(width: AppTokens.s4),
                Text(app.name,
                    style: TextStyle(
                        color: c.textPrimary, fontWeight: FontWeight.w600)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    await ref
                        .read(apiClientProvider)
                        .post('/api/space/apps/${app.id}/restart');
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(context.tr('Restarting…'))));
                    }
                  },
                  icon: const Icon(Icons.restart_alt, size: 16),
                  label: Text(context.tr('Restart')),
                ),
                IconButton(
                  tooltip: context.tr('Fullscreen'),
                  icon: const Icon(Icons.fullscreen, size: 18),
                  onPressed: () => showDialog(
                    context: context,
                    barrierColor: Colors.black87,
                    builder: (dctx) => _AppFullscreen(
                        appId: app.id,
                        icon: app.icon,
                        url: app.url,
                        name: app.name,
                        theme: _embedTheme(dctx)),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Run in background'),
                  icon: const Icon(Icons.minimize, size: 18),
                  onPressed: ctl.background,
                ),
                IconButton(
                  tooltip: context.tr('Close app (terminate)'),
                  icon: const Icon(Icons.power_settings_new, size: 18),
                  color: AppTokens.danger,
                  onPressed: () => ctl.close(app.id),
                ),
              ],
            ),
          ),
          Expanded(
            // Never point the web view at an app that is not answering: a
            // server app runs on its own port, so a dead one renders as a
            // blank white rectangle with no error in it.
            child: AppHealthGate(
              appId: app.id,
              appName: app.name,
              appIcon: app.icon,
              builder: (ctx) => embeddedWebView(app.url,
                  title: app.name, theme: _embedTheme(ctx)),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Schedules ───────────────────────────────────────────────────────────
class _SchedulesTab extends ConsumerStatefulWidget {
  const _SchedulesTab();
  @override
  ConsumerState<_SchedulesTab> createState() => _SchedulesTabState();
}

class _SchedulesTabState extends ConsumerState<_SchedulesTab> {
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    // Re-fetch every time the tab is opened so next-run/status are current.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(schedulesProvider);
    });
  }

  static int _nextMs(SpaceSchedule s) => s.nextRun == null
      ? 0
      : DateTime.tryParse(s.nextRun!)?.millisecondsSinceEpoch ?? 0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final schedules = ref.watch(schedulesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s16, AppTokens.s12, AppTokens.s16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                    context.tr(
                        'Run in a chat and reply to you there. Unlike Background: unattended work that writes a run record.'),
                    style: TextStyle(color: c.textMuted, fontSize: 12.5)),
              ),
              const SizedBox(width: AppTokens.s12),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(schedulesProvider),
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(context.tr('Refresh')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textSecondary,
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.s16, vertical: AppTokens.s12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.rXl)),
                ),
              ),
              const SizedBox(width: AppTokens.s8),
              FilledButton.icon(
                onPressed: () => showDialog(
                    context: context, builder: (_) => const ScheduleEditorDialog()),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(context.tr('New schedule')),
                style: FilledButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.s16, vertical: AppTokens.s12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTokens.rXl)),
                  textStyle: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: schedules.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                    child: Text(context.tr('No schedules'),
                        style: TextStyle(color: c.textMuted)));
              }
              // Active first (soonest next run), then paused, then the rest.
              final active = list.where((s) => s.status == 'active').toList()
                ..sort((a, b) => _nextMs(a).compareTo(_nextMs(b)));
              final rows = [
                ...active,
                ...list.where((s) => s.status == 'paused'),
                ...list.where(
                    (s) => s.status != 'active' && s.status != 'paused'),
              ];
              final selected =
                  rows.where((s) => s.id == _selectedId).firstOrNull;
              return ListView(
                padding: const EdgeInsets.all(AppTokens.s16),
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border.all(color: c.border),
                      borderRadius: BorderRadius.circular(AppTokens.rLg),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        const _ScheduleHeaderRow(),
                        for (final s in rows) ...[
                          Divider(height: 1, color: c.border),
                          _ScheduleRow(
                            schedule: s,
                            selected: s.id == _selectedId,
                            onTap: () => setState(() =>
                                _selectedId = s.id == _selectedId ? null : s.id),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (selected != null) ...[
                    const SizedBox(height: AppTokens.s16),
                    _ScheduleDetail(
                      schedule: selected,
                      onDeleted: () => setState(() => _selectedId = null),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Human label for a schedule's timing. One-shot schedules carry an ISO
/// datetime in scheduleValue; recurring ones carry a 5-field cron.
String? _describeSchedule(SpaceSchedule s) {
  if (s.scheduleType == 'once' || s.scheduleType == 'once_delete') {
    final suffix = s.scheduleType == 'once_delete'
        ? ' · ${L10n.global.t('auto-delete')}'
        : '';
    final dt = DateTime.tryParse(s.scheduleValue);
    if (dt == null) return '${L10n.global.t('Once')}$suffix';
    final l = dt.toLocal();
    final d = '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}';
    final hhmm =
        '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
    return '${L10n.global.tArgs('Once · {t}', {'t': '$d $hhmm'})}$suffix';
  }
  return s.scheduleValue.isNotEmpty ? _describeCron(s.scheduleValue) : null;
}

String _describeCron(String cron) {
  final parts = cron.trim().split(RegExp(r'\s+'));
  if (parts.length != 5) return cron;
  final m = parts[0], h = parts[1], dom = parts[2], dow = parts[4];
  final hhmm = '${h.padLeft(2, '0')}:${m.padLeft(2, '0')}';
  const dayLabels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  if (dom == '*' && dow == '*') {
    return L10n.global.tArgs('Every day · {t}', {'t': hhmm});
  }
  if (dom == '*' && dow == '1-5') {
    return L10n.global.tArgs('Mon–Fri · {t}', {'t': hhmm});
  }
  if (dom == '*' && RegExp(r'^\d$').hasMatch(dow)) {
    final d = int.tryParse(dow) ?? 0;
    final day = d < dayLabels.length ? L10n.global.t(dayLabels[d]) : dow;
    return L10n.global.tArgs('Every {d} · {t}', {'d': day, 't': hhmm});
  }
  if (RegExp(r'^\d+$').hasMatch(dom) && dow == '*') {
    return L10n.global
        .tArgs('Day {d} of every month · {t}', {'d': dom, 't': hhmm});
  }
  return cron;
}

/// Column weights of the schedules table (task, schedule, next run, status,
/// actions) — shared by the header and every row so they line up.
const _kSchedCols = (task: 5, when: 3, next: 3, status: 2);
const double _kSchedActionsW = 120;

class _ScheduleHeaderRow extends StatelessWidget {
  const _ScheduleHeaderRow();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget h(String t, int flex) => Expanded(
          flex: flex,
          child: Text(context.tr(t).toUpperCase(),
              style: TextStyle(
                  color: c.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
        );
    return Container(
      color: c.surfaceAlt,
      padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s16, vertical: AppTokens.s8),
      child: Row(children: [
        h('Task', _kSchedCols.task),
        h('Schedule', _kSchedCols.when),
        h('Next run', _kSchedCols.next),
        h('Status', _kSchedCols.status),
        SizedBox(width: _kSchedActionsW),
      ]),
    );
  }
}

/// Active / paused pill; any other daemon status shows as muted text.
class _SchedStatusPill extends StatelessWidget {
  const _SchedStatusPill(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isActive = status == 'active';
    final isPaused = status == 'paused';
    final color = isActive
        ? AppTokens.success
        : isPaused
            ? AppTokens.warning
            : c.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isActive || isPaused
            ? color.withValues(alpha: 0.15)
            : c.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTokens.rFull),
      ),
      child: Text(
          isActive
              ? context.tr('Active')
              : isPaused
                  ? context.tr('Paused')
                  : status,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

class _ScheduleRow extends ConsumerWidget {
  const _ScheduleRow(
      {required this.schedule, required this.selected, required this.onTap});
  final SpaceSchedule schedule;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = schedule;
    final label = s.label.split('\n').first;
    final isActive = s.status == 'active';
    final isPaused = s.status == 'paused';
    final when = _describeSchedule(s);
    return InkWell(
      onTap: onTap,
      child: Container(
        color: selected ? c.accentSoft : null,
        padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s16, vertical: AppTokens.s12),
        child: Row(children: [
          Expanded(
            flex: _kSchedCols.task,
            child: Padding(
              padding: const EdgeInsets.only(right: AppTokens.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: c.textPrimary, fontWeight: FontWeight.w700)),
                  if (s.prompt.isNotEmpty && s.prompt != s.label)
                    Text(s.prompt.split('\n').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textMuted, fontSize: 12)),
                ],
              ),
            ),
          ),
          Expanded(
            flex: _kSchedCols.when,
            child: Text(when ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: c.textSecondary,
                    fontFamily: AppTokens.fontMono,
                    fontSize: 12)),
          ),
          Expanded(
            flex: _kSchedCols.next,
            child: Text(
                isActive && s.nextRun != null
                    ? (_fmtLocalTs(s.nextRun) ?? '—')
                    : '—',
                style: TextStyle(color: c.textSecondary, fontSize: 12)),
          ),
          Expanded(
            flex: _kSchedCols.status,
            child: Align(
                alignment: Alignment.centerLeft,
                child: _SchedStatusPill(s.status)),
          ),
          SizedBox(
            width: _kSchedActionsW,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isActive)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: context.tr('Run now'),
                    icon: Icon(Icons.bolt, size: 18, color: c.accent),
                    onPressed: () => _runNow(context, ref, s),
                  ),
                if (isActive)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: context.tr('Pause'),
                    icon: const Icon(Icons.pause_circle_outline, size: 18),
                    onPressed: () => _setStatus(ref, s, 'paused'),
                  )
                else if (isPaused)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: context.tr('Resume'),
                    icon: const Icon(Icons.play_circle_outline,
                        size: 18, color: AppTokens.success),
                    onPressed: () => _setStatus(ref, s, 'active'),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

Future<void> _setStatus(WidgetRef ref, SpaceSchedule s, String status) async {
  await ref.read(spaceApiProvider).updateSchedule(s.id, {'status': status});
  ref.invalidate(schedulesProvider);
}

Future<void> _runNow(BuildContext context, WidgetRef ref, SpaceSchedule s) async {
  await ref.read(spaceApiProvider).runSchedule(s.id);
  ref.invalidate(schedulesProvider);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('Queued — runs in a few seconds'))),
    );
  }
}

/// Detail card under the table for the selected schedule: label, timing pill,
/// the prompt in a dark box, last run, and edit / delete.
class _ScheduleDetail extends ConsumerWidget {
  const _ScheduleDetail({required this.schedule, required this.onDeleted});
  final SpaceSchedule schedule;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = schedule;
    final when = _describeSchedule(s);
    return Container(
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Flexible(
              child: Text(s.label.split('\n').first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
            if (when != null) ...[
              const SizedBox(width: AppTokens.s8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(AppTokens.rFull),
                ),
                child: Text(when,
                    style: TextStyle(
                        color: c.accent,
                        fontFamily: AppTokens.fontMono,
                        fontSize: 11.5)),
              ),
            ],
            if (s.lastStatus == 'success') ...[
              const SizedBox(width: AppTokens.s8),
              const Icon(Icons.check_circle, size: 14, color: AppTokens.success),
            ] else if (s.lastStatus == 'error') ...[
              const SizedBox(width: AppTokens.s8),
              const Icon(Icons.cancel, size: 14, color: AppTokens.danger),
            ],
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(context.tr('Edit')),
              onPressed: () async {
                await showDialog(
                    context: context,
                    builder: (_) => ScheduleEditorDialog(existing: s));
                ref.invalidate(schedulesProvider);
              },
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppTokens.danger),
              icon: const Icon(Icons.delete_outline, size: 16),
              label: Text(context.tr('Delete')),
              onPressed: () async {
                await ref.read(spaceApiProvider).deleteSchedule(s.id);
                onDeleted();
              },
            ),
          ]),
          if (s.prompt.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s12),
            Container(
              padding: const EdgeInsets.all(AppTokens.s12),
              decoration: BoxDecoration(
                color: c.sidebar,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppTokens.rMd),
              ),
              child: SelectableText(s.prompt,
                  style: TextStyle(
                      color: c.textSecondary, fontSize: 12.5, height: 1.5)),
            ),
          ],
          if (s.lastRun != null) ...[
            const SizedBox(height: AppTokens.s8),
            Text(
                context.trArgs(
                    'Last run: {t}', {'t': _fmtLocalTs(s.lastRun) ?? '—'}),
                style: TextStyle(color: c.textMuted, fontSize: 11.5)),
          ],
        ],
      ),
    );
  }
}


/// Fullscreen overlay for a Space app's embedded view.
class _AppFullscreen extends StatelessWidget {
  const _AppFullscreen(
      {required this.appId,
      required this.url,
      required this.name,
      this.icon = '',
      this.theme = 'light'});
  final String appId;
  final String icon;
  final String url;
  final String name;
  final String theme;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.s16, vertical: AppTokens.s8),
            decoration:
                BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
            child: Row(
              children: [
                Text(name,
                    style: TextStyle(
                        color: c.textPrimary, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  tooltip: context.tr('Exit fullscreen'),
                  icon: const Icon(Icons.fullscreen_exit, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Expanded(
            child: AppHealthGate(
              appId: appId,
              appName: name,
              appIcon: icon,
              builder: (_) => embeddedWebView(url, title: name, theme: theme),
            ),
          ),
        ],
      ),
    );
  }
}

/// ISO timestamp (UTC from the daemon, e.g. `2026-07-03T02:10:00+00:00`) →
/// the user's LOCAL time as `yyyy-MM-dd HH:mm`. Falls back to the raw string
/// when unparsable; null stays null so callers can show a placeholder.
String? _fmtLocalTs(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  return DateFormat('yyyy-MM-dd HH:mm').format(dt.toLocal());
}
