import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/features/cognitive/cognitive_graph.dart';
import 'package:senclaw_desktop/theme/tokens.dart';

void main() {
  testWidgets('explorer shows filter card, kind counts and empty detail',
      (tester) async {
    const g = Subgraph([
      GraphNode('a', 'entity', 'Alpha', 'first'),
      GraphNode('b', 'summary', 'Beta', ''),
    ], [
      GraphEdge('a', 'b', 'mentions', 0.5, 0, false),
    ], true);
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [cogFullGraphProvider.overrideWith((ref, p) async => g)],
      child: MaterialApp(
        theme: ThemeData(extensions: const [AppColors.dark]),
        home: Scaffold(body: CogGraphExplorer(onNodeTap: (_) {})),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('KIND'), findsOneWidget);
    expect(find.text('entity'), findsOneWidget);
    expect(find.text('Graph truncated'), findsOneWidget);
    expect(find.text('Select a node to see its details'), findsOneWidget);
  });
}
