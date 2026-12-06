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
    final ui = await PortTools.status(cfg.uiPort);
    final ws = await PortTools.status(cfg.wsPort);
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

    final process = _ProcessCard(sup: sup, ports: _ports, cfg: cfg);
    final ports = _PortsCard(
      ports: _ports,
      onKill: (port) async {
        await PortTools.killPort(port);
        _refreshPorts();
      },
    );

    return SectionScaffold(
      title: context.tr('Diagnostics'),
      subtitle: context.tr('Daemon supervision & ports'),
      actions: [
        OutlinedButton.icon(
          onPressed: _refreshPorts,
          icon: const Icon(Icons.refresh, size: 16),
          label: Text(context.tr('Refresh')),
        ),
        const SizedBox(width: AppTokens.s8),
        FilledButton.icon(
          onPressed: () async {
            await sup.restart();
            _refreshPorts();
          },
          icon: const Icon(Icons.restart_alt, size: 16),
          label: Text(context.tr('Restart daemon')),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.s24),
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
            _DiagCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: AppTokens.s8,
                    runSpacing: AppTokens.s8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _CardTitle(context.tr('Logs')),
                      _LevelChip(
                        label: context.tr('All'),
                        on: _level == LogLevel.all,
                        onTap: () => setState(() => _level = LogLevel.all),
                      ),
                      _LevelChip(
                        label: '${context.tr('Errors')} $errors',
                        on: _level == LogLevel.error,
                        onTap: () => setState(() => _level = LogLevel.error),
                      ),
                      _LevelChip(
                        label: '${context.tr('Warnings')} $warns',
                        on: _level == LogLevel.warn,
                        onTap: () => setState(() => _level = LogLevel.warn),
                      ),
                      SizedBox(
                        width: 220,
                        height: 32,
                        child: TextField(
                          controller: _filter,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(fontSize: 12.5),
                          decoration: InputDecoration(
                            hintText: context.tr('Filter logs…'),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppTokens.s12, vertical: 8),
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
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
                        icon: const Icon(Icons.copy_all, size: 14),
                        label: Text(context.tr('Copy all')),
                        style: OutlinedButton.styleFrom(
                          textStyle: const TextStyle(fontSize: 12),
                          minimumSize: const Size(0, 28),
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.s8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.s12),
                  SizedBox(height: 360, child: _LogView(logs: shown)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum LogLevel { all, warn, error }

final _errorRe = RegExp(r'\b(ERROR|ERR|FATAL)\b');
final _warnRe = RegExp(r'\b(WARN|WARNING)\b');

/// Classifies a daemon log line by its level token; anything else is [LogLevel.all].
LogLevel logLevelOf(String line) {
  if (_errorRe.hasMatch(line)) return LogLevel.error;
  if (_warnRe.hasMatch(line)) return LogLevel.warn;
  return LogLevel.all;
}

class _DiagCard extends StatelessWidget {
  const _DiagCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rXl),
      ),
      child: child,
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          color: context.colors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600));
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(AppTokens.rFull),
        ),
        child: Text(label,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w500)),
      );
}

class _LevelChip extends StatelessWidget {
  const _LevelChip(
      {required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.rFull),
      onTap: onTap,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? c.accentSoft : Colors.transparent,
          border: Border.all(color: on ? c.accent : c.borderStrong),
          borderRadius: BorderRadius.circular(AppTokens.rFull),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? c.accent : c.textSecondary,
                fontSize: 12,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
      ),
    );
  }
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
                  style: TextStyle(color: c.textPrimary, fontSize: 13)),
              Text(detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: c.textMuted,
                      fontFamily: AppTokens.fontMono,
                      fontSize: 12)),
            ],
          ),
        ),
      ]),
    );
  }
}

class _ProcessCard extends StatelessWidget {
  const _ProcessCard(
      {required this.sup, required this.ports, required this.cfg});
  final DaemonSupervisor sup;
  final List<PortStatus> ports;
  final AppConfig cfg;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (color, label) = switch (sup.phase) {
      DaemonPhase.running => (
          AppTokens.success,
          context.tr('Running (supervised)')
        ),
      DaemonPhase.adopted => (
          AppTokens.success,
          context.tr('Running (adopted)')
        ),
      DaemonPhase.external => (AppTokens.cyan, context.tr('External (web)')),
      DaemonPhase.starting => (AppTokens.warning, context.tr('Starting…')),
      DaemonPhase.crashed => (AppTokens.danger, context.tr('Crashed')),
      DaemonPhase.idle => (c.textMuted, context.tr('Idle')),
    };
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
      return ps.isNotEmpty && !ps.first.free ? AppTokens.success : c.textMuted;
    }

    return _DiagCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            _CardTitle(context.tr('Process')),
            const SizedBox(width: AppTokens.s8),
            Flexible(child: _Pill(label, color)),
          ]),
          const SizedBox(height: AppTokens.s8),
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
        ],
      ),
    );
  }
}

class _PortsCard extends StatelessWidget {
  const _PortsCard({required this.ports, required this.onKill});
  final List<PortStatus> ports;
  final void Function(int port) onKill;

  @override
  Widget build(BuildContext context) {
    return _DiagCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(context.tr('Ports')),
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
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s12,
        vertical: AppTokens.s8,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rMd),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            status.free ? Icons.circle_outlined : Icons.circle,
            size: 10,
            color: status.free ? c.textMuted : AppTokens.success,
          ),
          const SizedBox(width: AppTokens.s8),
          Text(
            ':${status.port}',
            style: TextStyle(
              color: c.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          const SizedBox(width: AppTokens.s8),
          Text(
            status.free
                ? context.tr('free')
                : '${status.process ?? 'pid'} ${status.pid}',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          if (!status.free) ...[
            const SizedBox(width: AppTokens.s8),
            InkWell(
              onTap: onKill,
              child: const Icon(Icons.close, size: 14, color: AppTokens.danger),
            ),
          ],
        ],
      ),
    );
  }
}

class _LogView extends StatelessWidget {
  const _LogView({required this.logs});
  final List<String> logs;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppTokens.s12),
      decoration: BoxDecoration(
        color: c.sidebar,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rMd),
      ),
      child: logs.isEmpty
          ? Center(
              child: Text(context.tr('No logs yet'),
                  style: TextStyle(color: c.textMuted, fontSize: 12)),
            )
          // SelectionArea makes the descendant log lines drag-selectable across
          // lines with native Cmd/Ctrl+C copy (built ListView children only).
          : SelectionArea(
              child: ListView.builder(
                reverse: true,
                itemCount: logs.length,
                itemBuilder: (_, i) {
                  final line = logs[logs.length - 1 - i];
                  return Text(
                    line,
                    style: TextStyle(
                      color: switch (logLevelOf(line)) {
                        LogLevel.error => AppTokens.danger,
                        LogLevel.warn => AppTokens.warning,
                        LogLevel.all => c.textSecondary,
                      },
                      fontFamily: AppTokens.fontMono,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  );
                },
              ),
            ),
    );
  }
}
