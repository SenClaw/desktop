part of 'dashboard_screen.dart';

/// "Needs you": everything waiting on the person — browser actions to approve,
/// background tasks that keep failing, unread notifications — under one
/// heading with a count, and a quiet line when there is nothing.
const _needsYouCollapsedKey = 'senclaw:home-needs-you-collapsed';

/// Whether the person folded "Needs you" down to its heading. Remembered across
/// launches; a test without prefs starts unfolded.
final needsYouCollapsedProvider = StateProvider<bool>((ref) {
  try {
    return ref.read(prefsProvider).getBool(_needsYouCollapsedKey) ?? false;
  } catch (_) {
    return false;
  }
});

class _NeedsYou extends ConsumerWidget {
  const _NeedsYou({required this.unreadNotifs, required this.unreadChats});
  final List<AppNotification> unreadNotifs;
  final int unreadChats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final approvals =
        ref.watch(browserApprovalsProvider).valueOrNull ??
        const <PendingBrowserApproval>[];
    final failing =
        ref.watch(bgStatsProvider).valueOrNull?.attention ??
        const <BackgroundAttention>[];
    final notes = unreadNotifs.length + (unreadChats > 0 ? 1 : 0);
    final total = approvals.length + failing.length + notes;
    final collapsed = ref.watch(needsYouCollapsedProvider);
    void toggle() {
      ref.read(needsYouCollapsedProvider.notifier).state = !collapsed;
      try {
        ref.read(prefsProvider).setBool(_needsYouCollapsedKey, !collapsed);
      } catch (_) {}
    }

    final rows = <Widget>[
      for (final a in approvals) _ApprovalRow(approval: a),
      for (final a in failing.take(5))
        _NeedsRow(
          tone: ScTone.danger,
          title: a.title,
          detail: context.trArgs('{n}× failed', {'n': a.consecutiveFailures}),
          actions: [
            ScButton(
              label: context.tr('Open'),
              size: ScButtonSize.sm,
              onPressed: () {
                ref.read(bgSelectedTaskProvider.notifier).state = a.taskId;
                context.go('/automations?tab=background');
              },
            ),
          ],
        ),
      if (unreadChats > 0)
        _NeedsRow(
          tone: ScTone.accent,
          title: context.trPlural(
            unreadChats,
            '{n} unread chat message',
            '{n} unread chat messages',
          ),
          detail: context.tr('Across your conversations'),
          actions: [
            ScButton(
              label: context.tr('Open'),
              size: ScButtonSize.sm,
              onPressed: () => context.go('/chat'),
            ),
          ],
        ),
      for (final n in unreadNotifs.take(5))
        _NeedsRow(
          tone: ScTone.accent,
          title: n.title,
          detail: n.detail,
          actions: [
            ScButton(
              label: context.tr('Mark read'),
              size: ScButtonSize.sm,
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markRead(n.id),
            ),
          ],
        ),
    ];

    return ScCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      borderColor: total > 0 ? c.warning.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                context.tr('Needs you'),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (total > 0) ...[
                const SizedBox(width: AppTokens.s8),
                ScPill('$total', tone: ScTone.warning),
              ],
              const Spacer(),
              if (!collapsed && unreadNotifs.isNotEmpty) ...[
                ScButton(
                  label: context.tr('Mark all read'),
                  size: ScButtonSize.sm,
                  variant: ScButtonVariant.ghost,
                  onPressed: () =>
                      ref.read(notificationsProvider.notifier).clearAll(),
                ),
                const SizedBox(width: AppTokens.s4),
              ],
              ScButton(
                key: const ValueKey('needs-you-toggle'),
                label: context.tr(collapsed ? 'Show' : 'Hide'),
                icon: collapsed ? Icons.expand_more : Icons.expand_less,
                size: ScButtonSize.sm,
                variant: ScButtonVariant.ghost,
                onPressed: toggle,
              ),
            ],
          ),
          if (collapsed)
            const SizedBox(height: AppTokens.s8)
          else if (total == 0)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.s4, bottom: 8),
              child: Text(
                context.tr('Nothing is waiting on you.'),
                style: TextStyle(color: c.textMuted, fontSize: 12.5),
              ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.border),
              rows[i],
            ],
        ],
      ),
    );
  }
}

/// One flat line of "Needs you": status dot, title and detail, actions at the
/// right.
class _NeedsRow extends StatelessWidget {
  const _NeedsRow({
    required this.tone,
    required this.title,
    required this.detail,
    required this.actions,
  });
  final ScTone tone;
  final String title;
  final String detail;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          ScStatusDot(tone: tone),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppTokens.s12),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: AppTokens.s8),
            actions[i],
          ],
        ],
      ),
    );
  }
}

/// A browser action paused for the person: Decline / Approve in place. The
/// Approve step confirms first, same as the Settings → Browser card.
class _ApprovalRow extends ConsumerStatefulWidget {
  const _ApprovalRow({required this.approval});
  final PendingBrowserApproval approval;

  @override
  ConsumerState<_ApprovalRow> createState() => _ApprovalRowState();
}

class _ApprovalRowState extends ConsumerState<_ApprovalRow> {
  bool _busy = false;

  void _toast(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _decide({required bool approve}) async {
    final a = widget.approval;
    if (approve) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.tr('Approve')),
          content: Text(ctx.tr('SenClaw will do this in the browser now.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('Approve')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    setState(() => _busy = true);
    try {
      final outcome = await answerBrowserApproval(
        ref.read(apiClientProvider),
        a.approvalId,
        approve: approve,
      );
      if (!mounted) return;
      const paused = {'needs_approval', 'needs_user', 'needs_input'};
      final ended = !paused.contains(outcome.status);
      _toast(
        !approve && ended
            ? context.tr('Declined')
            : context.trArgs('The task went on: {status} — {message}', {
                'status': outcome.status,
                'message': outcome.message,
              }),
      );
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('$e');
    } finally {
      // A 404 means someone else answered it: the list is stale either way.
      ref.invalidate(browserApprovalsProvider);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.approval;
    return _NeedsRow(
      tone: ScTone.warning,
      title: a.action,
      detail: [a.goal, a.chat].where((e) => e.isNotEmpty).join(' · '),
      actions: [
        ScButton(
          label: context.tr('Decline'),
          size: ScButtonSize.sm,
          onPressed: _busy ? null : () => _decide(approve: false),
        ),
        ScButton(
          label: context.tr('Approve'),
          size: ScButtonSize.sm,
          variant: ScButtonVariant.primary,
          onPressed: _busy ? null : () => _decide(approve: true),
        ),
      ],
    );
  }
}

/// Today: the day's calendar events and schedule runs on one timeline.
class _TodayPanel extends ConsumerWidget {
  const _TodayPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final now = DateTime.now();
    bool isToday(DateTime d) =>
        d.year == now.year && d.month == now.month && d.day == now.day;
    final items = <({DateTime at, String title, bool schedule, bool allDay})>[
      for (final e
          in ref.watch(eventsProvider).valueOrNull ?? const <SpaceEvent>[])
        if (isToday(e.start))
          (at: e.start, title: e.title, schedule: false, allDay: e.allDay),
      for (final sc
          in ref.watch(schedulesProvider).valueOrNull ?? const <SpaceSchedule>[])
        if (_parseTs(sc.nextRun) case final at? when isToday(at))
          (at: at, title: sc.label, schedule: true, allDay: false),
    ]..sort((a, b) => a.at.compareTo(b.at));
    final fmt = DateFormat.Hm();
    return _Panel(
      title: context.tr('Today'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            _EmptyHint(
              context.tr('Nothing on the calendar or schedules today.'),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.border),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: Text(
                        items[i].allDay
                            ? context.tr('All day')
                            : fmt.format(items[i].at),
                        style: scMono(size: 12, color: c.textSecondary),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        items[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textPrimary, fontSize: 13.5),
                      ),
                    ),
                    ScPill(
                      items[i].schedule
                          ? context.tr('schedule')
                          : context.tr('event'),
                      tone: items[i].schedule ? ScTone.accent : ScTone.neutral,
                    ),
                  ],
                ),
              ),
            ],
          const SizedBox(height: AppTokens.s8),
          Wrap(
            spacing: AppTokens.s16,
            runSpacing: AppTokens.s4,
            children: [
              _PanelLink(
                context.tr('Open calendar'),
                () => context.go('/space?tab=calendar'),
              ),
              _PanelLink(
                context.tr('Manage schedules'),
                () => context.go('/automations?tab=schedules'),
              ),
              _PanelLink(
                context.tr('New event'),
                () => showCreateEventDialog(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Continue: the projects most recently worked in and the latest chats, to
/// jump back into one.
class _ContinuePanel extends ConsumerWidget {
  const _ContinuePanel({required this.groups});
  final List<GroupInfo> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final projects = [
      ...(ref.watch(projectsProvider).valueOrNull ?? const <Project>[])
          .where((p) => p.archivedAt == null),
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final chats = [...groups]
      ..sort((a, b) => (b.lastActivity ?? 0).compareTo(a.lastActivity ?? 0));
    final rows = <Widget>[
      for (final p in projects.take(3))
        _ContinueRow(
          icon: Icons.folder_outlined,
          title: p.name,
          trailing: context.trPlural(
            p.chatCount,
            '{n} session',
            '{n} sessions',
          ),
          onTap: () {
            ref.read(openProjectProvider.notifier).state = p.id;
            context.go('/projects?tab=projects');
          },
        ),
      for (final g in chats.take(5))
        _ContinueRow(
          icon: Icons.chat_bubble_outline,
          title: g.name,
          trailing: g.unread > 0
              ? '${g.unread}'
              : _relativeTime(context, g.lastActivity),
          unread: g.unread > 0,
          onTap: () {
            ref.read(selectedJidProvider.notifier).state = g.jid;
            context.go('/chat');
          },
        ),
    ];
    return _Panel(
      title: context.tr('Continue'),
      child: rows.isEmpty
          ? _EmptyHint(
              context.tr('No chats yet — start one from the Chat tab.'),
            )
          : Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.border),
                  rows[i],
                ],
              ],
            ),
    );
  }
}

class _ContinueRow extends StatelessWidget {
  const _ContinueRow({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.onTap,
    this.unread = false,
  });
  final IconData icon;
  final String title;
  final String trailing;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 15, color: c.textSecondary),
            const SizedBox(width: AppTokens.s12),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textPrimary, fontSize: 13.5),
              ),
            ),
            const SizedBox(width: AppTokens.s8),
            if (unread)
              ScPill(trailing, tone: ScTone.accent)
            else
              Text(trailing, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}
