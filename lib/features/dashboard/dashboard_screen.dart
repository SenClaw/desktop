import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../models/space_models.dart';
import '../../core/i18n/l10n.dart';
import '../../models/group.dart';
import '../../theme/tokens.dart';
import '../../widgets/section_scaffold.dart';
import '../../widgets/ui/ui.dart';
import '../../core/transport/api_client.dart';
import '../../core/transport/connection.dart' show apiClientProvider;
import '../chat/agent_states_provider.dart';
import '../chat/agents_provider.dart';
import '../chat/groups_provider.dart';
import '../chat/notifications.dart';
import '../chat/voice_chat_overlay.dart';
import '../dock/dispatch_provider.dart';
import '../background/background_providers.dart'
    show bgStatsProvider, bgSelectedTaskProvider;
import '../settings/browser_models.dart'
    show browserApprovalsProvider, PendingBrowserApproval, answerBrowserApproval;
import '../projects/projects_provider.dart'
    show projectsProvider, openProjectProvider;
import '../../models/project.dart' show Project;
import '../../models/background_models.dart' show BackgroundAttention;
import '../space/space_providers.dart';
import '../space/space_screen.dart'
    show showCreateEventDialog, showDayEventsDialog, showCreateNoteDialog;
import '../../widgets/embedded_web.dart';
import '../../widgets/refresh_on_mount.dart';
import '../../app/command_palette.dart' show showCommandPalette;
import '../../core/prefs.dart' show prefsProvider;

part 'home_panels.dart';

/// Home: what needs you first, then today, then what to pick up again and what
/// is running. No vanity counts — each figure lives on the page that owns it.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Good night';
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    final agentStates = ref.watch(agentStatesProvider);
    final dispatch = ref.watch(dispatchProvider);
    final unreadNotifs = ref
        .watch(notificationsProvider)
        .where((n) => !n.read)
        .toList();
    final unreadChats = groups.fold<int>(0, (sum, g) => sum + g.unread);
    final pinnedAppIds = ref.watch(pinnedAppsProvider);
    final allApps = ref.watch(spaceAppsProvider).valueOrNull ?? const [];
    final pinnedApps = allApps
        .where((a) => pinnedAppIds.contains(a.id))
        .toList();
    final dashWidgets = ref.watch(dashboardWidgetsProvider);
    final appsWithWidgets = allApps.where((a) => a.widgets.isNotEmpty).toList();

    final activeChats = agentStates.entries
        .where((e) => kActiveStates.contains(e.value))
        .length;
    final runningDispatch = dispatch.parents
        .where((p) => p.status == 'running')
        .length;

    void refreshAll() {
      ref.invalidate(bgStatsProvider);
      // Reload installed apps so widget URLs pick up any port/registration
      // changes (a stale URL renders a blank widget).
      ref.invalidate(spaceAppsProvider);
    }

    return SectionScaffold(
      title: context.tr(_greeting()),
      subtitle: activeChats > 0
          ? context.trPlural(
              activeChats,
              '{n} agent working right now',
              '{n} agents working right now',
            )
          : context.tr('Your agents are standing by'),
      actions: [
        Tooltip(
          message: '⌘K / Ctrl+K',
          child: ScButton(
            label: context.tr('Search'),
            icon: Icons.search,
            onPressed: () => showCommandPalette(context),
          ),
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton(
          label: context.tr('Voice chat'),
          icon: Icons.mic_none,
          onPressed: () => showDefaultVoiceChat(context, ref),
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton(
          label: context.tr('New note'),
          icon: Icons.note_add_outlined,
          onPressed: () => showCreateNoteDialog(context),
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton.icon(
          tooltip: context.tr('Refresh'),
          icon: Icons.refresh,
          onPressed: refreshAll,
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton(
          label: context.tr('New chat'),
          icon: Icons.add,
          variant: ScButtonVariant.primary,
          onPressed: () => context.go('/chat'),
        ),
      ],
      // Re-read the failing background tasks each time Home opens: nothing
      // polls them.
      body: RefreshOnMount(
        providers: [bgStatsProvider],
        child: ListView(
          padding: const EdgeInsets.all(AppTokens.s24),
          children: [
            _NeedsYou(
              unreadNotifs: unreadNotifs,
              unreadChats: unreadChats,
            ),
            const SizedBox(height: AppTokens.s16),
            LayoutBuilder(
              builder: (context, cns) {
                final today = const _TodayPanel();
                final running = _ActivityPanel(
                  agentStates: agentStates,
                  groups: groups,
                  dispatch: dispatch,
                  runningDispatch: runningDispatch,
                );
                final cont = _ContinuePanel(groups: groups);
                // Apps and widgets you placed, then the month.
                final lower = <Widget>[
                  if (pinnedApps.isNotEmpty) _PinnedApps(apps: pinnedApps),
                  if (dashWidgets.isNotEmpty || appsWithWidgets.isNotEmpty)
                    _DashboardWidgets(
                      placed: dashWidgets,
                      allApps: allApps,
                      appsWithWidgets: appsWithWidgets,
                    ),
                  const _MiniCalendar(),
                ];
                const gap = AppTokens.s16;
                if (cns.maxWidth < 820) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final w in [today, running, cont, ...lower]) ...[
                        w,
                        const SizedBox(height: gap),
                      ],
                    ],
                  );
                }
                Widget cols(List<Widget> ws) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      Expanded(
                        child: i < ws.length ? ws[i] : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: today),
                          const SizedBox(width: gap),
                          Expanded(child: running),
                          const SizedBox(width: gap),
                          Expanded(child: cont),
                        ],
                      ),
                    ),
                    const SizedBox(height: gap),
                    cols(lower),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── Stats grid ───────────────────────────────────────────────────────────

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    this.trailing,
    required this.child,
  });
  final String title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ScCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          child,
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s12),
      child: Text(text, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
    );
  }
}

/// A link-styled text action at a panel's edge ("Open calendar").
class _PanelLink extends StatelessWidget {
  const _PanelLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Text(
        label,
        style: TextStyle(
          color: c.accent,
          fontSize: 12.5,
          decoration: TextDecoration.underline,
          decorationColor: c.accent,
        ),
      ),
    );
  }
}

// ── Pinned apps (quick launch) ───────────────────────────────────────────────

class _PinnedApps extends ConsumerWidget {
  const _PinnedApps({required this.apps});
  final List<SpaceApp> apps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Panel(
      title: context.tr('Pinned apps'),
      child: apps.isEmpty
          ? _EmptyHint(
              context.tr('No pinned apps — right-click an app to pin it.'),
            )
          : Padding(
              padding: const EdgeInsets.all(AppTokens.s16),
              child: Wrap(
                spacing: AppTokens.s12,
                runSpacing: AppTokens.s12,
                children: [
                  for (final app in apps)
                    _PinnedAppChip(
                      app: app,
                      running: ref.watch(runningAppsProvider).isRunning(app.id),
                      onTap: () {
                        ref.read(runningAppsProvider.notifier).open(app);
                        context.go('/apps');
                      },
                    ),
                ],
              ),
            ),
    );
  }
}

// ── Dashboard widgets (iOS-style embeddable app widgets) ─────────────────────

/// The host theme as the Space-app bridge string ('dark' | 'light').
String _embedTheme(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';

const _kWidgetSizes = ['small', 'medium', 'large'];

/// English label for a widget size id (`context.tr` it at the usage site).
String _sizeLabel(String s) => switch (s) {
  'small' => 'Small',
  'medium' => 'Medium',
  'large' => 'Large',
  _ => s,
};

class _DashboardWidgets extends ConsumerStatefulWidget {
  const _DashboardWidgets({
    required this.placed,
    required this.allApps,
    required this.appsWithWidgets,
  });
  final List<PlacedWidget> placed;
  final List<SpaceApp> allApps;
  final List<SpaceApp> appsWithWidgets;

  @override
  ConsumerState<_DashboardWidgets> createState() => _DashboardWidgetsState();
}

class _DashboardWidgetsState extends ConsumerState<_DashboardWidgets> {
  bool _edit = false;

  List<PlacedWidget> get placed => widget.placed;
  List<SpaceApp> get allApps => widget.allApps;

  /// Resolve a placed widget to its app + definition (null if uninstalled).
  (SpaceApp, AppWidgetDef)? _resolve(PlacedWidget pw) {
    final app = allApps.where((a) => a.id == pw.appId).firstOrNull;
    if (app == null) return null;
    final def = app.widgets.where((w) => w.id == pw.widgetId).firstOrNull;
    if (def == null) return null;
    return (app, def);
  }

  String _effSize(PlacedWidget pw, AppWidgetDef def) =>
      pw.sizeOverride ?? def.size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = _embedTheme(context);

    Widget body;
    if (placed.isEmpty) {
      body = ScEmpty(
        message: context.tr('No widgets yet — press "Add" to place one.'),
      );
    } else {
      // ONE grid for both view + edit. In edit mode each tile gains in-place
      // remove/resize controls and becomes drag-to-reorder.
      body = LayoutBuilder(
        builder: (context, cns) {
          const gap = AppTokens.s12;
          final colWidth = (cns.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < placed.length; i++)
                _gridTile(placed[i], i, colWidth, gap, theme, c),
            ],
          );
        },
      );
    }

    return _Panel(
      title: context.tr('Widgets'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScButton(
            label: context.tr('Add'),
            icon: Icons.add,
            size: ScButtonSize.sm,
            variant: ScButtonVariant.ghost,
            onPressed: () => _showAddWidgetDialog(context),
          ),
          if (placed.isNotEmpty)
            ScButton(
              label: context.tr(_edit ? 'Done' : 'Edit'),
              icon: _edit ? Icons.check : Icons.tune,
              size: ScButtonSize.sm,
              variant: ScButtonVariant.ghost,
              onPressed: () => setState(() => _edit = !_edit),
            ),
        ],
      ),
      child: body,
    );
  }

  (double, double) _dims(String size, double colWidth, double gap) {
    final wide = size == 'medium' || size == 'large';
    final tall = size == 'large';
    final width = wide ? colWidth * 2 + gap : colWidth;
    final height = tall ? 340.0 : 180.0;
    return (width, height);
  }

  /// One grid tile. View mode = clean live widget (no label). Edit mode = same
  /// live widget with in-place remove + resize controls, drag-to-reorder.
  Widget _gridTile(
    PlacedWidget pw,
    int index,
    double colWidth,
    double gap,
    String theme,
    AppColors c,
  ) {
    final resolved = _resolve(pw);
    if (resolved == null) return const SizedBox.shrink();
    final app = resolved.$1;
    final wDef = resolved.$2;
    final size = _effSize(pw, wDef);
    final (width, height) = _dims(size, colWidth, gap);

    final baseUrl = app.url.replaceAll(RegExp(r'/$'), '');
    final widgetUrl = '$baseUrl${wDef.entryUrl}?theme=$theme';

    final web = ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.rLg),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppTokens.rLg),
        ),
        child: embeddedWebView(
          widgetUrl,
          title: wDef.name,
          theme: theme,
          instanceKey: 'widget-${pw.key}',
        ),
      ),
    );

    // View mode: clean tile, NO label overlay.
    if (!_edit) {
      return SizedBox(width: width, height: height, child: web);
    }

    // Edit mode: absorb the webview's pointers so the tile drags; overlay
    // remove (top-left) + resize (bottom-right); drop a tile here to reorder.
    final notifier = ref.read(dashboardWidgetsProvider.notifier);
    final tile = SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: web),
          // Transparent Flutter layer composited ON TOP of the native webview —
          // reliably captures the long-press-drag (AbsorbPointer alone doesn't
          // stop a platform view from eating gestures) and blocks widget taps
          // while editing.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppTokens.rLg),
                  border: Border.all(
                    color: AppTokens.brand.withValues(alpha: 0.55),
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
          // Remove.
          Positioned(
            top: 4,
            left: 4,
            child: _circleBtn(
              Icons.remove,
              AppTokens.danger,
              () => notifier.remove(index),
            ),
          ),
          // Resize (cycles small → medium → large).
          Positioned(
            bottom: 6,
            right: 6,
            child: _sizeChip(size, () {
              final next =
                  _kWidgetSizes[(_kWidgetSizes.indexOf(size) + 1) %
                      _kWidgetSizes.length];
              notifier.setSize(index, next);
            }),
          ),
        ],
      ),
    );

    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != index,
      onAcceptWithDetails: (d) => notifier.reorder(d.data, index),
      builder: (ctx, cand, rej) {
        final over = cand.isNotEmpty;
        return AnimatedScale(
          scale: over ? 1.04 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: LongPressDraggable<int>(
            data: index,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: _dragFeedback(app, wDef, width, height, c),
            childWhenDragging: Opacity(opacity: 0.25, child: tile),
            child: tile,
          ),
        );
      },
    );
  }

  Widget _circleBtn(IconData icon, Color color, VoidCallback onTap) => Material(
    color: Colors.transparent,
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
        ),
        child: Icon(icon, size: 14, color: Colors.white),
      ),
    ),
  );

  Widget _sizeChip(String size, VoidCallback onTap) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(AppTokens.rFull),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(AppTokens.rFull),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.aspect_ratio, size: 12, color: Colors.white70),
            const SizedBox(width: 4),
            Text(
              context.tr(_sizeLabel(size)),
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _dragFeedback(
    SpaceApp app,
    AppWidgetDef wDef,
    double width,
    double height,
    AppColors c,
  ) => Material(
    color: Colors.transparent,
    child: Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        border: Border.all(color: AppTokens.brand, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(app.icon, style: const TextStyle(fontSize: 30)),
            const SizedBox(height: 6),
            Text(
              wDef.name,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _showAddWidgetDialog(BuildContext context) {
    final ref = this.ref;
    final appsWithWidgets = widget.appsWithWidgets;
    final c = context.colors;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Add widget')),
        content: SizedBox(
          width: 400,
          child: appsWithWidgets.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppTokens.s24),
                    child: Text(
                      ctx.tr(
                        'No widgets available.\n'
                        'Install an app that ships widgets to get started.',
                      ),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final app in appsWithWidgets) ...[
                        Padding(
                          padding: const EdgeInsets.only(
                            top: AppTokens.s12,
                            bottom: AppTokens.s8,
                          ),
                          child: Row(
                            children: [
                              Text(
                                app.icon,
                                style: const TextStyle(fontSize: 16),
                              ),
                              const SizedBox(width: AppTokens.s8),
                              Text(
                                app.name,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final w in app.widgets)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              w.size == 'small'
                                  ? Icons.crop_square
                                  : Icons.crop_landscape,
                              size: 18,
                              color: c.textSecondary,
                            ),
                            title: Text(
                              w.name,
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: w.description.isNotEmpty
                                ? Text(
                                    w.description,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: c.textMuted,
                                    ),
                                  )
                                : null,
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: c.surfaceAlt,
                                borderRadius: BorderRadius.circular(
                                  AppTokens.rSm,
                                ),
                              ),
                              child: Text(
                                ctx.tr(_sizeLabel(w.size)),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: c.textMuted,
                                ),
                              ),
                            ),
                            onTap: () {
                              ref
                                  .read(dashboardWidgetsProvider.notifier)
                                  .add(PlacedWidget(app.id, w.id));
                              Navigator.of(ctx).pop();
                            },
                          ),
                      ],
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.tr('Close')),
          ),
        ],
      ),
    );
  }
}

// ── Mini calendar ────────────────────────────────────────────────────────────

/// Compact month calendar for the current month with today highlighted and a
/// dot under days that have a Space event.
class _MiniCalendar extends ConsumerWidget {
  const _MiniCalendar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final events =
        ref.watch(eventsProvider).valueOrNull ?? const <SpaceEvent>[];
    final eventDays = <String>{
      for (final e in events) '${e.start.year}-${e.start.month}-${e.start.day}',
    };

    // weekday(): Mon=1..Sun=7 → Sunday-first leading offset.
    final lead = month.weekday % 7;
    final gridStart = month.subtract(Duration(days: lead));
    const dow = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

    return _Panel(
      title: DateFormat('MMMM yyyy').format(now),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.s16,
          AppTokens.s12,
          AppTokens.s16,
          AppTokens.s16,
        ),
        child: Column(
          children: [
            Row(
              children: [
                for (final d in dow)
                  Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          color: c.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.s8),
            for (var w = 0; w < 6; w++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s4),
                child: Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      _MiniDay(
                        day: gridStart.add(Duration(days: w * 7 + i)),
                        month: month,
                        now: now,
                        eventDays: eventDays,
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

class _MiniDay extends StatelessWidget {
  const _MiniDay({
    required this.day,
    required this.month,
    required this.now,
    required this.eventDays,
  });
  final DateTime day;
  final DateTime month;
  final DateTime now;
  final Set<String> eventDays;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final inMonth = day.month == month.month;
    final isToday =
        day.year == now.year && day.month == now.month && day.day == now.day;
    final hasEvent = eventDays.contains('${day.year}-${day.month}-${day.day}');
    return Expanded(
      child: Center(
        child: InkWell(
          onTap: () => showDayEventsDialog(context, day),
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isToday ? AppTokens.brand : Colors.transparent,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                      color: isToday
                          ? Colors.white
                          : (inMonth ? c.textSecondary : c.textMuted),
                    ),
                  ),
                ),
                if (hasEvent && !isToday)
                  Positioned(
                    bottom: 3,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: AppTokens.cyan,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PinnedAppChip extends StatelessWidget {
  const _PinnedAppChip({
    required this.app,
    required this.running,
    required this.onTap,
  });
  final SpaceApp app;
  final bool running;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.rLg),
      child: Container(
        width: 88,
        height: 76,
        padding: const EdgeInsets.all(AppTokens.s8),
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          border: Border.all(color: running ? c.success : c.border),
          borderRadius: BorderRadius.circular(AppTokens.rLg),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ScLetterIcon(app.name, size: 32),
            const SizedBox(height: AppTokens.s6),
            Text(
              app.name,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textPrimary, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Upcoming events ──────────────────────────────────────────────────────────

// ── Upcoming schedules ───────────────────────────────────────────────────────

/// Parse the daemon's next-run string (ISO-8601 or epoch ms) to local time.
DateTime? _parseTs(String? s) {
  if (s == null || s.isEmpty) return null;
  final asInt = int.tryParse(s);
  if (asInt != null) {
    return DateTime.fromMillisecondsSinceEpoch(asInt).toLocal();
  }
  return DateTime.tryParse(s)?.toLocal();
}

// ── Recent chats ───────────────────────────────────────────────────────────

String _relativeTime(BuildContext context, int? ms) {
  if (ms == null || ms == 0) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return context.tr('now');
  if (d.inMinutes < 60) return context.trArgs('{n}m', {'n': d.inMinutes});
  if (d.inHours < 24) return context.trArgs('{n}h', {'n': d.inHours});
  return context.trArgs('{n}d', {'n': d.inDays});
}

// ── Activity panel ─────────────────────────────────────────────────────────

class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel({
    required this.agentStates,
    required this.groups,
    required this.dispatch,
    required this.runningDispatch,
  });
  final Map<String, String> agentStates;
  final List<GroupInfo> groups;
  final DispatchState dispatch;
  final int runningDispatch;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = agentStates.entries
        .where((e) => kActiveStates.contains(e.value))
        .toList();
    String nameFor(String jid) => groups
        .firstWhere(
          (g) => g.jid == jid,
          orElse: () => GroupInfo(jid: jid, name: jid),
        )
        .name;
    final rows = <Widget>[
      for (final e in active.take(6))
        _ActivityRow(
          tone: ScTone.ok,
          label: nameFor(e.key),
          state: context.tr(_prettyState(e.value)),
        ),
      if (runningDispatch > 0)
        _ActivityRow(
          tone: ScTone.accent,
          label: context.trPlural(
            runningDispatch,
            '{n} dispatch run in progress',
            '{n} dispatch runs in progress',
          ),
          state: context.tr('running'),
        ),
    ];
    return _Panel(
      title: context.tr('Live activity'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows.isEmpty)
            _EmptyHint(context.tr('All agents idle.'))
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.border),
              rows[i],
            ],
          const SizedBox(height: AppTokens.s8),
          Align(
            alignment: Alignment.centerLeft,
            child: _PanelLink(
              context.tr('Open agent console'),
              () => context.go('/cowork'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.tone,
    required this.label,
    required this.state,
  });
  final ScTone tone;
  final String label;
  final String state;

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
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textPrimary, fontSize: 13.5),
            ),
          ),
          ScPill(state, tone: tone),
        ],
      ),
    );
  }
}

/// English label for a raw agent state (`context.tr` it at the usage site).
String _prettyState(String s) => switch (s) {
  'waiting_permission' => 'needs approval',
  'waiting_question' => 'needs input',
  _ => s,
};
