import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/i18n/l10n.dart';
import '../../models/kanban_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_markdown.dart';
import '../../widgets/refresh_on_mount.dart';
import '../../widgets/ui/ui.dart';
import '../projects/project_widgets.dart' show CardGrid;
import '../projects/projects_provider.dart'
    show activeProjectsProvider, projectNamesProvider, projectsProvider;
import 'kanban_dialogs.dart';
import 'kanban_providers.dart';
import 'worktree_panel.dart';

/// The card whose detail dialog is open; its chip gets the accent border.
final _selectedCardProvider = StateProvider<int?>((ref) => null);

const _priorities = ['low', 'medium', 'high', 'urgent'];

Color _priorityColor(String? p) => switch (p) {
      'urgent' => AppTokens.danger,
      'high' => AppTokens.warning,
      'medium' => AppTokens.brand,
      'low' => const Color(0xFF8C8C8C),
      _ => const Color(0xFF8C8C8C),
    };

Color _roleColor(String role) => switch (role) {
      'triage' => AppTokens.brandAlt,
      'todo' => const Color(0xFF64748B),
      'ready' => AppTokens.cyan,
      'in_progress' => AppTokens.brand,
      'blocked' => AppTokens.danger,
      'done' => AppTokens.success,
      _ => const Color(0xFF8C8C8C),
    };

Color _avatarColor(String name) {
  const palette = [
    Color(0xFFF56A00),
    Color(0xFF7265E6),
    Color(0xFF00A2AE),
    Color(0xFF1677FF),
    Color(0xFFED4192),
    Color(0xFF52C41A),
  ];
  var h = 0;
  for (final r in name.runes) {
    h = (h * 31 + r) & 0x7fffffff;
  }
  return palette[h % palette.length];
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.length == 1) {
    return parts.first.substring(0, parts.first.length.clamp(0, 2)).toUpperCase();
  }
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

class KanbanScreen extends ConsumerWidget {
  const KanbanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(openBoardProvider);
    // Keep the WS live-update subscription alive while the screen is shown.
    ref.watch(kanbanLiveUpdatesProvider);
    return RefreshOnMount(
      providers: [kanbanBoardsProvider, projectsProvider],
      child: open == null ? const _BoardListView() : _BoardView(boardId: open),
    );
  }
}

// ── Board list ────────────────────────────────────────────────────────────
class _BoardListView extends ConsumerStatefulWidget {
  const _BoardListView();

  @override
  ConsumerState<_BoardListView> createState() => _BoardListViewState();
}

class _BoardListViewState extends ConsumerState<_BoardListView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final boards = ref.watch(kanbanBoardsProvider);
    final projects = ref.watch(activeProjectsProvider);
    final names = ref.watch(projectNamesProvider);
    final filter = ref.watch(boardProjectFilterProvider);
    final all = boards.valueOrNull ?? const <KanbanBoard>[];
    void setFilter(String? v) =>
        ref.read(boardProjectFilterProvider.notifier).state = v;
    // A filter on a project that is gone or archived stays a choice.
    final ids = <String>[
      for (final p in projects) p.id,
      if (filter != null &&
          filter != kNoProjectFilter &&
          !projects.any((p) => p.id == filter))
        filter,
    ];
    final bar = Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTokens.s24, AppTokens.s16, AppTokens.s24, 0),
      child: ScFilterBar(
        chips: [
          ScFilterChip(
              label: context.tr('All'),
              count: all.length,
              selected: filter == null,
              onTap: () => setFilter(null)),
          for (final id in ids)
            ScFilterChip(
                label: names[id] ?? id,
                count: all.where((b) => b.projectId == id).length,
                selected: filter == id,
                onTap: () => setFilter(id)),
          if (all.any((b) => b.projectId == null) ||
              filter == kNoProjectFilter)
            ScFilterChip(
                label: context.tr('No project'),
                count: all.where((b) => b.projectId == null).length,
                selected: filter == kNoProjectFilter,
                onTap: () => setFilter(kNoProjectFilter)),
        ],
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          ScSearchField(
            controller: _search,
            width: 220,
            hint: context.tr('Search boards…'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(width: AppTokens.s8),
          ScButton(
            label: context.tr('AI board'),
            onPressed: () => showGenerateBoardDialog(context, ref),
          ),
          const SizedBox(width: AppTokens.s8),
          ScButton(
            label: context.tr('New board'),
            icon: Icons.add,
            variant: ScButtonVariant.primary,
            onPressed: () => showNewBoardDialog(context, ref),
          ),
        ]),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        Expanded(
          child: boards.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.view_kanban_outlined,
                          size: 48, color: c.textMuted),
                      const SizedBox(height: AppTokens.s12),
                      Text(context.tr('No boards yet'),
                          style:
                              TextStyle(color: c.textSecondary, fontSize: 15)),
                      const SizedBox(height: AppTokens.s4),
                      Text(
                          context.tr(
                              'Create a board, or let AI plan one from a goal.'),
                          style: TextStyle(color: c.textMuted, fontSize: 12)),
                    ],
                  ),
                );
              }
              final byProject = switch (filter) {
                null => list,
                kNoProjectFilter =>
                  list.where((b) => b.projectId == null).toList(),
                final id => list.where((b) => b.projectId == id).toList(),
              };
              final q = _search.text.trim().toLowerCase();
              final shown = q.isEmpty
                  ? byProject
                  : byProject
                      .where((b) => b.title.toLowerCase().contains(q))
                      .toList();
              if (shown.isEmpty) {
                return Center(
                    child: Text(
                        context.tr('No board belongs to this project.'),
                        style: TextStyle(color: c.textMuted)));
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.all(AppTokens.s24),
                child: CardGrid(children: [
                  for (final b in shown) _BoardCard(board: b),
                  ScAddCard(
                    label: '+ ${context.tr('New board from a template')}',
                    minHeight: 150,
                    onTap: () => showNewBoardDialog(context, ref),
                  ),
                ]),
              );
            },
          ),
        ),
      ],
    );
  }
}

Color _columnColor(KanbanColumn col) {
  final raw = (col.color ?? '').replaceFirst('#', '');
  if (raw.length == 6) {
    final v = int.tryParse(raw, radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  }
  return _roleColor(col.role);
}

class _BoardCard extends ConsumerWidget {
  const _BoardCard({required this.board});
  final KanbanBoard board;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: dctx.colors.surface,
        title: Text(dctx.tr('Delete board?')),
        content: Text(dctx.trArgs('Delete “{title}” and all of its cards?',
            {'title': board.title})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: Text(dctx.tr('Cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text(dctx.tr('Delete'),
                  style: const TextStyle(color: AppTokens.danger))),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(kanbanApiProvider).deleteBoard(board.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final cols = ref.watch(kanbanColumnsProvider(board.id)).valueOrNull;
    final running = ref
            .watch(kanbanActivityProvider(board.id))
            .valueOrNull
            ?.running
            .length ??
        0;
    final project = board.projectId == null
        ? null
        : ref.watch(projectNamesProvider)[board.projectId] ?? board.projectId;
    return ScCard(
      onTap: () => ref.read(openBoardProvider.notifier).state = board.id,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(board.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700)),
                ),
                if (project != null) ...[
                  const SizedBox(width: AppTokens.s8),
                  Flexible(child: ScPill(project, mono: true)),
                ],
              ]),
            ),
            if (running > 0)
              ScPill(context.trArgs('{n} workers running', {'n': running}),
                  tone: ScTone.ok),
            const SizedBox(width: AppTokens.s4),
            ScButton.icon(
              icon: Icons.delete_outline,
              size: ScButtonSize.sm,
              variant: ScButtonVariant.ghost,
              tooltip: context.tr('Delete board'),
              onPressed: () => _delete(context, ref),
            ),
          ]),
          const SizedBox(height: AppTokens.s12),
          if (cols == null)
            Text(
                context.trArgs('{c} columns · {k} cards',
                    {'c': board.columnCount, 'k': board.cardCount}),
                style: TextStyle(color: c.textMuted, fontSize: 12))
          else
            _ColumnBars(columns: cols),
        ],
      ),
    );
  }
}

/// A bar per column, as wide as its cards are many, labelled with the count,
/// and the share of cards that are done.
class _ColumnBars extends StatelessWidget {
  const _ColumnBars({required this.columns});
  final List<KanbanColumn> columns;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = columns.fold<int>(0, (n, col) => n + col.cards.length);
    final done = columns
        .where((col) => col.role == 'done')
        .fold<int>(0, (n, col) => n + col.cards.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          for (var i = 0; i < columns.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              flex: columns[i].cards.isEmpty ? 1 : columns[i].cards.length * 4,
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                    color: _columnColor(columns[i]),
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: AppTokens.s12, runSpacing: 2, children: [
          for (final col in columns)
            Text('${col.title} ${col.cards.length}',
                style: TextStyle(color: c.textMuted, fontSize: 11.5)),
        ]),
        const SizedBox(height: AppTokens.s12),
        ScProgress(
          value: total == 0 ? 0 : done / total,
          tone: ScTone.ok,
          trailing:
              context.trArgs('{d}/{t} done', {'d': done, 't': total}),
        ),
      ],
    );
  }
}

// ── Board view ────────────────────────────────────────────────────────────
class _BoardView extends ConsumerWidget {
  const _BoardView({required this.boardId});
  final int boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final cols = ref.watch(kanbanColumnsProvider(boardId));
    final boards = ref.watch(kanbanBoardsProvider).valueOrNull ?? const [];
    final board = boards.where((b) => b.id == boardId).firstOrNull;
    final lanes = ref.watch(workerLanesProvider);
    final filter = ref.watch(assigneeFilterProvider);
    final selected = ref.watch(_selectedCardProvider);

    final assignees = <String>{
      for (final col in cols.valueOrNull ?? const <KanbanColumn>[])
        for (final card in col.cards)
          if ((card.assignee ?? '').isNotEmpty) card.assignee!
    }.toList()
      ..sort();

    final drawerOpen = ref.watch(activityDrawerProvider);
    // Where workers run: the board's own folder, else its project's root.
    final ws = (board?.effectiveWorkspaceDir ?? board?.workspaceDir ?? '').trim();
    final projectName = board?.projectId == null
        ? null
        : ref.watch(projectNamesProvider)[board!.projectId] ?? board.projectId;

    final runningN =
        ref.watch(kanbanActivityProvider(boardId)).valueOrNull?.running.length ??
            0;
    final mutedStyle = TextStyle(color: c.textMuted, fontSize: 12);
    final subtitle = Text.rich(
      TextSpan(style: mutedStyle, children: [
        if (projectName != null)
          TextSpan(
              text: context.trArgs('Project: {name}', {'name': projectName})),
        if (projectName != null && ws.isNotEmpty) const TextSpan(text: ' · '),
        if (ws.isNotEmpty) ...[
          TextSpan(text: '${context.tr('Workspace:')} '),
          TextSpan(text: ws, style: scMono(size: 12, color: c.textMuted)),
        ],
        if (projectName != null || ws.isNotEmpty) const TextSpan(text: ' · '),
        TextSpan(text: context.tr('Ready is picked up by workers')),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    final actions = <Widget>[
      Row(mainAxisSize: MainAxisSize.min, children: [
        Text(context.tr('Worker lanes'),
            style: TextStyle(color: c.textSecondary, fontSize: 12)),
        SizedBox(
          height: 26,
          child: Transform.scale(
            scale: 0.8,
            child: Switch(
                value: lanes,
                onChanged: (v) =>
                    ref.read(workerLanesProvider.notifier).state = v),
          ),
        ),
      ]),
      if (assignees.isNotEmpty)
        DropdownButton<String?>(
          value: filter,
          isDense: true,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: c.textPrimary, fontSize: 12.5),
          hint: Text(context.tr('All workers'),
              style: TextStyle(color: c.textMuted, fontSize: 12)),
          underline: const SizedBox.shrink(),
          items: [
            DropdownMenuItem<String?>(
                value: null, child: Text(context.tr('All workers'))),
            for (final a in assignees)
              DropdownMenuItem<String?>(value: a, child: Text(a)),
          ],
          onChanged: (v) => ref.read(assigneeFilterProvider.notifier).state = v,
        ),
      ScButton(
        label: context.tr('Add column'),
        icon: Icons.add,
        onPressed: () => _showAddColumnDialog(context, ref, boardId),
      ),
      ScButton.icon(
        tooltip: context.tr('Refresh'),
        onPressed: () => ref.invalidate(kanbanColumnsProvider(boardId)),
        icon: Icons.refresh,
      ),
      ScButton.icon(
        tooltip: drawerOpen
            ? context.tr('Hide activity')
            : context.tr('Show running tasks'),
        onPressed: () =>
            ref.read(activityDrawerProvider.notifier).state = !drawerOpen,
        icon: Icons.bolt,
        variant: drawerOpen ? ScButtonVariant.primary : ScButtonVariant.normal,
      ),
      ScButton(
        label: context.tr('AI Task'),
        icon: Icons.auto_awesome,
        variant: ScButtonVariant.primary,
        onPressed: () => _showAiTaskDialog(context, ref, boardId),
      ),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTokens.s24, AppTokens.s16, AppTokens.s24, AppTokens.s8),
        child: Row(children: [
          ScButton.icon(
            tooltip: context.tr('Back to boards'),
            icon: Icons.arrow_back,
            onPressed: () {
              ref.read(_selectedCardProvider.notifier).state = null;
              ref.read(openBoardProvider.notifier).state = null;
            },
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(board?.title ?? context.tr('Board'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w700)),
                  subtitle,
                ]),
          ),
          if (runningN > 0) ...[
            const SizedBox(width: AppTokens.s12),
            ScPill(context.trArgs('{n} workers running', {'n': runningN}),
                tone: ScTone.ok),
          ],
          const SizedBox(width: AppTokens.s12),
          Flexible(
            flex: 0,
            child: Wrap(
              spacing: AppTokens.s8,
              runSpacing: AppTokens.s8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.end,
              children: actions,
            ),
          ),
        ]),
      ),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: cols.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (columns) => _ColumnsRow(
                  boardId: boardId,
                  columns: columns,
                  lanes: lanes,
                  filter: filter),
            ),
          ),
          if (selected != null)
            _CardPanel(
                key: ValueKey(selected), boardId: boardId, cardId: selected),
          if (drawerOpen) _ActivityDrawer(boardId: boardId),
        ]),
      ),
    ]);
  }
}

/// Right-hand drawer showing the board's currently-running tasks and the
/// recent worker feed (tool-call comments, completions, blocks).
class _ActivityDrawer extends ConsumerWidget {
  const _ActivityDrawer({required this.boardId});
  final int boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final activity = ref.watch(kanbanActivityProvider(boardId));
    return Container(
      width: 320,
      margin: const EdgeInsets.only(
          left: AppTokens.s12, right: AppTokens.s24, bottom: AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rXl),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s16, AppTokens.s12, AppTokens.s8, AppTokens.s8),
          child: Row(children: [
            Icon(Icons.bolt, size: 16, color: AppTokens.brand),
            const SizedBox(width: AppTokens.s8),
            Text(context.tr('Activity'),
                style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
            const Spacer(),
            ScButton.icon(
              tooltip: context.tr('Close'),
              size: ScButtonSize.sm,
              variant: ScButtonVariant.ghost,
              onPressed: () =>
                  ref.read(activityDrawerProvider.notifier).state = false,
              icon: Icons.close,
            ),
          ]),
        ),
        Divider(height: 1, color: c.border),
        Expanded(
          child: activity.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (a) => ListView(
              padding: const EdgeInsets.all(AppTokens.s12),
              children: [
                _drawerLabel(context,
                    context.trArgs('Running now ({n})', {'n': a.running.length})),
                if (a.running.isEmpty)
                  _drawerEmpty(context, context.tr('No tasks in progress'))
                else
                  for (final card in a.running)
                    _RunningTile(boardId: boardId, card: card),
                const SizedBox(height: AppTokens.s16),
                _drawerLabel(context, context.tr('Recent worker feed')),
                if (a.recent.isEmpty)
                  _drawerEmpty(context, context.tr('No activity yet'))
                else
                  for (final item in a.recent) _FeedTile(item: item),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

Widget _drawerLabel(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Text(text.toUpperCase(),
          style: TextStyle(
              color: context.colors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6)),
    );

Widget _drawerEmpty(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s8),
      child: Text(text,
          style: TextStyle(color: context.colors.textMuted, fontSize: 12)),
    );

class _RunningTile extends ConsumerWidget {
  const _RunningTile({required this.boardId, required this.card});
  final int boardId;
  final KanbanCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.s8),
      padding: const EdgeInsets.all(AppTokens.s12),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border(left: BorderSide(color: AppTokens.brand, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: AppTokens.brand),
          ),
          const SizedBox(width: AppTokens.s8),
          Expanded(
            child: InkWell(
              onTap: () =>
                  ref.read(_selectedCardProvider.notifier).state = card.id,
              child: Text(card.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
        if ((card.assignee ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppTokens.s4),
            child: Text('@${card.assignee}',
                style: TextStyle(color: c.textMuted, fontSize: 11)),
          ),
      ]),
    );
  }
}

class _FeedTile extends StatelessWidget {
  const _FeedTile({required this.item});
  final KanbanActivityItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (icon, color) = switch (item.kind) {
      'complete' => (Icons.check_circle, AppTokens.success),
      'block' => (Icons.block, AppTokens.danger),
      'unblock' => (Icons.lock_open, AppTokens.cyan),
      'system' => (Icons.settings, c.textMuted),
      _ => (Icons.chat_bubble_outline, AppTokens.brand),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: AppTokens.s8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.cardTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(item.body,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 11.5)),
            if (item.author.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(item.author,
                    style: TextStyle(color: c.textMuted, fontSize: 10)),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _ColumnsRow extends ConsumerWidget {
  const _ColumnsRow(
      {required this.boardId,
      required this.columns,
      required this.lanes,
      required this.filter});
  final int boardId;
  final List<KanbanColumn> columns;
  final bool lanes;
  final String? filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Equal-width columns that fill the room; below a floor they scroll.
    return LayoutBuilder(builder: (context, box) {
      const gap = AppTokens.s12;
      const pad = AppTokens.s24;
      final n = columns.isEmpty ? 1 : columns.length;
      final fit = (box.maxWidth - 2 * pad - gap * (n - 1)) / n;
      final width = fit < 260 ? 260.0 : fit;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(pad, AppTokens.s8, pad, pad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < columns.length; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              _ColumnView(
                  boardId: boardId,
                  column: columns[i],
                  width: width,
                  lanes: lanes,
                  filter: filter),
            ],
          ],
        ),
      );
    });
  }
}

class _ColumnView extends ConsumerWidget {
  const _ColumnView(
      {required this.boardId,
      required this.column,
      required this.width,
      required this.lanes,
      required this.filter});
  final int boardId;
  final KanbanColumn column;
  final double width;
  final bool lanes;
  final String? filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final cards = filter == null
        ? column.cards
        : column.cards.where((k) => k.assignee == filter).toList();
    final over =
        column.wipLimit != null && cards.length > (column.wipLimit ?? 0);

    // Worker lanes: group by assignee (unassigned last).
    final laneKeys = <String?>[];
    final byLane = <String?, List<KanbanCard>>{};
    if (lanes) {
      for (final card in cards) {
        final k = (card.assignee ?? '').isEmpty ? null : card.assignee;
        byLane.putIfAbsent(k, () => []).add(card);
      }
      final named = byLane.keys.whereType<String>().toList()..sort();
      laneKeys.addAll(named);
      if (byLane.containsKey(null)) laneKeys.add(null);
    }

    return DragTarget<KanbanCard>(
      onWillAcceptWithDetails: (d) => d.data.columnId != column.id,
      onAcceptWithDetails: (d) => ref
          .read(kanbanApiProvider)
          .moveCard(boardId, d.data.id, column.id),
      builder: (context, candidates, _) {
        final highlight = candidates.isNotEmpty;
        return SizedBox(
          width: width,
          child: ScCard(
          selected: highlight,
          padding: const EdgeInsets.all(AppTokens.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s4, vertical: AppTokens.s4),
                child: Row(children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                        color: _columnColor(column), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: AppTokens.s8),
                  Flexible(
                    child: Text(column.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: AppTokens.s8),
                  Text(
                    '${cards.length}${column.wipLimit != null ? '/${column.wipLimit}' : ''}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: over ? FontWeight.w700 : FontWeight.w400,
                        color: over ? AppTokens.danger : c.textMuted),
                  ),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: context.tr('Column'),
                    icon: Icon(Icons.more_horiz, size: 16, color: c.textMuted),
                    onSelected: (v) async {
                      if (v == 'delete') {
                        await ref
                            .read(kanbanApiProvider)
                            .deleteColumn(boardId, column.id);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                          value: 'delete',
                          child: Text(context.tr('Delete column'))),
                    ],
                  ),
                ]),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!lanes)
                        for (final card in cards)
                          _CardChip(boardId: boardId, card: card)
                      else
                        for (final lane in laneKeys) ...[
                          _LaneHeader(
                              name: lane, count: byLane[lane]?.length ?? 0),
                          for (final card
                              in byLane[lane] ?? const <KanbanCard>[])
                            _CardChip(boardId: boardId, card: card),
                        ],
                    ],
                  ),
                ),
              ),
              _AddCardTile(boardId: boardId, columnId: column.id),
            ],
          ),
          ),
        );
      },
    );
  }
}

class _LaneHeader extends StatelessWidget {
  const _LaneHeader({required this.name, required this.count});
  final String? name;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s4, vertical: AppTokens.s6),
      child: Row(children: [
        if (name != null)
          CircleAvatar(
            radius: 8,
            backgroundColor: _avatarColor(name!),
            child: Text(_initials(name!),
                style: const TextStyle(fontSize: 8, color: Colors.white)),
          )
        else
          Icon(Icons.circle_outlined, size: 14, color: c.textMuted),
        const SizedBox(width: AppTokens.s6),
        Text(name ?? context.tr('Unassigned'),
            style: TextStyle(
                fontSize: 11, color: c.textMuted, fontWeight: FontWeight.w600)),
        Text(' · $count', style: TextStyle(fontSize: 11, color: c.textMuted)),
        const SizedBox(width: AppTokens.s6),
        Expanded(child: Divider(color: c.border, height: 1)),
      ]),
    );
  }
}

class _CardChip extends ConsumerWidget {
  const _CardChip({required this.boardId, required this.card});
  final int boardId;
  final KanbanCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(_selectedCardProvider) == card.id;
    final chip = _CardChipBody(card: card, selected: selected);
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s4, vertical: AppTokens.s4),
      child: Draggable<KanbanCard>(
        data: card,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(width: 260, child: Opacity(opacity: 0.9, child: chip)),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: chip),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTokens.rLg),
          onTap: () =>
              ref.read(_selectedCardProvider.notifier).state = card.id,
          child: chip,
        ),
      ),
    );
  }
}

class _CardChipBody extends StatelessWidget {
  const _CardChipBody({required this.card, this.selected = false});
  final KanbanCard card;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final blocked = card.openDeps > 0 && !card.done;
    return ScCard(
      raised: true,
      selected: selected,
      borderColor: blocked ? AppTokens.danger.withValues(alpha: 0.6) : null,
      padding: const EdgeInsets.all(AppTokens.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (card.done)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child:
                    Icon(Icons.check_circle, size: 14, color: AppTokens.success),
              ),
            Expanded(
              child: Text(card.title,
                  style: TextStyle(
                    color: card.done ? c.textMuted : c.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    decoration: card.done ? TextDecoration.lineThrough : null,
                  )),
            ),
          ]),
          if (card.priority != null ||
              card.tenant != null ||
              card.labels.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s8),
            Wrap(
              spacing: AppTokens.s4,
              runSpacing: AppTokens.s4,
              children: [
                if (card.priority != null)
                  ScPill.colored(context.tr(card.priority!).toUpperCase(),
                      _priorityColor(card.priority)),
                if (card.tenant != null) ScPill(card.tenant!),
                for (final l in card.labels) ScPill(l),
              ],
            ),
          ],
          if (card.childTotal > 0) ...[
            const SizedBox(height: AppTokens.s8),
            ScProgress(
              value: card.childDone / card.childTotal,
              trailing: '${card.childDone}/${card.childTotal}',
            ),
          ],
          const SizedBox(height: AppTokens.s8),
          Row(children: [
            Text('#${card.id}',
                style: scMono(size: 10.5, color: c.textMuted)),
            const SizedBox(width: AppTokens.s8),
            if (blocked) ...[
              const Icon(Icons.lock_outline, size: 12, color: AppTokens.danger),
              Text(' ${card.openDeps}',
                  style:
                      const TextStyle(fontSize: 11, color: AppTokens.danger)),
              const SizedBox(width: AppTokens.s8),
            ],
            if (card.commentCount > 0) ...[
              Icon(Icons.chat_bubble_outline, size: 12, color: c.textMuted),
              Text(' ${card.commentCount}',
                  style: TextStyle(fontSize: 11, color: c.textMuted)),
            ],
            const Spacer(),
            if ((card.assignee ?? '').isNotEmpty)
              Tooltip(
                message: card.assignee!,
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: _avatarColor(card.assignee!),
                  child: Text(_initials(card.assignee!),
                      style:
                          const TextStyle(fontSize: 9, color: Colors.white)),
                ),
              ),
          ]),
        ],
      ),
    );
  }
}

class _AddCardTile extends ConsumerStatefulWidget {
  const _AddCardTile({required this.boardId, required this.columnId});
  final int boardId;
  final int columnId;

  @override
  ConsumerState<_AddCardTile> createState() => _AddCardTileState();
}

class _AddCardTileState extends ConsumerState<_AddCardTile> {
  bool _editing = false;
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _commit() async {
    final t = _ctl.text.trim();
    setState(() => _editing = false);
    _ctl.clear();
    if (t.isNotEmpty) {
      await ref.read(kanbanApiProvider).addCard(widget.boardId, widget.columnId, t);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) {
      return Align(
        alignment: Alignment.centerLeft,
        child: ScButton(
          size: ScButtonSize.sm,
          variant: ScButtonVariant.ghost,
          onPressed: () => setState(() => _editing = true),
          icon: Icons.add,
          label: context.tr('Add card'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(AppTokens.s4),
      child: TextField(
        controller: _ctl,
        autofocus: true,
        decoration: InputDecoration(hintText: context.tr('Card title…')),
        onSubmitted: (_) => _commit(),
        onTapOutside: (_) => _commit(),
      ),
    );
  }
}

const _columnRoles = [
  ('custom', 'Custom'),
  ('triage', 'Triage'),
  ('todo', 'Todo'),
  ('ready', 'Ready'),
  ('in_progress', 'In Progress'),
  ('blocked', 'Blocked'),
  ('done', 'Done'),
];

Future<void> _showAddColumnDialog(
    BuildContext context, WidgetRef ref, int boardId) async {
  final ctl = TextEditingController();
  String role = 'custom';
  final ok = await showDialog<bool>(
    context: context,
    builder: (dctx) => StatefulBuilder(
      builder: (dctx, setSt) => AlertDialog(
        backgroundColor: dctx.colors.surface,
        title: Text(dctx.tr('New column')),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctl,
              autofocus: true,
              decoration: InputDecoration(labelText: dctx.tr('Title')),
              onSubmitted: (_) => Navigator.pop(dctx, true),
            ),
            const SizedBox(height: AppTokens.s12),
            DropdownButtonFormField<String>(
              initialValue: role,
              decoration: InputDecoration(labelText: dctx.tr('Type')),
              items: [
                for (final (key, label) in _columnRoles)
                  DropdownMenuItem(value: key, child: Text(dctx.tr(label))),
              ],
              onChanged: (v) => setSt(() => role = v ?? 'custom'),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: Text(dctx.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text(dctx.tr('Add'))),
        ],
      ),
    ),
  );
  if (ok == true && ctl.text.trim().isNotEmpty) {
    await ref
        .read(kanbanApiProvider)
        .addColumn(boardId, ctl.text.trim(), role: role);
  }
}

Future<void> _showAiTaskDialog(
    BuildContext context, WidgetRef ref, int boardId) async {
  final ctl = TextEditingController();
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (dctx) => AlertDialog(
      backgroundColor: dctx.colors.surface,
      title: Text('✨ ${dctx.tr('AI Task')}'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
              dctx.tr(
                  'Describe the request — AI will break it down into tasks and add them to the board to run.'),
              style: TextStyle(
                  color: dctx.colors.textMuted, fontSize: 12)),
          const SizedBox(height: AppTokens.s12),
          TextField(
            controller: ctl,
            autofocus: true,
            maxLines: 4,
            decoration: InputDecoration(
                labelText: dctx.tr('Request'),
                hintText: dctx.tr('e.g. Write a Q3 market analysis report…')),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(dctx.tr('Cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(dctx.tr('Generate'))),
      ],
    ),
  );
  if (ok == true && ctl.text.trim().isNotEmpty) {
    messenger.showSnackBar(
        SnackBar(content: Text(L10n.global.t('AI breaking the task down…'))));
    try {
      await ref.read(kanbanApiProvider).generateBoard(
            ctl.text.trim(),
            boardId: boardId,
          );
      messenger.clearSnackBars();
      messenger.showSnackBar(
          SnackBar(content: Text(L10n.global.t('Tasks added to the board'))));
    } catch (e) {
      messenger.clearSnackBars();
      messenger.showSnackBar(SnackBar(
          content: Text(L10n.global.tArgs('AI failed: {e}', {'e': e}))));
    }
  }
}

// ── Card detail panel ─────────────────────────────────────────────────────
/// The selected card, beside the columns: what the card says, its properties,
/// the worker's notes, and the actions on it.
class _CardPanel extends ConsumerStatefulWidget {
  const _CardPanel(
      {super.key, required this.boardId, required this.cardId});
  final int boardId;
  final int cardId;

  @override
  ConsumerState<_CardPanel> createState() => _CardPanelState();
}

class _CardPanelState extends ConsumerState<_CardPanel> {
  void _close() => ref.read(_selectedCardProvider.notifier).state = null;

  final _commentCtl = TextEditingController();

  @override
  void dispose() {
    _commentCtl.dispose();
    super.dispose();
  }

  Future<String?> _prompt(String title, {String hint = ''}) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: dctx.colors.surface,
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: ctl,
            autofocus: true,
            maxLines: 3,
            decoration: InputDecoration(hintText: hint),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: Text(dctx.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text(dctx.tr('OK'))),
        ],
      ),
    );
    return ok == true ? ctl.text.trim() : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final detail = ref.watch(kanbanCardDetailProvider(widget.cardId));
    final cols = ref
            .watch(kanbanColumnsProvider(widget.boardId))
            .valueOrNull ??
        const <KanbanColumn>[];
    final api = ref.read(kanbanApiProvider);
    final boards = ref.watch(kanbanBoardsProvider).valueOrNull ?? const [];
    final board = boards.where((b) => b.id == widget.boardId).firstOrNull;
    final repo =
        (board?.effectiveWorkspaceDir ?? board?.workspaceDir ?? '').trim();

    return Container(
      width: 360,
      margin: const EdgeInsets.only(
          left: AppTokens.s12, right: AppTokens.s24, bottom: AppTokens.s16),
      child: ScCard(
        padding: EdgeInsets.zero,
        child: detail.when(
          loading: () => const SizedBox(
              height: 200, child: Center(child: CircularProgressIndicator())),
          error: (e, _) =>
              Padding(padding: const EdgeInsets.all(24), child: Text('$e')),
          data: (d) {
            final card = d.card;
            final col = cols.where((x) => x.id == card.columnId).firstOrNull;
            final isBlockedCol = col?.role == 'blocked';
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // header
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppTokens.s16, AppTokens.s16, AppTokens.s8, 0),
                  child: Row(children: [
                    if (col != null)
                      Flexible(
                          child: ScPill.colored(col.title, _columnColor(col))),
                    const SizedBox(width: AppTokens.s8),
                    Text('#${card.id}',
                        style: scMono(size: 12, color: c.textMuted)),
                    const Spacer(),
                    ScButton.icon(
                        size: ScButtonSize.sm,
                        variant: ScButtonVariant.ghost,
                        tooltip: context.tr('Close'),
                        onPressed: _close,
                        icon: Icons.close),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppTokens.s16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(card.title,
                            style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: AppTokens.s12),
                        if (card.description.isNotEmpty) ...[
                          AppMarkdown(card.description),
                          const SizedBox(height: AppTokens.s12),
                        ],
                        // properties
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _PropDropdown(
                              label: context.tr('Column'),
                              value: '${card.columnId}',
                              items: [
                                for (final k in cols)
                                  MapEntry('${k.id}', k.title)
                              ],
                              onChanged: (v) => api.moveCard(
                                  widget.boardId, card.id, int.parse(v)),
                            ),
                            _PropDropdown(
                              label: context.tr('Priority'),
                              value: card.priority ?? '',
                              items: [
                                const MapEntry('', '—'),
                                for (final p in _priorities)
                                  MapEntry(p, context.tr(p))
                              ],
                              onChanged: (v) => api.updateCard(widget.boardId,
                                  card.id, {'priority': v.isEmpty ? null : v}),
                            ),
                            _AssigneeField(
                              value: card.assignee ?? '',
                              onChanged: (v) => api.updateCard(widget.boardId,
                                  card.id, {'assignee': v.isEmpty ? null : v}),
                            ),
                            _PropText(
                              label: context.tr('Labels (a, b)'),
                              value: card.labels.join(', '),
                              onSubmit: (v) => api.updateCard(
                                  widget.boardId, card.id, {
                                'labels': v
                                    .split(',')
                                    .map((s) => s.trim())
                                    .where((s) => s.isNotEmpty)
                                    .toList()
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppTokens.s4),
                        Text(
                          context.tr(
                              'Tip: the special "worktree" label runs this card in an isolated git branch.'),
                          style: TextStyle(color: c.textMuted, fontSize: 11),
                        ),
                        const SizedBox(height: AppTokens.s12),
                        Wrap(
                            spacing: AppTokens.s8,
                            runSpacing: AppTokens.s8,
                            children: [
                          ScButton(
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              messenger.showSnackBar(SnackBar(
                                  content: Text(
                                      context.tr('AI breaking the task down…'))));
                              try {
                                await api.breakdownCard(
                                    widget.boardId, card.id);
                              } catch (e) {
                                messenger.showSnackBar(SnackBar(
                                    content: Text(L10n.global
                                        .tArgs('AI failed: {e}', {'e': e}))));
                              }
                            },
                            icon: Icons.auto_awesome,
                            label: context.tr('Break down (AI)'),
                          ),
                          ScButton(
                            variant: ScButtonVariant.primary,
                            icon: Icons.check,
                            label: context.tr('Complete'),
                            onPressed: () async {
                              final s = await _prompt(
                                  context.tr('Complete — summary (optional)'));
                              if (s == null) return;
                              await api.completeCard(
                                  widget.boardId, card.id, s);
                            },
                          ),
                          if (isBlockedCol)
                            ScButton(
                              icon: Icons.play_arrow,
                              label: context.tr('Unblock'),
                              onPressed: () async {
                                await api.unblockCard(widget.boardId, card.id);
                              },
                            )
                          else
                            ScButton(
                              variant: ScButtonVariant.danger,
                              icon: Icons.block,
                              label: context.tr('Block'),
                              onPressed: () async {
                                final r =
                                    await _prompt(context.tr('Block — reason'));
                                if (r == null) return;
                                await api.blockCard(
                                    widget.boardId, card.id, r);
                              },
                            ),
                          ScButton(
                            variant: ScButtonVariant.danger,
                            icon: Icons.delete_outline,
                            label: context.tr('Delete'),
                            onPressed: () async {
                              await api.deleteCard(widget.boardId, card.id);
                              if (mounted) _close();
                            },
                          ),
                        ]),
                        if (d.links.isNotEmpty) ...[
                          const SizedBox(height: AppTokens.s12),
                          Text(context.tr('Dependencies'),
                              style: TextStyle(
                                  color: c.textSecondary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                          const SizedBox(height: AppTokens.s4),
                          for (final l in d.links)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                l.childId == card.id
                                    ? '${context.trArgs('⛔ blocked by: {title}', {
                                        'title': l.parentTitle
                                      })}${l.parentDone ? ' ✓' : ''}'
                                    : '${context.trArgs('→ blocks: {title}', {
                                        'title': l.childTitle
                                      })}${l.childDone ? ' ✓' : ''}',
                                style: TextStyle(
                                    color: c.textSecondary, fontSize: 12),
                              ),
                            ),
                        ],
                        const SizedBox(height: AppTokens.s12),
                        Text(
                            context.trArgs('Comments ({n})',
                                {'n': d.comments.length}),
                            style: TextStyle(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w700,
                                fontSize: 12)),
                        const SizedBox(height: AppTokens.s4),
                        for (final m in d.comments) _CommentTile(m: m),
                        WorktreePanel(
                          cardId: card.id,
                          repo: repo.isEmpty ? null : repo,
                          cardTitle: card.title,
                        ),
                        const SizedBox(height: AppTokens.s8),
                        Row(children: [
                          Expanded(
                            child: TextField(
                              controller: _commentCtl,
                              decoration: InputDecoration(
                                  hintText: context.tr('Add a note…')),
                              onSubmitted: (_) => _sendComment(api),
                            ),
                          ),
                          const SizedBox(width: AppTokens.s8),
                          ScButton(
                              variant: ScButtonVariant.primary,
                              onPressed: () => _sendComment(api),
                              label: context.tr('Send')),
                        ]),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _sendComment(KanbanApi api) async {
    final t = _commentCtl.text.trim();
    if (t.isEmpty) return;
    _commentCtl.clear();
    await api.comment(widget.boardId, widget.cardId, t);
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.m});
  final KanbanComment m;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = switch (m.kind) {
      'complete' => AppTokens.success,
      'block' => AppTokens.danger,
      'unblock' => AppTokens.brand,
      _ => c.border,
    };
    final when = m.createdAt > 0
        ? DateFormat('dd/MM HH:mm')
            .format(DateTime.fromMillisecondsSinceEpoch(m.createdAt * 1000))
        : '';
    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.s6),
      padding: const EdgeInsets.all(AppTokens.s8),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(m.author,
              style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
          if (m.kind != 'comment') ...[
            const SizedBox(width: AppTokens.s6),
            ScPill(context.tr(m.kind)),
          ],
          const Spacer(),
          Text(when, style: TextStyle(color: c.textMuted, fontSize: 10)),
        ]),
        const SizedBox(height: 2),
        Text(m.body, style: TextStyle(color: c.textSecondary, fontSize: 12)),
      ]),
    );
  }
}

// ── Small property editors ────────────────────────────────────────────────
class _PropDropdown extends StatelessWidget {
  const _PropDropdown(
      {required this.label,
      required this.value,
      required this.items,
      required this.onChanged});
  final String label;
  final String value;
  final List<MapEntry<String, String>> items;
  final void Function(String) onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: c.textMuted, fontSize: 11)),
        DropdownButton<String>(
          value: items.any((e) => e.key == value) ? value : items.first.key,
          isExpanded: true,
          isDense: true,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: c.textPrimary, fontSize: 13),
          underline: Divider(color: c.border, height: 1),
          items: [
            for (final e in items)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ]),
    );
  }
}

class _PropText extends StatefulWidget {
  const _PropText(
      {required this.label, required this.value, required this.onSubmit});
  final String label;
  final String value;
  final void Function(String) onSubmit;

  @override
  State<_PropText> createState() => _PropTextState();
}

class _PropTextState extends State<_PropText> {
  late final _ctl = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.label, style: TextStyle(color: c.textMuted, fontSize: 11)),
        TextField(
          controller: _ctl,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 13),
          decoration: const InputDecoration(isDense: true),
          onSubmitted: widget.onSubmit,
          onTapOutside: (_) {
            if (_ctl.text != widget.value) widget.onSubmit(_ctl.text);
          },
        ),
      ]),
    );
  }
}

/// Assignee picker: choose a worker profile/persona. Empty = default profile.
/// If the card already carries an assignee that isn't a known persona, it is
/// kept as an extra option so it isn't silently dropped.
class _AssigneeField extends ConsumerWidget {
  const _AssigneeField({required this.value, required this.onChanged});
  final String value;
  final void Function(String) onChanged;

  static const _defaultKey = '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final profiles = ref.watch(workerProfilesProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.tr('Assignee (worker profile)'),
            style: TextStyle(color: c.textMuted, fontSize: 11)),
        profiles.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => _fallbackText(context),
          data: (list) {
            final names = <String>{for (final p in list) p.name};
            final options = <String>[
              _defaultKey,
              ...names,
              if (value.isNotEmpty && !names.contains(value)) value,
            ];
            return DropdownButton<String>(
              value: options.contains(value) ? value : _defaultKey,
              isExpanded: true,
              isDense: true,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: c.textPrimary, fontSize: 13),
              underline: Divider(color: c.border, height: 1),
              items: [
                for (final o in options)
                  DropdownMenuItem(
                    value: o,
                    child: Text(
                      o.isEmpty ? context.tr('— default profile —') : o,
                      style: o.isEmpty
                          ? TextStyle(color: c.textMuted, fontStyle: FontStyle.italic)
                          : null,
                    ),
                  ),
              ],
              onChanged: (v) => onChanged(v ?? _defaultKey),
            );
          },
        ),
      ]),
    );
  }

  Widget _fallbackText(BuildContext context) {
    final ctl = TextEditingController(text: value);
    return TextField(
      controller: ctl,
      decoration: const InputDecoration(isDense: true),
      onSubmitted: onChanged,
      onTapOutside: (_) {
        if (ctl.text != value) onChanged(ctl.text);
      },
    );
  }
}
