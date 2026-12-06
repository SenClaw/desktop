// What the agent remembers from conversations, one dated fact per row.
//
// Facts are written automatically (a conversation window, or the summary made
// when the context is compacted), so the person has to be able to read them
// and take one away. Client of `/api/memory/facts*` (the daemon's
// `src/gateway/ui_server/memory_facts.rs`; guide `docs/memory-engine.md`).
//
// A fact belongs to an agent (its folder, the "bank"). The picker lists only
// agents that have facts, and a fact is only ever listed or forgotten under
// the agent that owns it.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/l10n.dart';
import '../../core/transport/api_client.dart';
import '../../core/transport/connection.dart';
import '../../models/project.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';
import '../chat/groups_provider.dart' show groupsProvider;
import '../projects/projects_provider.dart' show projectNamesProvider;

class MemoryFact {
  final String id;
  final String kind;
  final String text;
  final int? occurredStart;
  final int? occurredEnd;
  final int mentionedAt;
  final List<String> entities;
  final int proofCount;
  final String? supersededBy;

  /// The chat it was said in; only that chat recalls it. Empty means the whole
  /// agent (a fact from before chats were told apart).
  final String origin;

  /// `manual` for a fact a person typed; otherwise what extracted it
  /// (`reflection`, `compaction`, `kanban`). Empty when the daemon is older.
  final String source;
  const MemoryFact({
    required this.id,
    required this.kind,
    required this.text,
    required this.occurredStart,
    required this.occurredEnd,
    required this.mentionedAt,
    required this.entities,
    required this.proofCount,
    required this.supersededBy,
    required this.origin,
    this.source = '',
  });

  factory MemoryFact.fromJson(Map<String, dynamic> j) => MemoryFact(
    id: '${j['id'] ?? ''}',
    kind: '${j['kind'] ?? 'world'}',
    text: '${j['text'] ?? ''}',
    occurredStart: (j['occurredStart'] as num?)?.toInt(),
    occurredEnd: (j['occurredEnd'] as num?)?.toInt(),
    mentionedAt: (j['mentionedAt'] as num?)?.toInt() ?? 0,
    entities: [for (final e in (j['entities'] as List? ?? const [])) '$e'],
    proofCount: (j['proofCount'] as num?)?.toInt() ?? 1,
    supersededBy: j['supersededBy'] as String?,
    origin: '${j['origin'] ?? ''}',
    source: '${j['source'] ?? ''}',
  );

  /// A fact replaced because the person changed their mind.
  bool get replaced => supersededBy != null;

  /// Typed by a person; no conversation replaces it.
  bool get typed => source == 'manual';
}

class FactBank {
  final String bank;
  final int current;
  final int replaced;
  const FactBank(this.bank, this.current, this.replaced);

  factory FactBank.fromJson(Map<String, dynamic> j) => FactBank(
    '${j['bank'] ?? ''}',
    (j['current'] as num?)?.toInt() ?? 0,
    (j['replaced'] as num?)?.toInt() ?? 0,
  );
}

/// What a listing asks for. A record, so two equal queries share one provider.
typedef FactsQuery = ({String bank, String q, bool history});

final factBanksProvider = FutureProvider.autoDispose<List<FactBank>>((
  ref,
) async {
  final r = await ref.read(apiClientProvider).get('/api/memory/facts/banks');
  final list = (r is Map ? r['banks'] : null) as List? ?? const [];
  return list
      .whereType<Map>()
      .map((m) => FactBank.fromJson(m.cast<String, dynamic>()))
      .toList();
});

final factsProvider = FutureProvider.autoDispose
    .family<List<MemoryFact>, FactsQuery>((ref, query) async {
      final q = query.q.trim();
      final r = await ref
          .read(apiClientProvider)
          .get(
            '/api/memory/facts',
            query: {
              'bank': query.bank,
              'limit': 100,
              if (q.isNotEmpty) 'q': q,
              if (query.history) 'history': 'true',
            },
          );
      final list = (r is Map ? r['facts'] : null) as List? ?? const [];
      return list
          .whereType<Map>()
          .map((m) => MemoryFact.fromJson(m.cast<String, dynamic>()))
          .toList();
    });

/// What a bank is called in a picker: an agent's folder as it is, a project's
/// bank (`project:<id>`) by the project's name — or its id while the project
/// list has not loaded, or for a project that no longer exists.
String bankLabel(
  BuildContext context,
  String bank,
  Map<String, String> projectNames,
) {
  final id = projectIdOfBank(bank);
  if (id == null) return bank;
  return context.trArgs('Project: {name}', {'name': projectNames[id] ?? id});
}

String _two(int n) => n.toString().padLeft(2, '0');
String _isoDay(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// The precision a stored span was said at: `2026`, `2026-03` or `2026-03-09`.
/// Mirrors `extract::span_label` in the daemon so a fact reads the same here as
/// in the agent's own tool output. Spans are UTC midnights (`end` exclusive),
/// so they are read in UTC — local time would show 2026-03-08 west of Greenwich.
String spanLabel(int start, int? end) {
  DateTime utc(int s) =>
      DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);
  final s = utc(start);
  final e = end == null ? null : utc(end);
  bool onDay(DateTime d, int y, int m, int day) =>
      d.year == y && d.month == m && d.day == day;
  final wholeYear =
      s.month == 1 && s.day == 1 && e != null && onDay(e, s.year + 1, 1, 1);
  final nextYear = s.month == 12 ? s.year + 1 : s.year;
  final nextMonth = s.month == 12 ? 1 : s.month + 1;
  final wholeMonth =
      s.day == 1 && e != null && onDay(e, nextYear, nextMonth, 1);
  if (wholeYear) return '${s.year}';
  if (wholeMonth) return '${s.year}-${_two(s.month)}';
  return _isoDay(s);
}

/// The span the fact is about, or — when it has none — the day it was said.
({String label, bool dated}) factWhen(MemoryFact f) {
  final s = f.occurredStart;
  if (s != null) {
    return (label: spanLabel(s, f.occurredEnd ?? s + 86400), dated: true);
  }
  return (
    label: _isoDay(DateTime.fromMillisecondsSinceEpoch(f.mentionedAt * 1000)),
    dated: false,
  );
}

/// Chat titles by jid, for the "from chat …" line of a fact. A provider of its
/// own so a screen (or a test) can answer without a live socket.
final factChatTitlesProvider = Provider<Map<String, String>>((ref) => {
      for (final g in ref.watch(groupsProvider))
        if (g.name.isNotEmpty) g.jid: g.name,
    });

/// "just now", "5m ago", "3d ago", "2w ago" — and the date past a month.
String relativeTime(BuildContext context, int epochSeconds) {
  final t = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return context.tr('just now');
  if (d.inHours < 1) return context.trArgs('{n}m ago', {'n': d.inMinutes});
  if (d.inDays < 1) return context.trArgs('{n}h ago', {'n': d.inHours});
  if (d.inDays < 7) return context.trArgs('{n}d ago', {'n': d.inDays});
  if (d.inDays < 35) {
    return context.trArgs('{n}w ago', {'n': d.inDays ~/ 7});
  }
  return _isoDay(t);
}

/// Where a fact came from, in words: the chat's title (never its jid), a
/// scheduled task, a hand-typed or kanban fact.
String? factOriginLabel(
    BuildContext context, MemoryFact f, Map<String, String> titles) {
  if (f.origin.isNotEmpty) {
    final title = titles[f.origin];
    if (title != null) {
      return context.trArgs('from chat “{title}”', {'title': title});
    }
    if (f.origin.startsWith('schedule:')) {
      return context.tr('from a scheduled task');
    }
    return context.tr('from a chat');
  }
  if (f.typed) return context.tr('typed by hand');
  if (f.source == 'kanban') return context.tr('from a kanban card');
  return null;
}

String _stamp(int epochSeconds) {
  final t = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);
  return '${_two(t.day)}/${_two(t.month)} ${_two(t.hour)}:${_two(t.minute)}';
}

class FactsPanel extends ConsumerStatefulWidget {
  const FactsPanel({
    super.key,
    this.leading,
    this.actions = const [],
    this.primary,
    this.menuItems = const [],
    this.onViewGraph,
  });

  /// Toolbar parts the hosting screen contributes: [leading] before the bank
  /// selector, [actions] after it, [primary] at the far right, and extra
  /// [menuItems] (each carries its own action as its value) in the ⋯ menu.
  final Widget? leading;
  final List<Widget> actions;
  final Widget? primary;
  final List<PopupMenuEntry<VoidCallback>> menuItems;

  /// Shows the "View on graph" button of the detail card when set.
  final VoidCallback? onViewGraph;

  @override
  ConsumerState<FactsPanel> createState() => _FactsPanelState();
}

class _FactsPanelState extends ConsumerState<FactsPanel> {
  String? _bank;
  String _submitted = '';
  bool _history = false;

  /// The fact the detail pane shows (by id), or the first one.
  String? _selectedId;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    ref.invalidate(factBanksProvider);
    ref.invalidate(factsProvider);
  }

  Future<void> _forget(String bank, MemoryFact fact) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        title: Text(ctx.tr('Forget this fact?')),
        content: Text(ctx.tr('The agent will stop recalling it.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ctx.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(ctx.tr('Forget')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final done = context.tr('Forgotten');
    try {
      await ref
          .read(apiClientProvider)
          .delete(
            '/api/memory/facts/${Uri.encodeComponent(fact.id)}'
            '?bank=${Uri.encodeQueryComponent(bank)}',
          );
      // Forgetting a replacement brings back what it replaced: reload both.
      if (_selectedId == fact.id) setState(() => _selectedId = null);
      _reload();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(context.trArgs('Forget failed: {error}', {'error': e})),
        ),
      );
    }
  }

  /// One row: the screen's segmented control, the bank selector, its actions,
  /// then search, the ⋯ menu and the primary action at the right.
  Widget _toolbar(BuildContext context, List<FactBank> list, String? bank) {
    final projectNames = ref.watch(projectNamesProvider);
    final current = list.where((b) => b.bank == bank).firstOrNull;
    final searching = _submitted.trim().isNotEmpty;
    String bankText(FactBank b) =>
        '${bankLabel(context, b.bank, projectNames)} · ${b.current}'
        '${b.replaced > 0 ? ' (+${b.replaced})' : ''}';
    final replacedLabel = current != null && current.replaced > 0
        ? context.trArgs('Show replaced ({n})', {'n': current.replaced})
        : context.tr('Show replaced');
    return Row(
      children: [
        ?widget.leading,
        if (widget.leading != null) const SizedBox(width: AppTokens.s12),
        PopupMenuButton<String>(
          key: const Key('facts-bank'),
          tooltip: '',
          enabled: list.isNotEmpty,
          position: PopupMenuPosition.under,
          onSelected: (v) => setState(() {
            _bank = v;
            _submitted = '';
            _selectedId = null;
            _search.clear();
          }),
          itemBuilder: (_) => [
            for (final b in list)
              PopupMenuItem(value: b.bank, child: Text(bankText(b))),
          ],
          child: IgnorePointer(
            child: ScButton(
              icon: Icons.expand_more,
              label: current == null
                  ? context.tr('No agent has facts yet')
                  : context.trArgs('Bank: {name}', {'name': bankText(current)}),
              onPressed: () {},
            ),
          ),
        ),
        for (final a in widget.actions) ...[
          const SizedBox(width: AppTokens.s8),
          a,
        ],
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240),
              child: ScSearchField(
                controller: _search,
                width: null,
                hint: context.tr('Search facts…'),
                onSubmitted: bank == null
                    ? null
                    : (v) => setState(() => _submitted = v),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppTokens.s8),
        PopupMenuButton<VoidCallback>(
          tooltip: context.tr('More'),
          position: PopupMenuPosition.under,
          onSelected: (run) => run(),
          itemBuilder: (_) => [
            CheckedPopupMenuItem<VoidCallback>(
              // A keyword search never returns replaced facts.
              enabled: bank != null && !searching,
              checked: _history,
              value: () => setState(() => _history = !_history),
              child: Tooltip(
                message: context.tr(
                  'Also list facts that were replaced. A keyword search never shows them.',
                ),
                child: Text(replacedLabel),
              ),
            ),
            if (widget.menuItems.isNotEmpty) const PopupMenuDivider(),
            ...widget.menuItems,
            const PopupMenuDivider(),
            PopupMenuItem<VoidCallback>(
              value: _reload,
              child: Text(context.tr('Refresh')),
            ),
          ],
          child: const IgnorePointer(
            child: ScButton.icon(icon: Icons.more_horiz, onPressed: _noop),
          ),
        ),
        if (widget.primary != null) ...[
          const SizedBox(width: AppTokens.s8),
          widget.primary!,
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final banks = ref.watch(factBanksProvider);
    final projectNames = ref.watch(projectNamesProvider);
    final list = banks.valueOrNull ?? const <FactBank>[];
    final bank = list.any((b) => b.bank == _bank)
        ? _bank
        : (list.isEmpty ? null : list.first.bank);
    final Widget body = banks.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _notice(
        context,
        e is ApiException && e.status == 503
            ? context.tr(
                'The fact store has not started yet — try again in a moment.',
              )
            : context.trArgs('Load failed: {error}', {'error': e}),
      ),
      data: (_) => bank == null
          ? _empty(
              context.tr(
                'Nothing remembered yet. Facts appear here a minute or two after a conversation goes quiet.',
              ),
            )
          : _FactsBody(
              bank: bank,
              bankName: bankLabel(context, bank, projectNames),
              query: (bank: bank, q: _submitted, history: _history),
              selectedId: _selectedId,
              onSelect: (f) => setState(() => _selectedId = f.id),
              onForget: (f) => _forget(bank, f),
              onViewGraph: widget.onViewGraph,
            ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTokens.s24, AppTokens.s12, AppTokens.s24, AppTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(context, list, bank),
          const SizedBox(height: AppTokens.s16),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _empty(String text) => Center(
    child: Text(text, style: TextStyle(color: context.colors.textMuted)),
  );

  Widget _notice(BuildContext context, String text) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, style: TextStyle(color: context.colors.textMuted)),
        const SizedBox(height: AppTokens.s8),
        ScButton(label: context.tr('Refresh'), onPressed: _reload),
      ],
    ),
  );
}

void _noop() {}

/// The facts of one bank as rows, with the selected one's details beside
/// them: where it came from, when, how often it was said.
class _FactsBody extends ConsumerWidget {
  final String bank;
  final String bankName;
  final FactsQuery query;
  final String? selectedId;
  final void Function(MemoryFact) onSelect;
  final void Function(MemoryFact) onForget;
  final VoidCallback? onViewGraph;
  const _FactsBody({
    required this.bank,
    required this.bankName,
    required this.query,
    required this.selectedId,
    required this.onSelect,
    required this.onForget,
    required this.onViewGraph,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final facts = ref.watch(factsProvider(query));
    final titles = ref.watch(factChatTitlesProvider);
    return facts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          context.trArgs('Load failed: {error}', {'error': e}),
          style: TextStyle(color: c.textMuted),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Text(
              query.q.trim().isNotEmpty
                  ? context.tr('No fact matches that search.')
                  : projectIdOfBank(bank) != null
                  ? context.tr('This project has no facts.')
                  : context.tr('This agent has no facts.'),
              style: TextStyle(color: c.textMuted),
            ),
          );
        }
        final selected =
            list.where((f) => f.id == selectedId).firstOrNull ?? list.first;
        final rows = SingleChildScrollView(
          child: ScTableCard(rows: [
            for (final f in list)
              ScTableRow(
                selected: f.id == selected.id,
                onTap: () => onSelect(f),
                cells: [_FactCell(fact: f, titles: titles)],
              ),
          ]),
        );
        return LayoutBuilder(builder: (context, cns) {
          final detail = _FactDetail(
            fact: selected,
            bankName: bankName,
            titles: titles,
            onForget: () => onForget(selected),
            onViewGraph: onViewGraph,
          );
          if (cns.maxWidth < 760) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: rows),
              const SizedBox(height: AppTokens.s12),
              detail,
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: rows),
            const SizedBox(width: AppTokens.s16),
            SizedBox(width: 340, child: SingleChildScrollView(child: detail)),
          ]);
        });
      },
    );
  }
}

/// A fact in the list: its kind, the text, and one muted line of where and
/// when ("from chat “…” · 2 hours ago").
class _FactCell extends StatelessWidget {
  final MemoryFact fact;
  final Map<String, String> titles;
  const _FactCell({required this.fact, required this.titles});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final when = factWhen(fact);
    final parts = <String>[
      ?factOriginLabel(context, fact, titles),
      if (fact.mentionedAt > 0) relativeTime(context, fact.mentionedAt),
      if (when.dated) when.label,
      if (fact.proofCount > 1) '×${fact.proofCount}',
      if (fact.replaced) context.tr('replaced'),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: fact.kind == 'world'
              ? context.tr('Something about the world or the person.')
              : context.tr('Something the agent itself did or experienced.'),
          child: ScPill(fact.kind,
              tone: fact.kind == 'world' ? ScTone.accent : ScTone.purple),
        ),
        const SizedBox(width: AppTokens.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fact.text,
                style: TextStyle(
                  color: fact.replaced ? c.textMuted : c.textPrimary,
                  fontSize: 13.5,
                  height: 1.3,
                  decoration:
                      fact.replaced ? TextDecoration.lineThrough : null,
                ),
              ),
              if (parts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(parts.join(' · '),
                      style: TextStyle(
                          color: c.textMuted, fontSize: 12, height: 1.3)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The selected fact in full: bank, chat, when, how often, what wrote it.
class _FactDetail extends StatelessWidget {
  final MemoryFact fact;
  final String bankName;
  final Map<String, String> titles;
  final VoidCallback onForget;
  final VoidCallback? onViewGraph;
  const _FactDetail({
    required this.fact,
    required this.bankName,
    required this.titles,
    required this.onForget,
    required this.onViewGraph,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = fact;
    final when = factWhen(f);
    final chat = f.origin.isEmpty
        ? context.tr('Whole agent')
        : (titles[f.origin] ??
            (f.origin.startsWith('schedule:')
                ? context.tr('A scheduled task')
                : context.tr('A chat')));
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ScPageHeader(title: context.tr('Fact details'), compact: true),
          const SizedBox(height: AppTokens.s8),
          SelectableText(f.text,
              style: TextStyle(
                  color: c.textPrimary, fontSize: 13.5, height: 1.4)),
          const SizedBox(height: AppTokens.s12),
          ScKeyValue(label: context.tr('Bank'), value: bankName),
          ScKeyValue(label: context.tr('Source'), value: chat),
          if (f.mentionedAt > 0)
            ScKeyValue(
                label: context.tr('Extracted'),
                value: _stamp(f.mentionedAt),
                mono: true),
          ScKeyValue(
              label: context.tr('Recall'),
              value: context.trArgs('{n} times', {'n': f.proofCount})),
          if (when.dated)
            ScKeyValue(label: context.tr('When'), value: when.label),
          if (f.source.isNotEmpty)
            ScKeyValue(label: context.tr('Written by'), value: f.source),
          if (f.entities.isNotEmpty)
            ScKeyValue(label: context.tr('About'), value: f.entities.join(', ')),
          if (f.replaced)
            ScKeyValue(label: context.tr('Replaced by'), value: f.supersededBy!),
          const SizedBox(height: AppTokens.s12),
          Wrap(spacing: AppTokens.s8, runSpacing: AppTokens.s8, children: [
            if (onViewGraph != null)
              ScButton(
                  label: context.tr('View on graph'),
                  size: ScButtonSize.sm,
                  onPressed: onViewGraph),
            ScButton(
                label: context.tr('Forget'),
                size: ScButtonSize.sm,
                variant: ScButtonVariant.danger,
                onPressed: onForget),
          ]),
        ],
      ),
    );
  }
}

/// One fact with its date, kind, evidence and a Forget button. Shared with the
/// project's own Facts tab.
class FactRow extends StatelessWidget {
  final MemoryFact fact;
  final VoidCallback onForget;
  const FactRow({super.key, required this.fact, required this.onForget});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final when = factWhen(fact);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fact.text,
                  style: TextStyle(
                    color: fact.replaced ? c.textMuted : c.textPrimary,
                    fontSize: 13,
                    decoration: fact.replaced
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                const SizedBox(height: AppTokens.s4),
                Wrap(
                  spacing: AppTokens.s4,
                  runSpacing: AppTokens.s4,
                  children: [
                    ...factChips(context, fact),
                    for (final e in fact.entities) _factChip(e, c.textMuted),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 120,
            child: when.dated
                ? Text(
                    when.label,
                    style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                  )
                : Tooltip(
                    message: context.tr(
                      'No date in the fact; this is the day it was said.',
                    ),
                    child: Text(
                      context.trArgs('said {date}', {'date': when.label}),
                      style: TextStyle(color: c.textMuted, fontSize: 12.5),
                    ),
                  ),
          ),
          SizedBox(
            width: 90,
            child: Tooltip(
              message: fact.kind == 'world'
                  ? context.tr('Something about the world or the person.')
                  : context.tr(
                      'Something the agent itself did or experienced.',
                    ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _factChip(
                  fact.kind,
                  fact.kind == 'world' ? AppTokens.brand : AppTokens.brandAlt,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              fact.proofCount > 1 ? '×${fact.proofCount}' : '—',
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
            ),
          ),
          IconButton(
            tooltip: context.tr('Forget'),
            icon: const Icon(Icons.delete_outline, size: 18),
            color: Colors.redAccent,
            onPressed: onForget,
          ),
        ],
      ),
    );
  }

}

Widget _factChip(String text, Color color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
  decoration: BoxDecoration(
    border: Border.all(color: color.withValues(alpha: 0.5)),
    borderRadius: BorderRadius.circular(4),
  ),
  child: Text(text, style: TextStyle(color: color, fontSize: 11)),
);

/// The marks a fact carries: replaced, the chat it was said in, typed by hand,
/// kept from a kanban card. Shared by the Knowledge list and [FactRow].
List<Widget> factChips(BuildContext context, MemoryFact fact) => [
  if (fact.replaced)
    Tooltip(
      message: context.tr(
        'The person changed their mind; the newer fact replaced this one. Forgetting the newer fact brings this one back.',
      ),
      child: _factChip(context.tr('replaced'), Colors.orange),
    ),
  if (fact.origin.isNotEmpty)
    Tooltip(
      message: context.tr('Said in this chat; only this chat recalls it.'),
      child: _factChip(fact.origin, AppTokens.cyan),
    ),
  if (fact.typed)
    Tooltip(
      message: context.tr(
        'Typed by hand; what a conversation says never replaces it.',
      ),
      child: _factChip(context.tr('typed'), AppTokens.success),
    ),
  if (fact.source == 'kanban')
    Tooltip(
      message: context.tr('Kept from a kanban card that a worker finished.'),
      child: _factChip('kanban', AppTokens.brandAlt),
    ),
];
