import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/daemon/core_version.dart';
import '../../core/daemon/daemon_provider.dart';
import '../../core/daemon/port_tools.dart';
import '../../core/i18n/l10n.dart';
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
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
          pair(const _PortsCard(), const _VersionsCard()),
          const SizedBox(height: gap),
          const _LogCard(),
        ],
      );
    });
  }
}

// ── shared bits ────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textSecondary, fontSize: 12)),
          const SizedBox(height: AppTokens.s8),
          child,
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, this.sub});
  final String value;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: c.textPrimary, fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(sub ?? ' ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 12)),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          border: Border.all(color: color.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(AppTokens.rMd),
        ),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 11)),
      );
}

class _KV extends StatelessWidget {
  const _KV(this.k, this.v, {this.trailing});
  final String k;
  final String v;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(k,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textSecondary, fontSize: 13)),
          ),
          Expanded(
            flex: 3,
            child: Text(v,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13,
                    fontFamily: AppTokens.fontMono)),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppTokens.s8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

Widget _muted(BuildContext context, String text) => Text(text,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(color: context.colors.textMuted, fontSize: 12));

/// Shared shape for a stat card fed by an async value.
Widget _statFor<T>(BuildContext context, AsyncValue<T> async,
    Widget Function(T data) build) {
  if (async.hasError) {
    return _Stat(
        value: _none, sub: context.tr('Could not load'));
  }
  final data = async.valueOrNull;
  if (data == null) return const _Stat(value: _none);
  return build(data);
}

// ── stat cards ─────────────────────────────────────────────────────────────

class _TokensCard extends ConsumerWidget {
  const _TokensCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(usageOverviewProvider);
    return _Card(
      title: context.tr('Tokens today'),
      child: _statFor(context, async, (m) {
        final t = m['today'];
        if (t == null) return const _Stat(value: _none);
        return _Stat(
          value: _fmtTokens(t.totalIn + t.outputTokens),
          sub: context.trArgs('{n} in · {m} out', {
            'n': _fmtTokens(t.totalIn),
            'm': _fmtTokens(t.outputTokens),
          }),
        );
      }),
    );
  }
}

class _CostCard extends ConsumerWidget {
  const _CostCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(usageDailyProvider);
    return _Card(
      title: context.tr('Cost (30 days)'),
      child: _statFor(context, async, (rows) {
        if (rows.isEmpty) return const _Stat(value: _none);
        double cost = 0;
        num unpriced = 0;
        for (final r in rows) {
          cost += (r['estCostUsd'] as num?)?.toDouble() ?? 0;
          unpriced += (r['unpricedTokens'] as num?) ?? 0;
        }
        // Same rule as the Usage page: never fake $0 when volume is unpriced.
        final label = (cost == 0 && unpriced > 0)
            ? 'n/a'
            : '\$${cost.toStringAsFixed(cost >= 10 ? 2 : 3)}';
        return _Stat(value: label);
      }),
    );
  }
}

class _RuntimesCard extends ConsumerWidget {
  const _RuntimesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(runtimesProvider);
    return _Card(
      title: context.tr('Local runtimes'),
      child: _statFor(context, async, (s) {
        final selected = s.slots.where((x) => x.selected != null).length;
        return _Stat(
          value: '${s.installed.length}',
          sub: context.trArgs('{n} installed · {m} selected',
              {'n': s.installed.length, 'm': selected}),
        );
      }),
    );
  }
}

class _DaemonCard extends ConsumerWidget {
  const _DaemonCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final up = ref.watch(daemonSupervisorProvider.select((s) => s.isUp));
    final core = ref.watch(runningCoreProvider);
    final Widget body;
    if (!up) {
      body = _Stat(
          value: _none, sub: context.tr('Daemon is not running'));
    } else {
      final b = core.valueOrNull;
      body = _Stat(
        value: b?.version ?? _none,
        sub: b?.gitHash == null
            ? null
            : (b!.gitHash!.length > 8 ? b.gitHash!.substring(0, 8) : b.gitHash),
      );
    }
    return _Card(title: context.tr('Daemon'), child: body);
  }
}

// ── detail cards ───────────────────────────────────────────────────────────

class _PortsCard extends ConsumerWidget {
  const _PortsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(statusOverviewPortsProvider);
    final Widget body;
    if (async.hasError) {
      body = _muted(context, context.tr('Could not load'));
    } else if (async.valueOrNull == null) {
      body = _KV(context.tr('UI port'), _none);
    } else {
      body = Column(children: [
        for (final (label, ps) in async.value!)
          _KV(
            '${context.tr(label)} :${ps.port}',
            ps.free
                ? context.tr('free')
                : (ps.pid == null
                    ? context.tr('In use')
                    : '${ps.process ?? 'pid'} ${ps.pid}'),
            trailing: Icon(ps.free ? Icons.circle_outlined : Icons.circle,
                size: 10,
                color: ps.free ? context.colors.textMuted : AppTokens.success),
          ),
      ]);
    }
    return _Card(title: context.tr('Ports'), child: body);
  }
}

class _VersionsCard extends ConsumerWidget {
  const _VersionsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final up = ref.watch(daemonSupervisorProvider.select((s) => s.isUp));
    final core = ref.watch(runningCoreProvider).valueOrNull;
    final mismatch = ref.watch(coreMismatchProvider);
    final Widget? pill = (!up || core == null)
        ? null
        : mismatch == null
            ? _Pill(context.tr('Same build'), AppTokens.success)
            : _Pill(context.tr('Different build'), AppTokens.warning);
    return _Card(
      title: context.tr('Versions'),
      child: Column(children: [
        _KV(context.tr('Desktop app'), kAppVersion),
        _KV(context.tr('Core daemon'), up ? (core?.label ?? _none) : _none,
            trailing: pill),
      ]),
    );
  }
}

class _LogCard extends ConsumerWidget {
  const _LogCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final logs = ref.watch(daemonSupervisorProvider.select((s) => s.logs));
    final tail = logs.length > 8 ? logs.sublist(logs.length - 8) : logs;
    return _Card(
      title: context.tr('Recent log'),
      child: tail.isEmpty
          ? _muted(context, context.tr('No logs yet'))
          : SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in tail)
                    Text(l,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: c.textSecondary,
                            fontFamily: AppTokens.fontMono,
                            fontSize: 12,
                            height: 1.45)),
                ],
              ),
            ),
    );
  }
}
