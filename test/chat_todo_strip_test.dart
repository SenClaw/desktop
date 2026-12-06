// The chat's todo strip and the live thinking line's todo chip: both read the
// `agent:todos` list of the open chat and say which item the agent is on.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/core/transport/connection.dart';
import 'package:senclaw_desktop/features/chat/agents_provider.dart';
import 'package:senclaw_desktop/features/chat/todo_strip.dart';
import 'package:senclaw_desktop/features/dock/right_dock.dart';
import 'package:senclaw_desktop/features/dock/todos_provider.dart';
import 'package:senclaw_desktop/theme/app_theme.dart';

import 'support/fake_ws.dart';

const _jid = 'web:chat-1';

Map<String, dynamic> _todosEvent(String jid) => {
      'type': 'agent:todos',
      'agentJid': jid,
      'todos': [
        {'content': 'Read the failing test', 'status': 'completed'},
        {
          'content': 'Fix parser off-by-one',
          'status': 'in_progress',
          'activeForm': 'Fixing parser off-by-one',
        },
        {'content': 'Run cargo test', 'status': 'pending'},
      ],
    };

Future<(FakeWs, ProviderContainer)> _pump(
    WidgetTester tester, Widget child) async {
  final ws = FakeWs();
  final container = ProviderContainer(overrides: [
    wsClientProvider.overrideWithValue(ws),
  ]);
  addTearDown(container.dispose);
  container.read(selectedJidProvider.notifier).state = _jid;
  // Start listening before the event is played.
  container.read(agentTodosProvider);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
        theme: AppTheme.dark(), home: Scaffold(body: Column(children: [child]))),
  ));
  return (ws, container);
}

/// A played event reaches the notifier in a microtask; the rebuild it causes
/// lands on the frame after.
Future<void> _deliver(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  test('currentTodo picks the running item, else the first one waiting', () {
    const a = AgentTodo('a', 'completed', '');
    const b = AgentTodo('b', 'pending', '');
    const c = AgentTodo('c', 'in_progress', '');
    expect(currentTodo([a, b, c])!.$1, 3);
    expect(currentTodo([a, b])!.$2.content, 'b');
    expect(currentTodo([a]), isNull);
  });

  testWidgets('the strip is hidden until the chat has todos, then shows them',
      (tester) async {
    final (ws, _) = await _pump(tester, const ChatTodoStrip(jid: _jid));
    expect(find.byKey(const ValueKey('chat-todo-strip')), findsNothing);

    ws.emit(_todosEvent('web:other-chat'));
    await _deliver(tester);
    expect(find.byKey(const ValueKey('chat-todo-strip')), findsNothing);

    ws.emit(_todosEvent(_jid));
    await _deliver(tester);
    expect(find.text('Todo 1/3'), findsOneWidget);
    expect(find.text('2. Fixing parser off-by-one'), findsOneWidget);
    expect(find.text('3. Run cargo test'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chat-todo-strip')));
    await tester.pump();
    expect(find.text('1. Read the failing test'), findsOneWidget);
    expect(find.text('3. Run cargo test'), findsOneWidget);
  });

  testWidgets('Open in Activity shows the dock on its Activity tab',
      (tester) async {
    final (ws, container) = await _pump(tester, const ChatTodoStrip(jid: _jid));
    container.read(dockTabProvider.notifier).state = 4;
    ws.emit(_todosEvent(_jid));
    await _deliver(tester);
    await tester.tap(find.byKey(const ValueKey('chat-todo-strip')));
    await tester.pump();
    await tester.tap(find.text('Open in Activity'));
    expect(container.read(dockTabProvider), 0);
    expect(container.read(dockVisibleProvider), isTrue);
  });

  testWidgets('the live chip names the item the agent is on', (tester) async {
    final (ws, _) = await _pump(tester, const LiveTodoChip());
    expect(find.textContaining('Todo'), findsNothing);
    ws.emit(_todosEvent(_jid));
    await _deliver(tester);
    expect(find.text('Todo 2/3 · Fixing parser off-by-one'), findsOneWidget);
  });
}
