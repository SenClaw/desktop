import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/background/background_screen.dart';
import '../features/background/bg_processes.dart'
    show BgProcessesPanel, bgRunningCountProvider;
import '../features/cognitive/cognitive_screen.dart' show CognitiveScreen;
import '../features/datagen/datagen_screen.dart';
import '../features/diagnostics/diagnostics_screen.dart';
import '../features/diagnostics/status_overview.dart';
import '../features/kanban/kanban_screen.dart';
import '../features/kanban/kanban_templates_panel.dart'
    show KanbanTemplatesPanel;
import '../features/plugins/cowork_panel.dart' show CoworkPanel;
import '../features/plugins/widgets_panel.dart'
    show
        WidgetsManagePanel,
        widgetCatalogProvider,
        flowDefaultsProvider,
        installedAppIdsProvider;
import '../features/projects/projects_screen.dart';
import '../features/settings/settings_screen.dart' show SpaceAppsSection;
import '../features/space/space_screen.dart'
    show NotesScreen, CalendarScreen, SpaceAppsScreen, SchedulesPanel;
import '../features/usage/usage_screen.dart';
import '../features/wiki/wiki_screen.dart';
import '../features/workflow/workflow_panel.dart' show WorkflowPanel;
import '../core/i18n/l10n.dart';
import '../theme/tokens.dart';
import '../widgets/refresh_on_mount.dart';
import 'hub_page.dart';

/// Projects: projects, every board, cowork teams and the templates both start
/// from. A board or team belongs with the project it works in, so the screens
/// that used to be the Kanban rail item and Plugins → Kanban / Cowork live here.
class ProjectsHub extends StatelessWidget {
  const ProjectsHub({super.key, this.tab});
  final String? tab;

  @override
  Widget build(BuildContext context) => HubPage(
        title: context.tr('Projects'),
        subtitle: context.tr(
            'Folders your sessions and boards work in, with their teams'),
        basePath: '/projects',
        current: tab,
        tabs: [
          HubTab(
              key: 'projects',
              label: 'Projects',
              builder: (_) => const ProjectsScreen()),
          HubTab(
              key: 'boards',
              label: 'Boards',
              builder: (_) => const KanbanScreen()),
          HubTab(
              key: 'teams',
              label: 'Teams',
              builder: (_) => const CoworkPanel()),
          HubTab(
              key: 'templates',
              label: 'Board templates',
              builder: (_) => const KanbanTemplatesPanel()),
        ],
      );
}

/// Space: what you keep and the agent reads — notes, calendar, wiki and the
/// knowledge graph (which used to sit inside Plugins and behind a hidden route).
class SpaceHub extends StatelessWidget {
  const SpaceHub({super.key, this.tab});
  final String? tab;

  @override
  Widget build(BuildContext context) => HubPage(
        title: context.tr('Space'),
        searchHint: 'Search notes, wiki, facts…',
        subtitle: context.tr(
            'Notes, calendar, wiki and knowledge your agents can read'),
        basePath: '/space',
        current: tab,
        tabs: [
          HubTab(
              key: 'notes', label: 'Notes', builder: (_) => const NotesScreen()),
          HubTab(
              key: 'calendar',
              label: 'Calendar',
              builder: (_) => const CalendarScreen()),
          HubTab(key: 'wiki', label: 'Wiki', builder: (_) => const WikiScreen()),
          HubTab(
              key: 'knowledge',
              label: 'Knowledge',
              builder: (_) => const CognitiveScreen()),
        ],
      );
}

/// Apps: run them, place their widgets, manage installs. Joins the old Apps
/// rail item with Plugins → Space Apps and Plugins → Widget.
class AppsHub extends StatelessWidget {
  const AppsHub({super.key, this.tab});
  final String? tab;

  @override
  Widget build(BuildContext context) => HubPage(
        title: context.tr('Apps'),
        searchHint: 'Search apps…',
        basePath: '/apps',
        current: tab,
        tabs: [
          HubTab(
              key: 'launcher',
              label: 'Launcher',
              builder: (_) => const SpaceAppsScreen()),
          HubTab(
            key: 'widgets',
            label: 'Widgets',
            builder: (_) => RefreshOnMount(
                key: const ValueKey('widgets'),
                providers: [
                  widgetCatalogProvider,
                  flowDefaultsProvider,
                  installedAppIdsProvider,
                ],
                child: const WidgetsManagePanel()),
          ),
          HubTab(
              key: 'manage',
              label: 'Manage',
              builder: (_) => const SpaceAppsSection()),
        ],
      );
}

/// Automations: everything SenClaw runs by itself. Schedules (run in a chat and
/// reply to you) and background tasks (unattended, write a run record) stay
/// separate tabs on purpose — only their home is shared.
class AutomationsHub extends ConsumerWidget {
  const AutomationsHub({super.key, this.tab});
  final String? tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) => HubPage(
        title: context.tr('Automations'),
        subtitle: context.tr(
            'Schedules, background tasks, workflows, processes and datasets'),
        basePath: '/automations',
        current: tab ?? 'background',
        tabs: [
          HubTab(
              key: 'background',
              label: 'Background',
              builder: (_) => const BackgroundScreen()),
          HubTab(
              key: 'schedules',
              label: 'Schedules',
              builder: (_) => const SchedulesPanel()),
          HubTab(
              key: 'workflows',
              label: 'Workflows',
              builder: (_) => const WorkflowPanel()),
          HubTab(
            key: 'processes',
            label: 'Processes',
            badge: ref.watch(bgRunningCountProvider),
            builder: (_) => ListView(
              padding: const EdgeInsets.all(AppTokens.s16),
              children: const [BgProcessesPanel()],
            ),
          ),
          HubTab(
              key: 'datasets',
              label: 'Datasets',
              builder: (_) => const DatagenScreen()),
        ],
      );
}

/// Status: the daemon (ports, logs, restart — usable while it is down) and
/// token usage. Opened from the connection dot at the foot of the rail.
class StatusHub extends StatelessWidget {
  const StatusHub({super.key, this.tab});
  final String? tab;

  @override
  Widget build(BuildContext context) => HubPage(
        title: context.tr('Status'),
        basePath: '/status',
        current: tab,
        tabs: [
          HubTab(
              key: 'overview',
              label: 'Overview',
              builder: (_) => const StatusOverview()),
          HubTab(
              key: 'daemon',
              label: 'Daemon',
              builder: (_) => const DiagnosticsScreen()),
          HubTab(
              key: 'usage', label: 'Usage', builder: (_) => const UsageScreen()),
        ],
      );
}
