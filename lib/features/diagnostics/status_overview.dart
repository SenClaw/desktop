import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/daemon/core_version.dart';
import '../../core/daemon/daemon_provider.dart';
import '../../core/daemon/port_tools.dart';
import '../../core/i18n/l10n.dart';
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';
import '../settings/runtime_models.dart';
import '../usage/usage_screen.dart';

/// Ports the daemon is configured to use and whether something listens there.
/// Reads the OS (lsof), not the daemon, so it works while the daemon is down.
final statusOverviewPortsProvider =
    FutureProvider.autoDispose<List<(String, PortStatus)>>((ref) async {
  final cfg = ref.watch(appConfigProvider);
  return [
    ('UI port', await PortTools.status(cfg.uiPort)),
    ('WebSocket port', await PortTools.status(cfg.wsPort)),
  ];
});

const _none = '—';

String _fmtTokens(num n) {
  String trim(double v) {
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (n >= 1000000) return '${trim(n / 1000000)}M';
  if (n >= 1000) return '${trim(n / 1000)}k';
  return '${n.round()}';
}

/// Status → Overview: the numbers worth a glance, each from an endpoint or
/// local state that already exists. A missing value reads "—"; a failed call
/// reads as a muted line on its own card, never a fake zero.
class StatusOverview extends ConsumerWidget {
  const StatusOverview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth - 2 * AppTokens.s24;
      final perRow = w >= 800 ? 4 : (w >= 480 ? 2 : 1);
      const gap = AppTokens.s12;
      final statW = (w - gap * (perRow - 1)) / perRow;
      final wide = w >= 700;

      Widget pair(Widget a, Widget b) => wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: a),
                const SizedBox(width: gap),
                Expanded(child: b),
              ],
            )
          : Column(children: [a, const SizedBox(height: gap), b]);

      return ListView(
        padding: const EdgeInsets.all(AppTokens.s24),
        children: [
          Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              SizedBox(width: statW, child: const _TokensCard()),
              SizedBox(width: statW, child: const _CostCard()),
              SizedBox(width: statW, child: const _RuntimesCard()),
              SizedBox(width: statW, child: const _DaemonCard()),
            ],
          ),
          const SizedBox(height: gap),
          pair(const _PortsVersionsCard(), const _LogCard()),
        ],
      );
    });
  }
}

// ── shared bits ────────────────────────────────────────────────────────────

/// Stat card fed by an async value: a failed call reads "—" with a muted
/// "Could not load", a value not there yet just "—".
Widget _statFor<T>(BuildContext context, String label, AsyncValue<T> async,
    ScStatCard Function(T data) build) {
  if (async.hasError) {
    return ScStatCard(
        label: label, value: _none, caption: context.tr('Could not load'));
  }
  final data = async.valueOrNull;
  if (data == null) return ScStatCard(label: label, value: _none, caption: ' ');
  return build(data);
}

Widget _heading(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: Text(text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: context.colors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600)),
    );

/// One line of the detail cards: label, then a mono value and an optional pill
/// at the right, divided from the next by a hairline.
class _Line extends StatelessWidget {
  const _Line(this.k, this.v, {this.pill, this.last = false});
  final String k;
  final String v;
  final Widget? pill;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.border))),
      child: Row(
        children: [
          Expanded(
            child: Text(k,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textPrimary, fontSize: 13.5)),
          ),
          if (v.isNotEmpty) ...[
            const SizedBox(width: AppTokens.s8),
            Flexible(
              flex: 0,
              child: Text(v,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: scMono(size: 12.5, color: c.textPrimary)),
            ),
          ],
          if (pill != null) ...[const SizedBox(width: AppTokens.s8), pill!],
        ],
      ),
    );
  }
}

Widget _muted(BuildContext context, String text) => Text(text,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(color: context.colors.textMuted, fontSize: 12));

// ── stat cards ─────────────────────────────────────────────────────────────

class _TokensCard extends ConsumerWidget {
  const _TokensCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(usageOverviewProvider);
    final label = context.tr('Tokens today');
    return _statFor(context, label, async, (m) {
      final t = m['today'];
      if (t == null) return ScStatCard(label: label, value: _none, caption: ' ');
      return ScStatCard(
        label: label,
        value: _fmtTokens(t.totalIn + t.outputTokens),
        caption: context.trArgs('{n} in · {m} out', {
          'n': _fmtTokens(t.totalIn),
          'm': _fmtTokens(t.outputTokens),
        }),
      );
    });
  }
}

class _CostCard extends ConsumerWidget {
  const _CostCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(usageDailyProvider);
    final label = context.tr('Cost (30 days)');
    return _statFor(context, label, async, (rows) {
      if (rows.isEmpty) {
        return ScStatCard(label: label, value: _none, caption: ' ');
      }
      double cost = 0;
      num unpriced = 0;
      for (final r in rows) {
        cost += (r['estCostUsd'] as num?)?.toDouble() ?? 0;
        unpriced += (r['unpricedTokens'] as num?) ?? 0;
      }
      // Same rule as the Usage page: never fake $0 when volume is unpriced.
      final v = (cost == 0 && unpriced > 0)
          ? 'n/a'
          : '\$${cost.toStringAsFixed(cost >= 10 ? 2 : 3)}';
      return ScStatCard(label: label, value: v, caption: ' ');
    });
  }
}

class _RuntimesCard extends ConsumerWidget {
  const _RuntimesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(runtimesProvider);
    final label = context.tr('Local runtimes');
    return _statFor(context, label, async, (s) {
      final selected = s.slots.where((x) => x.selected != null).length;
      return ScStatCard(
        label: label,
        value: '${s.installed.length}',
        caption: context.trArgs('{n} installed · {m} selected',
            {'n': s.installed.length, 'm': selected}),
      );
    });
  }
}

class _DaemonCard extends ConsumerWidget {
  const _DaemonCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final up = ref.watch(daemonSupervisorProvider.select((s) => s.isUp));
    final core = ref.watch(runningCoreProvider);
    final label = context.tr('Daemon');
    if (!up) {
      return ScStatCard(
          label: label,
          value: _none,
          caption: context.tr('Daemon is not running'));
    }
    final b = core.valueOrNull;
    return ScStatCard(
      label: label,
      value: b?.version ?? _none,
      caption: b?.gitHash == null
          ? ' '
          : (b!.gitHash!.length > 8 ? b.gitHash!.substring(0, 8) : b.gitHash),
    );
  }
}

// ── detail cards ───────────────────────────────────────────────────────────

/// Ports, then versions, in one card.
class _PortsVersionsCard extends ConsumerWidget {
  const _PortsVersionsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(statusOverviewPortsProvider);
    final up = ref.watch(daemonSupervisorProvider.select((s) => s.isUp));
    final core = ref.watch(runningCoreProvider).valueOrNull;
    final mismatch = ref.watch(coreMismatchProvider);
    final Widget ports;
    if (async.hasError) {
      ports = _muted(context, context.tr('Could not load'));
    } else if (async.valueOrNull == null) {
      ports = _Line(context.tr('UI port'), _none, last: true);
    } else {
      final rows = async.value!;
      ports = Column(children: [
        for (var i = 0; i < rows.length; i++)
          _Line(
            '${context.tr(rows[i].$1)} :${rows[i].$2.port}',
            '',
            last: i == rows.length - 1,
            pill: rows[i].$2.free
                ? ScPill(context.tr('free'))
                : ScPill(
                    rows[i].$2.pid == null
                        ? context.tr('In use')
                        : '${rows[i].$2.process ?? 'pid'} ${rows[i].$2.pid}',
                    tone: ScTone.ok,
                    mono: true),
          ),
      ]);
    }
    final Widget? pill = (!up || core == null)
        ? null
        : mismatch == null
            ? ScPill(context.tr('Same build'), tone: ScTone.ok, mono: true)
            : ScPill(context.tr('Different build'),
                tone: ScTone.warning, mono: true);
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(context, context.tr('Ports')),
          ports,
          const SizedBox(height: AppTokens.s16),
          _heading(context, context.tr('Versions')),
          _Line(context.tr('Desktop app'), kAppVersion),
          _Line(context.tr('Core daemon'), up ? (core?.label ?? _none) : _none,
              pill: pill, last: true),
        ],
      ),
    );
  }
}

class _LogCard extends ConsumerWidget {
  const _LogCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(daemonSupervisorProvider.select((s) => s.logs));
    final tail = logs.length > 8 ? logs.sublist(logs.length - 8) : logs;
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(context, context.tr('Recent log')),
          if (tail.isEmpty)
            _muted(context, context.tr('No logs yet'))
          else
            ScLogView(text: tail.join('\n')),
        ],
      ),
    );
  }
}
