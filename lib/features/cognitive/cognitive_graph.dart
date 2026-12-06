import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_graph_view/flutter_graph_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/l10n.dart';
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
import 'cognitive_screen.dart' show cogSpaceProvider;

// ── Models ────────────────────────────────────────────────────────────────
class GraphNode {
  final String id;
  final String kind;
  final String name;
  final String summary;
  const GraphNode(this.id, this.kind, this.name, this.summary);
  factory GraphNode.fromJson(Map<String, dynamic> j) => GraphNode(
        '${j['id'] ?? ''}',
        '${j['kind'] ?? ''}',
        '${j['name'] ?? j['label'] ?? ''}',
        '${j['summary'] ?? ''}',
      );
}

class GraphEdge {
  final String src;
  final String dst;
  final String predicate;
  final double strength;
  final int tier;
  final bool inferred;
  const GraphEdge(
      this.src, this.dst, this.predicate, this.strength, this.tier, this.inferred);
  factory GraphEdge.fromJson(Map<String, dynamic> j) => GraphEdge(
        '${j['src'] ?? ''}',
        '${j['dst'] ?? ''}',
        '${j['predicate'] ?? ''}',
        (j['strength'] as num?)?.toDouble() ?? 1.0,
        (j['tier'] as num?)?.toInt() ?? 0,
        j['inferred'] == true,
      );
}

class Subgraph {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final bool truncated;
  const Subgraph(this.nodes, this.edges, this.truncated);
}

/// BFS subgraph around a seed node (GET /api/cognitive/subgraph).
final cogSubgraphProvider =
    FutureProvider.family<Subgraph, String>((ref, seed) async {
  final r = await ref.read(apiClientProvider).get('/api/cognitive/subgraph',
      query: {'seed': seed, 'hops': '2', 'limit': '60'});
  final m = r is Map ? r : const {};
  return _parseSubgraph(m);
});

/// Full-graph provider — GET /api/cognitive/full-graph with connected_only
/// and include_chunks toggles. Parameterized by a record.
typedef FullGraphParams = ({bool connectedOnly, bool includeChunks});

final cogFullGraphProvider =
    FutureProvider.family<Subgraph, FullGraphParams>((ref, params) async {
  // The graph view honors the same knowledge-space switcher as the Data
  // list — watching here refetches automatically when the space changes.
  final space = ref.watch(cogSpaceProvider);
  final r = await ref.read(apiClientProvider).get('/api/cognitive/full-graph',
      query: {
        'node_limit': '2000',
        'edge_limit': '5000',
        'include_chunks': params.includeChunks ? 'true' : 'false',
        'connected_only': params.connectedOnly ? 'true' : 'false',
        if (space != null && space.isNotEmpty) 'space': space,
      });
  final m = r is Map ? r : const {};
  return _parseSubgraph(m);
});

Subgraph _parseSubgraph(Map m) {
  final nodes = ((m['nodes'] as List?) ?? const [])
      .whereType<Map>()
      .map((e) => GraphNode.fromJson(e.cast<String, dynamic>()))
      .toList();
  final edges = ((m['edges'] as List?) ?? const [])
      .whereType<Map>()
      .map((e) => GraphEdge.fromJson(e.cast<String, dynamic>()))
      .toList();
  return Subgraph(nodes, edges, m['truncated'] == true);
}

const Map<String, Color> _kindColors = {
  'entity': Color(0xFF5BBFE8),
  'chunk': Color(0xFF9CA3AF),
  'summary': Color(0xFF10B981),
  'custom': Color(0xFFF59E0B),
};
Color _kindColor(String k) => _kindColors[k] ?? const Color(0xFF9CA3AF);

// ── CogGraphView — seed-based subgraph (used in data tab) ────────────────
class CogGraphView extends ConsumerWidget {
  const CogGraphView(
      {super.key, required this.seedId, required this.onNodeTap});
  final String seedId;
  final void Function(GraphNode) onNodeTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sub = ref.watch(cogSubgraphProvider(seedId));
    return sub.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
          child: Text(context.trArgs('Graph error: {err}', {'err': e}),
              style: const TextStyle(color: AppTokens.danger))),
      data: (g) => g.nodes.length < 2
          ? Center(
              child: Text(context.tr('Not enough connected nodes to graph'),
                  style: TextStyle(color: c.textMuted, fontSize: 12)))
          : _GraphCanvas(
              graph: g,
              focusId: seedId,
              onNodeTap: onNodeTap,
              searchText: '',
            ),
    );
  }
}

// ── CogGraphExplorer — full graph with filter / canvas / detail columns ──
class CogGraphExplorer extends ConsumerStatefulWidget {
  const CogGraphExplorer({super.key, required this.onNodeTap});
  final void Function(GraphNode) onNodeTap;
  @override
  ConsumerState<CogGraphExplorer> createState() => _CogGraphExplorerState();
}

class _CogGraphExplorerState extends ConsumerState<CogGraphExplorer> {
  bool _connectedOnly = true;
  bool _includeChunks = false;
  String _search = '';
  String? _kindFilter;
  GraphNode? _focusNode;

  @override
  Widget build(BuildContext context) {
    final params = (connectedOnly: _connectedOnly, includeChunks: _includeChunks);
    final sub = ref.watch(cogFullGraphProvider(params));

    return sub.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
          child: Text(context.trArgs('Graph error: {err}', {'err': e}),
              style: const TextStyle(color: AppTokens.danger))),
      data: (g) {
        final c = context.colors;
        final kindCounts = <String, int>{};
        for (final n in g.nodes) {
          kindCounts[n.kind] = (kindCounts[n.kind] ?? 0) + 1;
        }
        final filter =
            kindCounts.containsKey(_kindFilter) ? _kindFilter : null;
        final shown = filter == null ? g : _filtered(g, filter);
        final focusEdges = _focusNode == null
            ? <GraphEdge>[]
            : g.edges
                .where((e) =>
                    e.src == _focusNode!.id || e.dst == _focusNode!.id)
                .toList();

        return Padding(
          padding: const EdgeInsets.all(AppTokens.s12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 220,
                child: _FilterCard(
                  search: _search,
                  onSearch: (v) => setState(() => _search = v),
                  kindCounts: kindCounts,
                  kindFilter: filter,
                  onKind: (k) => setState(
                      () => _kindFilter = _kindFilter == k ? null : k),
                  connectedOnly: _connectedOnly,
                  onConnected: (v) => setState(() => _connectedOnly = v),
                  includeChunks: _includeChunks,
                  onChunks: (v) => setState(() => _includeChunks = v),
                  onRefresh: () =>
                      ref.invalidate(cogFullGraphProvider(params)),
                ),
              ),
              const SizedBox(width: AppTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.sidebar,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.border, width: 0.5),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: shown.nodes.length < 2
                            ? Center(
                                child: Text(context.tr('No graph data yet'),
                                    style: TextStyle(
                                        color: c.textMuted, fontSize: 12)))
                            : _GraphCanvas(
                                key: ValueKey('${filter ?? ''}|$params'),
                                graph: shown,
                                focusId: _focusNode?.id ?? '',
                                onNodeTap: (n) => setState(() => _focusNode =
                                    _focusNode?.id == n.id ? null : n),
                                searchText: _search,
                              ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        Text(
                            '${context.trArgs('{n} nodes', {'n': g.nodes.length})} · '
                            '${context.trArgs('{n} edges', {'n': g.edges.length})}',
                            style:
                                TextStyle(fontSize: 11, color: c.textMuted)),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(context.tr('Drag to move · scroll to zoom'),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11, color: c.textMuted)),
                        ),
                        if (g.truncated) ...[
                          const Spacer(),
                          Text(context.tr('Graph truncated'),
                              style: const TextStyle(
                                  fontSize: 11, color: AppTokens.warning)),
                        ],
                      ]),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTokens.s12),
              SizedBox(
                width: 280,
                child: _DetailPanel(
                  node: _focusNode,
                  edges: focusEdges,
                  allNodes: g.nodes,
                  onNodeTap: (n) => setState(() => _focusNode = n),
                  onOpenData: widget.onNodeTap,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Subgraph _filtered(Subgraph g, String kind) {
    final nodes = g.nodes.where((n) => n.kind == kind).toList();
    final ids = {for (final n in nodes) n.id};
    final edges =
        g.edges.where((e) => ids.contains(e.src) && ids.contains(e.dst));
    return Subgraph(nodes, edges.toList(), g.truncated);
  }
}

BoxDecoration _cardDecoration(AppColors c) => BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: c.border, width: 0.5),
    );

// ── Filter card (left) ───────────────────────────────────────────────────
class _FilterCard extends StatelessWidget {
  const _FilterCard({
    required this.search,
    required this.onSearch,
    required this.kindCounts,
    required this.kindFilter,
    required this.onKind,
    required this.connectedOnly,
    required this.onConnected,
    required this.includeChunks,
    required this.onChunks,
    required this.onRefresh,
  });
  final String search;
  final ValueChanged<String> onSearch;
  final Map<String, int> kindCounts;
  final String? kindFilter;
  final ValueChanged<String> onKind;
  final bool connectedOnly;
  final ValueChanged<bool> onConnected;
  final bool includeChunks;
  final ValueChanged<bool> onChunks;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(context.tr(t).toUpperCase(),
              style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted)),
        );
    Widget toggle(String label, bool v, ValueChanged<bool> on) => Row(
          children: [
            Expanded(
                child: Text(context.tr(label),
                    style: TextStyle(fontSize: 12, color: c.textPrimary))),
            SizedBox(
              height: 24,
              child: Switch(
                value: v,
                onChanged: on,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(c),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 32,
              child: TextField(
                style: TextStyle(fontSize: 12, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: context.tr('Search nodes…'),
                  hintStyle: TextStyle(fontSize: 12, color: c.textMuted),
                  prefixIcon: Icon(Icons.search, size: 14, color: c.textMuted),
                  prefixIconConstraints: const BoxConstraints(minWidth: 30),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: BorderSide(color: c.border)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                      borderSide: BorderSide(color: c.border)),
                ),
                onChanged: onSearch,
              ),
            ),
            heading('Kind'),
            for (final kv in kindCounts.entries)
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => onKind(kv.key),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: kindFilter == kv.key
                        ? c.accent.withValues(alpha: 0.16)
                        : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: _kindColor(kv.key),
                            shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(kv.key,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color: kindFilter == kv.key
                                    ? c.accent
                                    : c.textPrimary))),
                    Text('${kv.value}',
                        style: TextStyle(fontSize: 11, color: c.textMuted)),
                  ]),
                ),
              ),
            heading('Display'),
            toggle('Connected only', connectedOnly, onConnected),
            toggle('Chunks', includeChunks, onChunks),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh, size: 14),
                label: Text(context.tr('Refresh')),
                style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Detail card (right) ──────────────────────────────────────────────────
class _DetailPanel extends StatelessWidget {
  const _DetailPanel({
    required this.node,
    required this.edges,
    required this.allNodes,
    required this.onNodeTap,
    required this.onOpenData,
  });
  final GraphNode? node;
  final List<GraphEdge> edges;
  final List<GraphNode> allNodes;
  final void Function(GraphNode) onNodeTap;
  final void Function(GraphNode) onOpenData;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final node = this.node;
    if (node == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(c),
        alignment: Alignment.center,
        child: Text(context.tr('Select a node to see its details'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.textMuted)),
      );
    }
    final nodeMap = {for (final n in allNodes) n.id: n};
    final kc = _kindColor(node.kind);
    final shownEdges = edges.length > 30 ? edges.sublist(0, 30) : edges;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                  color: kc.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(99)),
              child: Text(node.kind,
                  style: TextStyle(
                      fontSize: 11, color: kc, fontWeight: FontWeight.w500)),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: () => onOpenData(node),
              icon: const Icon(Icons.open_in_new, size: 13),
              label: Text(context.tr('Open in data view')),
              style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 11)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(
              node.name.isEmpty
                  ? node.id.substring(0, math.min(16, node.id.length))
                  : node.name,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: c.textPrimary)),
          if (node.summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  node.summary.length > 200
                      ? '${node.summary.substring(0, 200)}…'
                      : node.summary,
                  style: TextStyle(
                      fontSize: 12, color: c.textMuted, height: 1.45)),
            ),
          const SizedBox(height: 14),
          Text(context.trArgs('Links · {n}', {'n': edges.length}),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.textMuted)),
          const SizedBox(height: 4),
          Expanded(
            child: edges.isEmpty
                ? Center(
                    child: Text(context.tr('No connections'),
                        style: TextStyle(fontSize: 11, color: c.textMuted)))
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (final e in shownEdges)
                        _linkRow(context, e, nodeMap),
                      if (edges.length > 30)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                              context.trArgs(
                                  '+{n} more', {'n': edges.length - 30}),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 10, color: c.textMuted)),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _linkRow(
      BuildContext context, GraphEdge e, Map<String, GraphNode> nodeMap) {
    final c = context.colors;
    final otherId = e.src == node!.id ? e.dst : e.src;
    final other = nodeMap[otherId];
    final s = e.strength.clamp(0.0, 1.0);
    return InkWell(
      onTap: other != null ? () => onNodeTap(other) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border, width: 0.5))),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(4)),
            child: Text(e.predicate,
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: c.accent)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                other?.name.isNotEmpty == true
                    ? other!.name
                    : otherId.substring(0, math.min(12, otherId.length)),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.textPrimary)),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            height: 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: s.toDouble(),
                backgroundColor: c.border,
                color: c.accent,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}



// ── Graph canvas — powered by flutter_graph_view ────────────────────────
class _GraphCanvas extends StatelessWidget {
  const _GraphCanvas({
    super.key,
    required this.graph,
    required this.focusId,
    required this.onNodeTap,
    required this.searchText,
  });
  final Subgraph graph;
  final String focusId;
  final void Function(GraphNode) onNodeTap;
  final String searchText;

  @override
  Widget build(BuildContext context) {
    final nodeMap = {for (final n in graph.nodes) n.id: n};

    final vertexes = <Map<String, dynamic>>{};
    for (final n in graph.nodes) {
      vertexes.add({
        'id': n.id,
        'tag': n.kind,
        'tags': [n.kind],
      });
    }
    final edges = <Map<String, dynamic>>{};
    for (final e in graph.edges) {
      edges.add({
        'srcId': e.src,
        'dstId': e.dst,
        'edgeName': e.predicate,
        'ranking': (e.strength * 100).round(),
      });
    }

    final data = {'vertexes': vertexes, 'edges': edges};

    final opts = Options();
    opts.enableHit = true;
    opts.panelDelay = const Duration(milliseconds: 300);
    opts.showText = true;
    opts.textGetter = (v) {
      final n = nodeMap[v.id];
      if (n == null) return '${v.id}'.substring(0, math.min(12, '${v.id}'.length));
      final label = n.name.isEmpty ? n.kind : n.name;
      return label.length > 24 ? '${label.substring(0, 22)}…' : label;
    };
    opts.onVertexTapUp = (v, _) {
      final n = nodeMap[v.id];
      if (n != null) onNodeTap(n);
    };
    opts.graphStyle = GraphStyle()
      ..tagColor = {
        'entity': const Color(0xFF5BBFE8),
        'chunk': const Color(0xFF9CA3AF),
        'summary': const Color(0xFF10B981),
        'custom': const Color(0xFFF59E0B),
      }
      ..tagColorByIndex = [
        const Color(0xFF5BBFE8),
        const Color(0xFF9CA3AF),
        const Color(0xFF10B981),
        const Color(0xFFF59E0B),
        const Color(0xFF3B82F6),
        const Color(0xFF8B5CF6),
      ];
    opts.backgroundBuilder = (_) => Container(color: Colors.transparent);
    opts.vertexPanelBuilder = (v) {
      final n = nodeMap[v.id];
      if (n == null) return const SizedBox.shrink();
      return Container(
        width: 220,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.grey.shade900.withAlpha(230),
          borderRadius: BorderRadius.circular(8),
          border: Border(
            left: BorderSide(color: _kindColor(n.kind), width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              n.name.isEmpty ? n.id.substring(0, 12) : n.name,
              style: const TextStyle(
                color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${n.kind} · '
              '${context.trArgs('{n} connections', {'n': v.degree})}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6), fontSize: 10,
              ),
            ),
            if (n.summary.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                n.summary.length > 150
                    ? '${n.summary.substring(0, 150)}…'
                    : n.summary,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 11, height: 1.4,
                ),
              ),
            ],
          ],
        ),
      );
    };
    opts.edgePanelBuilder = (e) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.grey.shade900.withAlpha(220),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          e.edgeName,
          style: const TextStyle(color: Colors.white, fontSize: 11),
        ),
      );
    };
    opts.edgeShape = EdgeLineShape();
    opts.vertexShape = VertexCircleShape();

    // flutter_graph_view paints the graph via a `CustomPaint(size:
    // Size.infinite)` inside a `Positioned.fill` in a `Stack`. Because the
    // fill fits the Stack exactly, `RenderStack` sees no overflow and installs
    // no clip, so nodes the force layout pushes off-canvas paint OUTSIDE the
    // widget bounds (spilling into the sidebar). ClipRect is the Flutter analog
    // of the web `overflow: hidden` fix — it clips the render to our bounds.
    return ClipRect(
      child: FlutterGraphWidget(
        data: data,
        algorithm: ForceDirected(
          decorators: [
            CoulombDecorator(),
            HookeDecorator(),
            CoulombCenterDecorator(),
            HookeCenterDecorator(),
            HookeBorderDecorator(),
            ForceDecorator(),
            ForceMotionDecorator(),
            TimeCounterDecorator(),
          ],
        ),
        convertor: MapConvertor(),
        options: opts,
      ),
    );
  }
}
