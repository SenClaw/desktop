import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../theme/tokens.dart';
import '../dock/right_dock.dart' show dockTabProvider, dockVisibleProvider;
import '../dock/todo_group.dart' show TodoPhase, todoPhase;
import '../dock/todos_provider.dart';
import '../file_pane/file_pane_provider.dart' show filePaneProvider;
import 'agents_provider.dart' show selectedJidProvider;
import 'mini_chat_screen.dart' show subWindowIdProvider;

/// The todo the agent is on: the one in progress, else the first not done.
/// Returns its 1-based position too, or null when every item is done.
(int, AgentTodo)? currentTodo(List<AgentTodo> todos) {
  for (var i = 0; i < todos.length; i++) {
    if (todoPhase(todos[i]) == TodoPhase.running) return (i + 1, todos[i]);
  }
  for (var i = 0; i < todos.length; i++) {
    if (todoPhase(todos[i]) == TodoPhase.waiting) return (i + 1, todos[i]);
  }
  return null;
}

String _label(AgentTodo t) =>
    todoPhase(t) == TodoPhase.running && t.activeForm.isNotEmpty
    ? t.activeForm
    : t.content;

/// This chat's agent todo list (TodoWrite) above the composer: how far along
/// it is and what it is on, opening into every item. The same list the dock's
/// Activity tab shows, from the same `agent:todos` events; hidden while the
/// agent has none.
class ChatTodoStrip extends ConsumerStatefulWidget {
  const ChatTodoStrip({super.key, required this.jid});
  final String jid;

  @override
  ConsumerState<ChatTodoStrip> createState() => _ChatTodoStripState();
}

class _ChatTodoStripState extends ConsumerState<ChatTodoStrip> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final todos = ref.watch(agentTodosProvider)[widget.jid] ?? const [];
    if (todos.isEmpty) return const SizedBox.shrink();
    final done = todos.where((t) => todoPhase(t) == TodoPhase.done).length;
    final cur = currentTodo(todos);
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppTokens.s24,
        0,
        AppTokens.s24,
        AppTokens.s6,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('chat-todo-strip'),
            borderRadius: BorderRadius.circular(AppTokens.rMd),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.s12,
                vertical: AppTokens.s8,
              ),
              child: Row(
                children: [
                  Icon(Icons.checklist, size: 15, color: c.accent),
                  const SizedBox(width: AppTokens.s8),
                  Text(
                    context.trArgs('Todo {done}/{total}', {
                      'done': done,
                      'total': todos.length,
                    }),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppTokens.s8),
                  Expanded(
                    child: Text(
                      cur == null
                          ? context.tr('All done')
                          : '${cur.$1}. ${_label(cur.$2)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textSecondary, fontSize: 12.5),
                    ),
                  ),
                  SizedBox(
                    width: 64,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: done / todos.length,
                        minHeight: 4,
                        backgroundColor: c.border,
                        color: c.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTokens.s8),
                  Icon(
                    _open ? Icons.expand_more : Icons.expand_less,
                    size: 16,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            Container(height: 1, color: c.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.s12,
                AppTokens.s8,
                AppTokens.s12,
                AppTokens.s4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < todos.length; i++)
                    _TodoLine(index: i + 1, todo: todos[i]),
                  // The mini window has no dock to open.
                  if (ref.watch(subWindowIdProvider) == null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          // An open file takes the dock's place; close it so
                          // the dock shows, as the dock toggle does.
                          ref
                              .read(filePaneProvider(widget.jid).notifier)
                              .hide();
                          ref.read(dockTabProvider.notifier).state = 0;
                          ref.read(dockVisibleProvider.notifier).state = true;
                        },
                        child: Text(context.tr('Open in Activity')),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TodoLine extends StatelessWidget {
  const _TodoLine({required this.index, required this.todo});
  final int index;
  final AgentTodo todo;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final phase = todoPhase(todo);
    final (icon, color) = switch (phase) {
      TodoPhase.done => (Icons.check_circle, AppTokens.success),
      TodoPhase.running => (Icons.play_circle_fill, c.accent),
      TodoPhase.waiting => (Icons.radio_button_unchecked, c.textMuted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: AppTokens.s8),
          Expanded(
            child: Text(
              '$index. ${_label(todo)}',
              style: TextStyle(
                color: phase == TodoPhase.done ? c.textMuted : c.textPrimary,
                fontSize: 12.5,
                fontWeight: phase == TodoPhase.running
                    ? FontWeight.w600
                    : FontWeight.w400,
                decoration: phase == TodoPhase.done
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Todo 2/3 · item" on the thinking line that is streaming now: which todo
/// the agent is reasoning about. Only on the live line — a finished line has no
/// record yet of which todo it served, so it shows none rather than today's.
class LiveTodoChip extends ConsumerWidget {
  const LiveTodoChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final jid = ref.watch(selectedJidProvider);
    final todos = jid == null
        ? const <AgentTodo>[]
        : ref.watch(agentTodosProvider)[jid] ?? const [];
    final cur = currentTodo(todos);
    if (cur == null) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s8,
        vertical: 1,
      ),
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(AppTokens.rFull),
      ),
      child: Text(
        context.trArgs('Todo {n}/{total} · {item}', {
          'n': cur.$1,
          'total': todos.length,
          'item': _label(cur.$2),
        }),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.accent, fontSize: 11.5),
      ),
    );
  }
}

/// "Todo 2/3" in the chat header: the agent's progress at a glance. Opens the
/// dock's Activity tab, where the whole list is. Hidden while there is none
/// and in the mini window, which has no dock.
class ChatTodoChip extends ConsumerWidget {
  const ChatTodoChip({super.key, required this.jid});
  final String jid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final todos = ref.watch(agentTodosProvider)[jid] ?? const <AgentTodo>[];
    if (todos.isEmpty || ref.watch(subWindowIdProvider) != null) {
      return const SizedBox.shrink();
    }
    final done = todos.where((t) => todoPhase(t) == TodoPhase.done).length;
    return Padding(
      padding: const EdgeInsets.only(right: AppTokens.s8),
      child: InkWell(
        key: const ValueKey('chat-todo-chip'),
        borderRadius: BorderRadius.circular(AppTokens.rFull),
        onTap: () {
          ref.read(filePaneProvider(jid).notifier).hide();
          ref.read(dockTabProvider.notifier).state = 0;
          ref.read(dockVisibleProvider.notifier).state = true;
        },
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.s8, vertical: 2),
          decoration: BoxDecoration(
            color: c.accentSoft,
            borderRadius: BorderRadius.circular(AppTokens.rFull),
          ),
          child: Text(
            context.trArgs('Todo {done}/{total}',
                {'done': done, 'total': todos.length}),
            style: TextStyle(
                color: c.accent, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
