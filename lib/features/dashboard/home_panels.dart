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
        ref.watch(browserApprovalsProvider).valueOrNull?.length ?? 0;
    final failing =
        ref.watch(bgStatsProvider).valueOrNull?.attention.length ?? 0;
    final notes = unreadNotifs.length + (unreadChats > 0 ? 1 : 0);
    final total = approvals + failing + notes;
    final collapsed = ref.watch(needsYouCollapsedProvider);
    void toggle() {
      ref.read(needsYouCollapsedProvider.notifier).state = !collapsed;
      try {
        ref.read(prefsProvider).setBool(_needsYouCollapsedKey, !collapsed);
      } catch (_) {}
    }

    return Container(
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        border: Border.all(
            color: total > 0
                ? AppTokens.warning.withValues(alpha: 0.45)
                : c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.priority_high_rounded,
                size: 16, color: total > 0 ? AppTokens.warning : c.textMuted),
            const SizedBox(width: AppTokens.s8),
            Text(context.tr('Needs you'),
                style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700)),
            if (total > 0) ...[
              const SizedBox(width: AppTokens.s8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: AppTokens.warning.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppTokens.rFull),
                ),
                child: Text('$total',
                    style: const TextStyle(
                        color: AppTokens.warning,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
              ),
            ],
            const Spacer(),
            TextButton.icon(
              key: const ValueKey('needs-you-toggle'),
              onPressed: toggle,
              style: TextButton.styleFrom(
                  foregroundColor: c.textMuted,
                  visualDensity: VisualDensity.compact),
              icon: Icon(
                  collapsed ? Icons.expand_more : Icons.expand_less,
                  size: 16),
              label: Text(context.tr(collapsed ? 'Show' : 'Hide'),
                  style: const TextStyle(fontSize: 12.5)),
            ),
          ]),
          if (collapsed)
            const SizedBox.shrink()
          else if (total == 0)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.s8),
              child: Text(context.tr('Nothing is waiting on you.'),
                  style: TextStyle(color: c.textMuted, fontSize: 12.5)),
            )
          else ...[
            const SizedBox(height: AppTokens.s12),
            const BrowserApprovalsCard(),
            const _BgAttention(),
            if (notes > 0)
              _NotificationsAlert(
                notifs: unreadNotifs,
                unreadChats: unreadChats,
              ),
          ],
        ],
      ),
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
      icon: Icons.today_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (items.isEmpty)
            _EmptyHint(
                context.tr('Nothing on the calendar or schedules today.'))
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.border),
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s16, vertical: AppTokens.s8),
                child: Row(children: [
                  SizedBox(
                    width: 64,
                    child: Text(
                        items[i].allDay
                            ? context.tr('All day')
                            : fmt.format(items[i].at),
                        style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ),
                  Expanded(
                    child: Text(items[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textPrimary, fontSize: 13)),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(
                      color: items[i].schedule ? c.accentSoft : c.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppTokens.rFull),
                    ),
                    child: Text(
                        items[i].schedule
                            ? context.tr('schedule')
                            : context.tr('event'),
                        style: TextStyle(
                            color:
                                items[i].schedule ? c.accent : c.textSecondary,
                            fontSize: 11)),
                  ),
                ]),
              ),
            ],
          Divider(height: 1, color: c.border),
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.s8, vertical: AppTokens.s4),
            child: Wrap(spacing: AppTokens.s4, children: [
              TextButton.icon(
                onPressed: () => context.go('/space?tab=calendar'),
                icon: const Icon(Icons.calendar_month_outlined, size: 15),
                label: Text(context.tr('Open calendar')),
              ),
              TextButton.icon(
                onPressed: () => context.go('/automations?tab=schedules'),
                icon: const Icon(Icons.schedule_outlined, size: 15),
                label: Text(context.tr('Manage schedules')),
              ),
              TextButton.icon(
                onPressed: () => showCreateEventDialog(context),
                icon: const Icon(Icons.add, size: 15),
                label: Text(context.tr('New event')),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Continue: the projects most recently worked in, to jump back into one.
class _ContinueProjects extends ConsumerWidget {
  const _ContinueProjects();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final projects = [
      ...(ref.watch(projectsProvider).valueOrNull ?? const <Project>[])
          .where((p) => p.archivedAt == null),
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (projects.isEmpty) return const SizedBox.shrink();
    final top = projects.take(4).toList();
    return _Panel(
      title: context.tr('Continue'),
      icon: Icons.folder_special_outlined,
      child: Column(
        children: [
          for (var i = 0; i < top.length; i++) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            InkWell(
              onTap: () {
                ref.read(openProjectProvider.notifier).state = top[i].id;
                context.go('/projects?tab=projects');
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s16, vertical: AppTokens.s8),
                child: Row(children: [
                  Icon(Icons.folder_outlined, size: 16, color: c.accent),
                  const SizedBox(width: AppTokens.s12),
                  Expanded(
                    child: Text(top[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textPrimary, fontSize: 13)),
                  ),
                  Text(
                      context.trPlural(
                          top[i].chatCount, '{n} session', '{n} sessions'),
                      style: TextStyle(color: c.textMuted, fontSize: 12)),
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
