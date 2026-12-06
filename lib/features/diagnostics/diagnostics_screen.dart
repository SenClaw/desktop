import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/l10n.dart';
import '../../core/config/app_config.dart';
import '../../core/transport/connection.dart';
import '../../core/daemon/daemon_provider.dart';
import '../../core/daemon/daemon_supervisor.dart';
import '../../core/daemon/port_tools.dart';
import '../../theme/tokens.dart';
import '../../widgets/section_scaffold.dart';
import '../../widgets/ui/ui.dart';

/// How the screen reads one port from the OS; a test swaps it for a fixed answer.
final diagnosticsPortProbeProvider =
    Provider<Future<PortStatus> Function(int port)>((_) => PortTools.status);

/// Replaces the old Tauri "diagnostics" window: daemon status, port health,
/// live logs, restart + kill-port. Works even when the daemon is down.
class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});
  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  List<PortStatus> _ports = const [];
  LogLevel _level = LogLevel.all;
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refreshPorts();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _refreshPorts() async {
    final cfg = ref.read(appConfigProvider);
    final probe = ref.read(diagnosticsPortProbeProvider);
    final ui = await probe(cfg.uiPort);
    final ws = await probe(cfg.wsPort);
    if (mounted) setState(() => _ports = [ui, ws]);
  }

  @override
  Widget build(BuildContext context) {
    final sup = ref.watch(daemonSupervisorProvider);
    final cfg = ref.watch(appConfigProvider);
    final needle = _filter.text.trim().toLowerCase();
    final all = sup.logs;
    final errors = all.where((l) => logLevelOf(l) == LogLevel.error).length;
    final warns = all.where((l) => logLevelOf(l) == LogLevel.warn).length;
    final shown = [
      for (final l in all)
        if ((_level == LogLevel.all || logLevelOf(l) == _level) &&
            (needle.isEmpty || l.toLowerCase().contains(needle)))
          l,
    ];

    final process = _ProcessCard(
      sup: sup,
      ports: _ports,
      cfg: cfg,
      onRestart: () async {
        await sup.restart();
        _refreshPorts();
      },
      onStop: () async {
        await sup.stop();
        _refreshPorts();
      },
    );
    final ports = _PortsCard(
      ports: _ports,
      onRefresh: _refreshPorts,
      onKill: (port) async {
        await PortTools.killPort(port);
        _refreshPorts();
      },
    );

    return SectionScaffold(
      title: context.tr('Diagnostics'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(builder: (context, box) {
              if (box.maxWidth < 700) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    process,
                    const SizedBox(height: AppTokens.s16),
                    ports,
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: process),
                    const SizedBox(width: AppTokens.s16),
                    Expanded(child: ports),
                  ],
                ),
              );
            }),
            const SizedBox(height: AppTokens.s16),
            ScCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _CardTitle(context.tr('Logs')),
                      const SizedBox(width: AppTokens.s8),
                      Expanded(
                        child: Wrap(
                          spacing: AppTokens.s8,
                          runSpacing: AppTokens.s8,
                          children: [
                            ScFilterChip(
                              label: context.tr('All'),
                              selected: _level == LogLevel.all,
                              onTap: () => setState(() => _level = LogLevel.all),
                            ),
                            ScFilterChip(
                              label: context.tr('Errors'),
                              count: errors,
                              selected: _level == LogLevel.error,
                              onTap: () =>
                                  setState(() => _level = LogLevel.error),
                            ),
                            ScFilterChip(
                              label: context.tr('Warnings'),
                              count: warns,
                              selected: _level == LogLevel.warn,
                              onTap: () =>
                                  setState(() => _level = LogLevel.warn),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppTokens.s12),
                      ScSearchField(
                        controller: _filter,
                        onChanged: (_) => setState(() {}),
                        hint: context.tr('Filter logs…'),
                        width: 220,
                      ),
                      const SizedBox(width: AppTokens.s8),
                      ScButton(
                        label: context.tr('Copy all'),
                        size: ScButtonSize.sm,
                        onPressed: shown.isEmpty
                            ? null
                            : () async {
                                await Clipboard.setData(
                                  ClipboardData(text: shown.join('\n')),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(context.trArgs(
                                          'Copied {n} log lines',
                                          {'n': shown.length})),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s12),
                  SizedBox(
                    height: 360,
                    child: shown.isEmpty
                        ? Center(
                            child: Text(context.tr('No logs yet'),
                                style: TextStyle(
                                    color: context.colors.textMuted,
                                    fontSize: 12)))
                        : ScLogView(
                            // The newest lines sit at the bottom, as in a
                            // terminal; older ones are cut for the view only.
                            text: (shown.length > _maxShownLines
                                    ? shown.sublist(
                                        shown.length - _maxShownLines)
                                    : shown)
                                .join('\n'),
                            maxHeight: 360),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _maxShownLines = 400;

enum LogLevel { all, warn, error }

final _errorRe = RegExp(r'\b(ERROR|ERR|FATAL)\b');
final _warnRe = RegExp(r'\b(WARN|WARNING)\b');

/// Classifies a daemon log line by its level token; anything else is [LogLevel.all].
LogLevel logLevelOf(String line) {
  if (_errorRe.hasMatch(line)) return LogLevel.error;
  if (_warnRe.hasMatch(line)) return LogLevel.warn;
  return LogLevel.all;
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          color: context.colors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600));
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(
      {required this.color, required this.name, required this.detail});
  final Color color;
  final String name;
  final String detail;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s8),
      child: Row(children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppTokens.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  style: TextStyle(color: c.textPrimary, fontSize: 13.5)),
              Text(detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: scMono(size: 12, color: c.textMuted)),
            ],
          ),
        ),
      ]),
    );
  }
}

class _ProcessCard extends StatelessWidget {
  const _ProcessCard({
    required this.sup,
    required this.ports,
    required this.cfg,
    required this.onRestart,
    required this.onStop,
  });
  final DaemonSupervisor sup;
  final List<PortStatus> ports;
  final AppConfig cfg;
  final VoidCallback onRestart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (tone, label) = switch (sup.phase) {
      DaemonPhase.running => (ScTone.ok, context.tr('Running (supervised)')),
      DaemonPhase.adopted => (ScTone.ok, context.tr('Running (adopted)')),
      DaemonPhase.external => (ScTone.cyan, context.tr('External (web)')),
      DaemonPhase.starting => (ScTone.warning, context.tr('Starting…')),
      DaemonPhase.crashed => (ScTone.danger, context.tr('Crashed')),
      DaemonPhase.idle => (ScTone.neutral, context.tr('Idle')),
    };
    final color = tone == ScTone.neutral ? c.textMuted : tone.fg(c);
    final detail = [
      if (sup.lastError != null) sup.lastError!,
      if (sup.startedAt != null)
        context.trArgs('since {t}', {
          't': sup.startedAt!.toLocal().toString().substring(11, 19),
        }),
    ].join(' · ');
    String portDetail(int port) {
      final ps = ports.where((p) => p.port == port);
      if (ps.isEmpty) return ':$port';
      final p = ps.first;
      return p.free
          ? ':$port · ${context.tr('free')}'
          : ':$port · ${p.process ?? 'pid'} ${p.pid}';
    }

    Color portColor(int port) {
      final ps = ports.where((p) => p.port == port);
      return ps.isNotEmpty && !ps.first.free ? c.success : c.textMuted;
    }

    final rows = [
      _InfoRow(
        color: color,
        name: context.tr('Daemon'),
        detail: detail.isEmpty ? label : detail,
      ),
      _InfoRow(
        color: portColor(cfg.wsPort),
        name: context.tr('Gateway'),
        detail: portDetail(cfg.wsPort),
      ),
      _InfoRow(
        color: portColor(cfg.uiPort),
        name: context.tr('Web UI'),
        detail: portDetail(cfg.uiPort),
      ),
    ];
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            _CardTitle(context.tr('Process')),
            const SizedBox(width: AppTokens.s8),
            Flexible(child: ScPill(label, tone: tone)),
            const Spacer(),
            ScButton(
                label: context.tr('Restart daemon'),
                size: ScButtonSize.sm,
                onPressed: onRestart),
            const SizedBox(width: AppTokens.s8),
            ScButton(
                label: context.tr('Stop'),
                size: ScButtonSize.sm,
                variant: ScButtonVariant.danger,
                onPressed: onStop),
          ]),
          const SizedBox(height: AppTokens.s8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _PortsCard extends StatelessWidget {
  const _PortsCard(
      {required this.ports, required this.onKill, required this.onRefresh});
  final List<PortStatus> ports;
  final void Function(int port) onKill;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: _CardTitle(context.tr('Ports'))),
            ScButton(
                label: context.tr('Refresh'),
                size: ScButtonSize.sm,
                onPressed: onRefresh),
          ]),
          const SizedBox(height: AppTokens.s12),
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s8,
            children: [
              for (final ps in ports)
                _PortChip(status: ps, onKill: () => onKill(ps.port)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PortChip extends StatelessWidget {
  const _PortChip({required this.status, required this.onKill});
  final PortStatus status;
  final VoidCallback onKill;

  @override
  Widget build(BuildContext context) {
    final label = status.free
        ? '${status.port} ${context.tr('free')}'
        : '${status.port} ${status.process ?? 'pid'} ${status.pid}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScPill(label, tone: status.free ? ScTone.neutral : ScTone.ok, mono: true),
        if (!status.free) ...[
          const SizedBox(width: AppTokens.s4),
          InkWell(
            onTap: onKill,
            child: Icon(Icons.close, size: 14, color: context.colors.danger),
          ),
        ],
      ],
    );
  }
}
