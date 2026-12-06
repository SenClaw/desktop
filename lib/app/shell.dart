import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:window_manager/window_manager.dart';
import '../core/config/app_config.dart';
import '../core/i18n/l10n.dart';
import '../core/transport/connection.dart';
import '../core/transport/ws_client.dart';
import '../core/update/update_announcer.dart';
import '../core/update/update_provider.dart';
import '../features/background/bg_processes.dart' show bgRunningCountProvider;
import '../features/chat/notifications.dart' show NotificationsBell;
import '../features/settings/settings_screen.dart' show settingsSectionProvider;
import '../features/space/space_providers.dart';
import '../features/space/space_screen.dart' show RunningAppsLayer;
import '../theme/tokens.dart';
import '../widgets/core_mismatch_banner.dart';
import 'command_palette.dart';
import 'hub_page.dart';
import 'nav.dart';

/// Height reserved at the top of the window for the macOS traffic-light
/// buttons (the title bar is hidden, so they float over the content).
const double _kMacTitleBar = 28;
bool get _isMacOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// The persistent app frame: a draggable macOS title strip on top (so the
/// traffic lights don't overlap the UI), then the icon rail + routed content.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final location = GoRouterState.of(context).uri.path;

    final frame = Row(
      children: [
        _NavRail(location: location),
        Container(width: 1, color: c.border),
        Expanded(
          child: Column(
            children: [
              // A daemon the app adopted that is another build than its own
              // core (see core_version.dart); nothing at all otherwise.
              const CoreMismatchBanner(),
              Expanded(
                child: Stack(
                  children: [
                    child,
                    // Running Space apps stay mounted here so they keep running
                    // while the user is on other screens; shown only on /apps
                    // when active.
                    // Below the Apps hub's header, so its tabs stay reachable.
                    Positioned.fill(
                      top: HubPage.headerHeight,
                      child: Consumer(
                        builder: (context, ref, _) {
                          final active = ref.watch(runningAppsProvider).active;
                          // Only over the Apps launcher, not its Widgets/Manage tabs.
                          final tab = GoRouterState.of(
                            context,
                          ).uri.queryParameters['tab'];
                          final show =
                              location.startsWith('/apps') &&
                              (tab == null || tab == 'launcher') &&
                              active != null;
                          return Offstage(
                            offstage: !show,
                            child: const RunningAppsLayer(),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    // A new release announces itself here, as a modal — see [UpdateAnnouncer].
    // Wrapping the whole shell keeps the popup alive across navigation.
    return UpdateAnnouncer(
      onOpenUpdates: () => openUpdatesPage(context, ref),
      // ⌘K / Ctrl+K opens the command palette from anywhere in the window.
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
              showCommandPalette(context),
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              showCommandPalette(context),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: c.bg,
            body: _isMacOS
                ? Column(
                    children: [
                      // Reserve + drag the traffic-light strip.
                      GestureDetector(
                        onPanStart: (_) => windowManager.startDragging(),
                        child: Container(
                          height: _kMacTitleBar,
                          color: c.sidebar,
                        ),
                      ),
                      Expanded(child: frame),
                    ],
                  )
                : frame,
          ),
        ),
      ),
    );
  }
}

/// Settings → Updates. Both entry points into the update flow (the popup and
/// the version label in the rail) go through here, so neither can land on the
/// Settings screen showing some other section.
void openUpdatesPage(BuildContext context, WidgetRef ref) {
  ref.read(settingsSectionProvider.notifier).state = 'updates';
  context.go('/settings');
}

/// Settings → Runtime. The landing spot for every runtime-missing banner
/// (OCR/TTS/Whisper/Decision settings, voice features) so "Open Runtime
/// settings" always means the same place, same as [openUpdatesPage] above.
void openRuntimeSettings(BuildContext context, WidgetRef ref) {
  ref.read(settingsSectionProvider.notifier).state = 'runtime';
  context.go('/settings');
}

/// Settings → Decision (Laya): where a decision checkpoint is installed.
void openDecisionSettings(BuildContext context, WidgetRef ref) {
  ref.read(settingsSectionProvider.notifier).state = 'decision';
  context.go('/settings');
}

class _NavRail extends ConsumerWidget {
  const _NavRail({required this.location});
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    // Programs an agent left running show on the Automations item.
    final running = ref.watch(bgRunningCountProvider);
    Widget item(NavSection s) => _RailItem(
      section: s,
      active: s.isActive(location),
      badge: s.path == '/automations' ? running : 0,
      onTap: () => context.go(s.path),
    );
    return Container(
      width: AppTokens.railWidth,
      color: c.sidebar,
      child: Column(
        children: [
          const SizedBox(height: AppTokens.s16),
          _Logo(),
          const SizedBox(height: AppTokens.s12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: AppTokens.s4),
              children: [for (final s in navSections) item(s)],
            ),
          ),
          for (final s in navFooterSections) item(s),
          // Global notifications bell — discoverable from every screen.
          const NotificationsBell(),
          _StatusItem(active: location.startsWith('/status')),
          item(navSettings),
          const SizedBox(height: AppTokens.s4),
          const _VersionLabel(),
          const SizedBox(height: AppTokens.s12),
        ],
      ),
    );
  }
}

/// Version in the rail's footer, doubling as the update affordance: a dot
/// appears when a newer release is out, and clicking opens Settings → Updates.
/// This is the spot users already glance at to see what they are running.
class _VersionLabel extends ConsumerWidget {
  const _VersionLabel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final hasUpdate = ref.watch(updateProvider).hasUpdate;
    final label = Text(
      kIsDevBuild ? 'dev' : 'v$kAppVersion',
      style: TextStyle(
        color: hasUpdate ? c.accent : c.textMuted,
        fontSize: 9,
        fontFamily: AppTokens.fontMono,
      ),
    );

    if (!hasUpdate) return label;

    return Tooltip(
      message: context.tr('Update available'),
      child: InkWell(
        onTap: () => openUpdatesPage(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.s4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: c.accent,
                  shape: BoxShape.circle,
                ),
              ),
              label,
            ],
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // The real app icon (rounded) instead of the old gradient "S" placeholder.
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.rMd),
      child: Image.asset(
        'assets/branding/senclaw_icon_1024.png',
        width: 36,
        height: 36,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.section,
    required this.active,
    required this.onTap,
    this.badge = 0,
  });
  final NavSection section;
  final bool active;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _RailButton(
      label: context.tr(section.label),
      active: active,
      onTap: onTap,
      child: Badge(
        isLabelVisible: badge > 0,
        label: Text('$badge'),
        child: Icon(
          section.icon,
          size: 20,
          color: active ? c.accent : c.textMuted,
        ),
      ),
    );
  }
}

/// Icon over a short label — the shape every rail destination shares.
class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.label,
    required this.active,
    required this.onTap,
    required this.child,
    this.tooltip,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final button = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s6,
        vertical: AppTokens.s2,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.s6),
          decoration: BoxDecoration(
            color: active ? c.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.rMd),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 22, child: Center(child: child)),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: active ? c.accent : c.textMuted,
                      fontSize: 10,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null
        ? button
        : Tooltip(message: tooltip!, preferBelow: false, child: button);
  }
}

/// The daemon connection dot, labelled Status: opens the Status page (daemon,
/// ports, logs, usage), which works even while the daemon is down.
class _StatusItem extends ConsumerWidget {
  const _StatusItem({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(wsStatusProvider).value ?? WsStatus.disconnected;
    final (color, label) = switch (status) {
      WsStatus.connected => (AppTokens.success, 'Connected'),
      WsStatus.connecting => (AppTokens.warning, 'Connecting…'),
      WsStatus.disconnected => (AppTokens.danger, 'Offline'),
    };
    return _RailButton(
      label: context.tr('Status'),
      active: active,
      tooltip: context.trArgs('Daemon: {status} · open Status', {
        'status': context.tr(label),
      }),
      onTap: () => context.go('/status'),
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
          ],
        ),
      ),
    );
  }
}
