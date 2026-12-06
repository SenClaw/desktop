import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../models/background_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/section_scaffold.dart';
import '../../widgets/ui/ui.dart';
import 'background_providers.dart';
import 'background_quick_dialog.dart';
import 'background_session_dialog.dart';
import 'background_task_editor.dart';
import 'bg_processes.dart';

/// Background — autonomous work the daemon runs by itself.
///
/// Separate from Calendar's schedules on purpose: a schedule runs in a chat and
/// replies to you, a background task runs unattended and writes to a run record.
/// This screen is the only place those runs are visible, so it leads with
/// "is anything broken" rather than with a task list.
class BackgroundScreen extends ConsumerWidget {
  const BackgroundScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    // Keep the live WS listener mounted for as long as this screen is.
    ref.watch(bgLiveProvider);
    final tasks = ref.watch(bgTasksProvider);
    final selected = ref.watch(bgSelectedTaskProvider);

    return SectionScaffold(
      title: context.tr('Background'),
      subtitle: context.tr('Tasks SenClaw runs by itself — no chat, no reply'),
      actions: [
        const _WindowPicker(),
        const SizedBox(width: AppTokens.s8),
        const _InternalToggle(),
        const SizedBox(width: AppTokens.s8),
        ScButton.icon(
          tooltip: context.tr('Refresh'),
          icon: Icons.refresh,
          onPressed: () => ref.read(bgRevProvider.notifier).state++,
        ),
        const SizedBox(width: AppTokens.s8),
        // Describe a task in one line; AI fills the fields. The New task form
        // beside it is the manual, field-by-field path.
        ScButton(
          icon: Icons.bolt,
          label: context.tr('Quick task'),
          onPressed: () => showBackgroundQuickDialog(context),
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton(
          icon: Icons.add,
          label: context.tr('New task'),
          variant: ScButtonVariant.primary,
          onPressed: () => showBackgroundTaskEditor(context, ref),
        ),
      ],
      body: tasks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorPane(message: '$e'),
        data: (page) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: _LeftPane(page: page),
            ),
            if (selected != null) ...[
              Container(width: 1, color: c.border),
              Expanded(
                flex: 4,
                child: _DetailPane(
                  taskId: selected,
                  // A task can vanish under us (deleted, or an app uninstalled).
                  task: page.tasks.where((t) => t.id == selected).firstOrNull,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── left: stats + attention + task list ─────────────────────────────────────

class _LeftPane extends ConsumerWidget {
  const _LeftPane({required this.page});
  final BgTaskPage page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(bgStatusFilterProvider);
    final tasks = page.tasks;
    return ListView(
      padding: const EdgeInsets.all(AppTokens.s16),
      children: [
        // Programs an agent left running — a different thing from the scheduled
        // tasks below, under the same word.
        const BgProcessesPanel(hideWhenEmpty: true),
        const _StatsRow(),
        const SizedBox(height: AppTokens.s12),
        const _AttentionBand(),
        const _StatusFilterBar(),
        const SizedBox(height: AppTokens.s8),
        if (tasks.isEmpty)
          // A filtered-empty result is different from having no tasks at all —
          // don't show the "create your first task" onboarding over a filter.
          status != null
              ? _FilterEmpty(status: status)
              : const _EmptyState()
        else
          ...tasks.map((t) => _TaskRow(task: t)),
        const _Pager(),
      ],
    );
  }
}

/// Status filter chips + count. Sits above the list.
class _StatusFilterBar extends ConsumerWidget {
  const _StatusFilterBar();

  static const _options = <String?, String>{
    null: 'All',
    'active': 'Active',
    'paused': 'Paused',
    'failed': 'Failed',
    'completed': 'Completed',
    'cancelled': 'Cancelled',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sel = ref.watch(bgStatusFilterProvider);
    final total = ref.watch(bgTasksProvider).valueOrNull?.total;
    return ScFilterBar(
      chips: [
        for (final e in _options.entries)
          ScFilterChip(
            label: context.tr(e.value),
            selected: sel == e.key,
            onTap: () {
              ref.read(bgStatusFilterProvider.notifier).state = e.key;
              ref.read(bgPageProvider.notifier).state = 0; // filter resets the pager
            },
          ),
      ],
      trailing: total == null
          ? null
          : Text(context.trArgs('{n} task', {'n': total}),
              style: TextStyle(color: c.textMuted, fontSize: 12)),
    );
  }
}

/// Prev/next pager, shown only when the total exceeds one page.
class _Pager extends ConsumerWidget {
  const _Pager();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final total = ref.watch(bgTasksProvider).valueOrNull?.total ?? 0;
    if (total <= bgPageSize) return const SizedBox.shrink();
    final page = ref.watch(bgPageProvider);
    final pages = (total + bgPageSize - 1) ~/ bgPageSize;
    return Padding(
      padding: const EdgeInsets.only(top: AppTokens.s12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ScButton.icon(
            icon: Icons.chevron_left,
            onPressed: page > 0
                ? () => ref.read(bgPageProvider.notifier).state = page - 1
                : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.s12),
            child: Text('${page + 1} / $pages',
                style: TextStyle(color: c.textSecondary, fontSize: 12)),
          ),
          ScButton.icon(
            icon: Icons.chevron_right,
            onPressed: page + 1 < pages
                ? () => ref.read(bgPageProvider.notifier).state = page + 1
                : null,
          ),
        ],
      ),
    );
  }
}

class _FilterEmpty extends StatelessWidget {
  const _FilterEmpty({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) => ScEmpty(
      message: context.trArgs(
          'No tasks with status "{s}".', {'s': context.tr(status)}));
}

class _StatsRow extends ConsumerWidget {
  const _StatsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(bgStatsProvider);
    return stats.when(
      loading: () => const SizedBox(height: 72),
      error: (_, _) => const SizedBox.shrink(),
      data: (s) {
        final t = s.totals;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatTile(
              label: context.tr('Runs'),
              value: '${t.runs}',
              hint: t.running > 0
                  ? context.trArgs('{n} in flight', {'n': t.running})
                  : null,
            ),
            _StatTile(
              label: context.tr('Success'),
              value: t.runs == 0 ? '—' : '${(t.successRate * 100).round()}%',
              // Skips are excluded from the rate on purpose: a template task
              // with nothing to do is healthy, not a failure.
              hint: t.skipped > 0
                  ? context.trArgs('{n} skipped', {'n': t.skipped})
                  : null,
              color: t.runs == 0
                  ? null
                  : t.successRate >= 0.9
                      ? AppTokens.success
                      : t.successRate >= 0.6
                          ? AppTokens.warning
                          : AppTokens.danger,
            ),
            _StatTile(
                label: context.tr('Avg'), value: fmtBgDuration(t.avgDurationMs)),
            _StatTile(
              label: context.tr('Tokens'),
              value: _compact(t.tokensIn + t.tokensOut),
            ),
          ],
        );
      },
    );
  }

  static String _compact(int n) {
    if (n < 1000) return '$n';
    if (n < 1000000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '${(n / 1000000).toStringAsFixed(1)}M';
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.hint,
    this.color,
  });
  final String label;
  final String value;
  final String? hint;
  final Color? color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.only(right: AppTokens.s8),
          child: ScStatCard(
              label: label, value: value, caption: hint, valueColor: color),
        ),
      );
}

/// Auto-quarantined and currently-failing tasks. Nobody is watching a
/// background task, so this is the thing the screen exists to show.
class _AttentionBand extends ConsumerWidget {
  const _AttentionBand();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final stats = ref.watch(bgStatsProvider);
    final items = stats.valueOrNull?.attention ?? const <BackgroundAttention>[];
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s12),
      child: ScCard(
        borderColor: c.danger.withValues(alpha: 0.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  context.tr('Needs attention'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: AppTokens.s8),
                ScPill('${items.length}', tone: ScTone.danger),
              ],
            ),
            const SizedBox(height: AppTokens.s8),
            ...items.map(
              (a) => InkWell(
                onTap: () =>
                    ref.read(bgSelectedTaskProvider.notifier).state = a.taskId,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          a.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textPrimary, fontSize: 13),
                        ),
                      ),
                      if (a.status == 'failed')
                        ScPill(context.tr('auto-paused'), tone: ScTone.danger),
                      const SizedBox(width: AppTokens.s8),
                      Text(
                        context.trArgs(
                            '{n}× failed', {'n': a.consecutiveFailures}),
                        style: TextStyle(color: c.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({required this.task});
  final BackgroundTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final selected = ref.watch(bgSelectedTaskProvider) == task.id;
    final live = ref.watch(bgLiveProvider).contains(task.id);
    // Keeps the "Next in …" label honest between refetches.
    ref.watch(bgClockProvider);
    final api = ref.read(backgroundApiProvider);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: ScCard(
        selected: selected,
        padding: const EdgeInsets.all(AppTokens.s12),
        onTap: () => ref.read(bgSelectedTaskProvider.notifier).state =
            selected ? null : task.id,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (live)
                  const Padding(
                    padding: EdgeInsets.only(right: AppTokens.s6),
                    child: SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                Expanded(
                  child: Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _StatusPill(task.status),
              ],
            ),
            const SizedBox(height: AppTokens.s8),
            Row(
              children: [
                ScPill.colored(
                  task.ownerLabel,
                  switch (task.ownerKind) {
                    'system' => c.textMuted,
                    'app' => c.purple,
                    _ => c.accent,
                  },
                ),
                const SizedBox(width: AppTokens.s6),
                if (task.isNative) ...[
                  const ScPill('native', tone: ScTone.cyan),
                  const SizedBox(width: AppTokens.s6),
                ],
                Expanded(
                  child: Text(
                    task.triggerLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.s8),
            Row(
              children: [
                Icon(Icons.schedule, size: 13, color: c.textMuted),
                const SizedBox(width: AppTokens.s4),
                Expanded(
                  child: Text(
                    fmtBgNextRun(task.nextRun, task.status),
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ),
                ScButton.icon(
                  icon: task.status == 'active' ? Icons.pause : Icons.play_arrow,
                  size: ScButtonSize.sm,
                  variant: ScButtonVariant.ghost,
                  tooltip: task.status == 'active'
                      ? context.tr('Pause')
                      : context.tr('Resume'),
                  onPressed: () => _guard(
                    context,
                    () => task.status == 'active'
                        ? api.pause(task.id)
                        : api.resume(task.id),
                  ),
                ),
                ScButton.icon(
                  icon: Icons.bolt,
                  size: ScButtonSize.sm,
                  variant: ScButtonVariant.ghost,
                  tooltip: context.tr('Run now'),
                  onPressed: () async {
                    final runId = await _guard(context, () => api.runNow(task.id));
                    if (runId != null && runId.isNotEmpty && context.mounted) {
                      showBackgroundSessionDialog(context, runId);
                    }
                  },
                ),
                if (task.isEditable)
                  ScButton.icon(
                    icon: Icons.edit_outlined,
                    size: ScButtonSize.sm,
                    variant: ScButtonVariant.ghost,
                    tooltip: context.tr('Edit'),
                    onPressed: () =>
                        showBackgroundTaskEditor(context, ref, task: task),
                  ),
                ScButton.icon(
                  icon: Icons.delete_outline,
                  size: ScButtonSize.sm,
                  variant: ScButtonVariant.ghost,
                  tooltip: task.isEditable
                      ? context.tr('Delete')
                      : task.ownerKind == 'app'
                          ? context.trArgs(
                              'Owned by {app} — uninstall the app to remove',
                              {'app': task.ownerId})
                          : context.tr('Core upkeep — pause it instead'),
                  onPressed: task.isEditable
                      ? () => _confirmDelete(context, ref, task)
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmDelete(
    BuildContext context, WidgetRef ref, BackgroundTask t) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.trArgs('Delete "{title}"?', {'title': t.title})),
      content: Text(
        ctx.tr('The task stops firing and is removed. Its run history is kept.'),
      ),
      actions: [
        ScButton(
            label: ctx.tr('Cancel'),
            onPressed: () => Navigator.pop(ctx, false)),
        ScButton(
          label: ctx.tr('Delete'),
          variant: ScButtonVariant.danger,
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await _guard(context, () => ref.read(backgroundApiProvider).delete(t.id));
  if (ref.read(bgSelectedTaskProvider) == t.id) {
    ref.read(bgSelectedTaskProvider.notifier).state = null;
  }
}

// ─── right: detail + run history ─────────────────────────────────────────────

class _DetailPane extends ConsumerWidget {
  const _DetailPane({required this.taskId, required this.task});
  final String taskId;
  final BackgroundTask? task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = task;
    if (t == null) {
      return Center(
        child: Text(context.tr('Task no longer exists'),
            style: TextStyle(color: c.textMuted, fontSize: 12)),
      );
    }
    final runs = ref.watch(bgRunsProvider(taskId));

    return ListView(
      padding: const EdgeInsets.all(AppTokens.s16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t.title,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ScButton.icon(
              icon: Icons.close,
              size: ScButtonSize.sm,
              variant: ScButtonVariant.ghost,
              tooltip: context.tr('Close'),
              onPressed: () =>
                  ref.read(bgSelectedTaskProvider.notifier).state = null,
            ),
          ],
        ),
        if (t.description != null && t.description!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.s8),
            child: Text(t.description!,
                style: TextStyle(color: c.textSecondary, fontSize: 12)),
          ),
        if (!t.isEditable)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.s12),
            child: ScCard(
            raised: true,
            padding: const EdgeInsets.all(AppTokens.s12),
            child: Text(
              t.ownerKind == 'app'
                  ? context.trArgs(
                      'Declared by the "{app}" app. Its configuration lives in '
                      'the app manifest — an edit here would be reverted on reinstall. '
                      'You can still pause it or run it now.',
                      {'app': t.ownerId})
                  : context.tr(
                      'Core upkeep. Its body is Rust, not a prompt. You can pause it '
                      'or run it now.'),
              style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.4),
            ),
          ),
          ),
        _kv(context, context.tr('Trigger'), t.triggerLabel),
        _kv(
          context,
          context.tr('Next run'),
          t.status == 'active'
              ? '${fmtBgTime(t.nextRun)} · ${fmtBgNextRun(t.nextRun, t.status)}'
              : '—',
        ),
        _kv(context, context.tr('Last run'), fmtBgTime(t.lastRun)),
        _kv(context, context.tr('Prompt kind'), context.tr(t.promptKind)),
        if (t.contextUrl != null)
          _kv(context, context.tr('Context URL'), t.contextUrl!),
        if (t.persona != null) _kv(context, context.tr('Persona'), t.persona!),
        if (t.nativeJob != null)
          _kv(context, context.tr('Native job'), t.nativeJob!),
        _kv(
            context,
            context.tr('Continuity'),
            context.tr(t.continuity == 'thread'
                ? 'thread (remembers prior runs)'
                : 'fresh')),
        _kv(context, context.tr('On overlap'), context.tr(t.overlapPolicy)),
        if (t.useTools.isNotEmpty)
          _kv(context, context.tr('Tools'), t.useTools.join(', ')),
        if (t.consecutiveFailures > 0)
          _kv(context, context.tr('Consecutive failures'),
              '${t.consecutiveFailures} / ${t.maxFailures == 0 ? '∞' : t.maxFailures}'),
        if (t.prompt != null && t.prompt!.isNotEmpty) ...[
          const SizedBox(height: AppTokens.s12),
          ScSectionLabel(context.tr('Prompt')),
          const SizedBox(height: AppTokens.s4),
          ScLogView(text: t.prompt!, maxHeight: 220),
        ],
        const SizedBox(height: AppTokens.s16),
        ScSectionLabel(context.tr('Run history')),
        const SizedBox(height: AppTokens.s8),
        runs.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppTokens.s16),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => _ErrorPane(message: '$e'),
          data: (list) => list.isEmpty
              ? Text(context.tr('Has not run yet.'),
                  style: TextStyle(color: c.textMuted, fontSize: 12))
              : Column(children: list.map((r) => _RunRow(run: r)).toList()),
        ),
      ],
    );
  }

  Widget _kv(BuildContext context, String k, String v) =>
      ScKeyValue(label: k, value: v, labelWidth: 128);
}

class _RunRow extends ConsumerWidget {
  const _RunRow({required this.run});
  final BackgroundRun run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s4),
      child: ScCard(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s12, vertical: AppTokens.s8),
        onTap: () => showBackgroundSessionDialog(context, run.id),
        child: Row(
          children: [
            _StatusPill(run.status),
            const SizedBox(width: AppTokens.s8),
            Text(fmtBgTime(run.startedAt),
                style: TextStyle(color: c.textSecondary, fontSize: 12)),
            const SizedBox(width: AppTokens.s8),
            Text(fmtBgDuration(run.durationMs),
                style: scMono(size: 11, color: c.textMuted)),
            if (run.triggerKind != 'schedule') ...[
              const SizedBox(width: AppTokens.s6),
              ScPill(context.tr(run.triggerKind)),
            ],
            const Spacer(),
            if (run.isRunning)
              ScButton.icon(
                icon: Icons.stop_circle_outlined,
                size: ScButtonSize.sm,
                variant: ScButtonVariant.ghost,
                tooltip: context.tr('Cancel run'),
                onPressed: () => _guard(
                    context, () => ref.read(backgroundApiProvider).cancelRun(run.id)),
              ),
            Expanded(
              flex: 2,
              child: Text(
                run.error ?? run.result ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: run.isFailure ? c.danger : c.textMuted,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── shared bits ─────────────────────────────────────────────────────────────

Color bgStatusColor(String status, AppColors c) => switch (status) {
      'running' => c.accent,
      'success' || 'active' => c.success,
      'error' || 'timeout' || 'failed' => c.danger,
      'skipped' => c.textMuted,
      'paused' || 'cancelled' => c.warning,
      'completed' => c.textSecondary,
      _ => c.textSecondary,
    };

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final String status;

  @override
  Widget build(BuildContext context) => ScPill.colored(
      context.tr(status), bgStatusColor(status, context.colors));
}

class _WindowPicker extends ConsumerWidget {
  const _WindowPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ScSegmented<String>(
      segments: const [
        ScSegment('24h', '24h'),
        ScSegment('7d', '7d'),
        ScSegment('30d', '30d'),
      ],
      value: ref.watch(bgWindowProvider),
      onChanged: (v) => ref.read(bgWindowProvider.notifier).state = v,
    );
  }
}

class _InternalToggle extends ConsumerWidget {
  const _InternalToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(bgShowInternalProvider);
    return ScButton(
      icon: on ? Icons.visibility : Icons.visibility_off,
      label: context.tr('System'),
      variant: ScButtonVariant.ghost,
      tooltip: context.tr('Show core upkeep jobs (cognitive decay, maintenance, …)'),
      onPressed: () => ref.read(bgShowInternalProvider.notifier).state = !on,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => ScEmpty(
        message: '${context.tr('No background tasks')}\n'
            '${context.tr('Background tasks run on a schedule with nobody watching — periodic '
                'upkeep, unattended follow-up, an app\'s standing duties. Unlike a '
                'calendar schedule, they never reply to you; their output lands here.')}',
      );
}

class _ErrorPane extends StatelessWidget {
  const _ErrorPane({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.s16),
      child: Text(message,
          style: TextStyle(color: context.colors.danger, fontSize: 12)),
    );
  }
}

/// Run an action, surfacing the daemon's own error text.
///
/// The daemon says useful things here — quota exceeded, an app-owned task can't
/// be deleted, a run already in flight — so show its message rather than a
/// generic failure.
Future<T?> _guard<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } catch (e) {
    if (context.mounted) {
      final msg = e is Exception ? '$e'.replaceFirst(RegExp(r'^\w+Exception\(\d+\): '), '') : '$e';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
    return null;
  }
}
