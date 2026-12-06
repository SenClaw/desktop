import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/mini_chat_screen.dart';
import '../features/cowork/cowork_screen.dart';
import '../features/plugins/plugins_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/workflow/workflow_runs_screen.dart';
import 'hub_page.dart';
import 'hubs.dart';
import 'shell.dart';

/// Routes that moved into a hub tab when the rail was regrouped, and where they
/// went. Old links, tray menu items and buttons that still `go` there land on
/// the right tab instead of a blank page.
const legacyRedirects = <String, String>{
  '/notes': '/space?tab=notes',
  '/calendar': '/space?tab=calendar',
  '/wiki': '/space?tab=wiki',
  '/cognitive': '/space?tab=knowledge',
  '/kanban': '/projects?tab=boards',
  '/background': '/automations?tab=background',
  '/datagen': '/automations?tab=datasets',
  '/usage': '/status?tab=usage',
  '/diagnostics': '/status?tab=daemon',
  '/plugins': '/extensions',
};

/// App routing. A single [ShellRoute] keeps the nav rail mounted while the
/// content pane swaps. Deep links like `/chat/<jid>` are handled inside Chat.
final appRouter = GoRouter(
  initialLocation: '/dashboard',
  routes: [
    // The tray mini-chat normally runs as its OWN native window (a separate
    // Flutter engine via desktop_multi_window). This route is the DEBUG-only
    // in-main preview (hot-reloadable) opened from the tray "Mini chat
    // (preview)" item — separate-engine windows can't be hot-reloaded.
    GoRoute(
      path: '/mini',
      pageBuilder: (context, state) => _noTransition(const MiniChatScreen()),
    ),
    for (final e in legacyRedirects.entries)
      GoRoute(path: e.key, redirect: (_, _) => e.value),
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
          path: '/dashboard',
          pageBuilder: (context, state) => _noTransition(const DashboardScreen()),
        ),
        GoRoute(
          path: '/chat',
          pageBuilder: (context, state) => _noTransition(const ChatScreen()),
        ),
        GoRoute(
          path: '/projects',
          pageBuilder: (context, state) =>
              _noTransition(ProjectsHub(tab: HubPage.tabOf(state))),
        ),
        // A cowork team's full board — "Open" on Projects → Teams and the
        // chat's "Open Cowork board" button come here. No rail item of its own:
        // the rail lights Projects.
        GoRoute(
          path: '/cowork',
          pageBuilder: (context, state) => _noTransition(const CoworkScreen()),
        ),
        GoRoute(
          path: '/space',
          pageBuilder: (context, state) =>
              _noTransition(SpaceHub(tab: HubPage.tabOf(state))),
        ),
        GoRoute(
          path: '/apps',
          pageBuilder: (context, state) =>
              _noTransition(AppsHub(tab: HubPage.tabOf(state))),
        ),
        GoRoute(
          path: '/automations',
          pageBuilder: (context, state) =>
              _noTransition(AutomationsHub(tab: HubPage.tabOf(state))),
        ),
        // Workflow run history — reached from Automations → Workflows and
        // automatically after triggering a run. The rail lights Automations.
        GoRoute(
          path: '/workflow-runs',
          pageBuilder: (context, state) =>
              _noTransition(const WorkflowRunsScreen()),
        ),
        GoRoute(
          path: '/extensions',
          pageBuilder: (context, state) => _noTransition(const PluginsScreen()),
        ),
        GoRoute(
          path: '/status',
          pageBuilder: (context, state) =>
              _noTransition(StatusHub(tab: HubPage.tabOf(state))),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) => _noTransition(const SettingsScreen()),
        ),
      ],
    ),
  ],
);

NoTransitionPage _noTransition(Widget child) => NoTransitionPage(child: child);
