// Projects: the list, and a project's page with its five tabs.
//
// A project is a folder that sessions and kanban boards work in, with a
// context and facts of its own. Which project is open is
// `openProjectProvider` (the Kanban screen does the same with its boards), so
// other screens can land on a project without a route per project.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../models/project.dart';
import '../../theme/tokens.dart';
import '../../widgets/refresh_on_mount.dart';
import '../../widgets/section_scaffold.dart';
import 'project_boards_tab.dart';
import 'project_chats_tab.dart';
import 'project_context_tab.dart';
import 'project_dialogs.dart';
import 'project_facts_tab.dart';
import 'project_overview_tab.dart';
import 'project_widgets.dart';
import 'projects_provider.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Another window may have changed a project: reload when this one is back.
    ref.watch(projectsFocusRefreshProvider);
    final open = ref.watch(openProjectProvider);
    return RefreshOnMount(
      providers: [projectsProvider],
      child: open == null
          ? const _ProjectListView()
          : ProjectDetailView(key: ValueKey(open), projectId: open),
    );
  }
}

// ── List ──────────────────────────────────────────────────────────────────
class _ProjectListView extends ConsumerWidget {
  const _ProjectListView();

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final created = await showCreateProjectDialog(context);
    if (created != null) {
      ref.read(openProjectProvider.notifier).state = created.id;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final projects = ref.watch(projectsProvider);
    final showArchived = ref.watch(showArchivedProjectsProvider);
    return SectionScaffold(
      title: context.tr('Projects'),
      subtitle: context.tr(
        'A folder your sessions and boards work in, with a context and facts of its own',
      ),
      actions: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('Show archived'),
              style: TextStyle(color: c.textSecondary, fontSize: 12),
            ),
            const SizedBox(width: AppTokens.s4),
            Switch(
              value: showArchived,
              onChanged: (v) =>
                  ref.read(showArchivedProjectsProvider.notifier).state = v,
            ),
          ],
        ),
        const SizedBox(width: AppTokens.s4),
        IconButton(
          tooltip: context.tr('Refresh'),
          icon: const Icon(Icons.refresh, size: 18),
          onPressed: () => ref.invalidate(projectsProvider),
        ),
        const SizedBox(width: AppTokens.s4),
        FilledButton.icon(
          onPressed: () => _create(context, ref),
          icon: const Icon(Icons.add, size: 16),
          label: Text(context.tr('New project')),
        ),
      ],
      body: projects.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.trArgs('Load failed: {error}', {
                  'error': projectErrorText(context, e),
                }),
                style: TextStyle(color: c.textMuted),
              ),
              const SizedBox(height: AppTokens.s8),
              TextButton(
                onPressed: () => ref.invalidate(projectsProvider),
                child: Text(context.tr('Refresh')),
              ),
            ],
          ),
        ),
        data: (all) {
          final list = showArchived
              ? all
              : all.where((p) => !p.archived).toList();
          if (list.isEmpty) {
            return _Empty(
              hasArchived: all.any((p) => p.archived),
              onCreate: () => _create(context, ref),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(AppTokens.s24),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 360,
              mainAxisExtent: 148,
              crossAxisSpacing: AppTokens.s16,
              mainAxisSpacing: AppTokens.s16,
            ),
            itemCount: list.length,
            itemBuilder: (_, i) => _ProjectTile(project: list[i]),
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.hasArchived, required this.onCreate});
  final bool hasArchived;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.folder_special_outlined, size: 48, color: c.textMuted),
          const SizedBox(height: AppTokens.s12),
          Text(
            context.tr('No projects yet'),
            style: TextStyle(color: c.textSecondary, fontSize: 15),
          ),
          const SizedBox(height: AppTokens.s4),
          Text(
            hasArchived
                ? context.tr(
                    'Archived projects are hidden — turn on “Show archived”.',
                  )
                : context.tr(
                    'Create a project to give sessions and boards a folder, a context and facts of their own.',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          const SizedBox(height: AppTokens.s16),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add, size: 16),
            label: Text(context.tr('New project')),
          ),
        ],
      ),
    );
  }
}

class _ProjectTile extends ConsumerWidget {
  const _ProjectTile({required this.project});
  final Project project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final p = project;
    final tint = p.archived ? c.textMuted : c.accent;
    Widget chip(String text, {Color? color}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(
          color: (color ?? c.textMuted).withValues(alpha: 0.5),
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(color: color ?? c.textMuted, fontSize: 11),
      ),
    );
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(AppTokens.rLg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        onTap: () => ref.read(openProjectProvider.notifier).state = p.id,
        child: Container(
          padding: const EdgeInsets.all(AppTokens.s16),
          decoration: BoxDecoration(
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppTokens.rLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppTokens.rMd),
                    ),
                    child: Icon(
                      Icons.folder_special_outlined,
                      size: 20,
                      color: tint,
                    ),
                  ),
                  const SizedBox(width: AppTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.archived ? c.textMuted : c.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          p.root,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textMuted,
                            fontSize: 11.5,
                            fontFamily: AppTokens.fontMono,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (p.description.isNotEmpty) ...[
                const SizedBox(height: AppTokens.s8),
                Text(
                  p.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textSecondary, fontSize: 12.5),
                ),
              ],
              const Spacer(),
              Wrap(
                spacing: AppTokens.s4,
                runSpacing: AppTokens.s4,
                children: [
                  if (!p.rootExists)
                    chip(
                      context.tr('Folder missing'),
                      color: AppTokens.warning,
                    ),
                  if (p.archived) chip(context.tr('Archived')),
                  chip(context.trArgs('{n} sessions', {'n': p.chatCount})),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Detail ────────────────────────────────────────────────────────────────
class ProjectDetailView extends ConsumerWidget {
  const ProjectDetailView({super.key, required this.projectId});
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final project = ref.watch(projectProvider(projectId));
    final p = project.valueOrNull;

    void back() => ref.read(openProjectProvider.notifier).state = null;

    void refresh() {
      ref.invalidate(projectProvider(projectId));
      ref.invalidate(projectsProvider);
      ref.invalidate(projectContextProvider(projectId));
      ref.invalidate(projectChatsProvider(projectId));
      ref.invalidate(projectBoardsProvider(projectId));
      ref.invalidate(projectFactsProvider);
    }

    // The page draws its own header (the project's name is the title, so it
    // stays visible inside the hub tab, as `keepTitleInHub` did).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProjectHeader(project: p, onBack: back, onRefresh: refresh),
        Expanded(
          child:project.when(
        // Keeps the tabs (and what is typed in them) while a reload runs.
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.trArgs('Load failed: {error}', {
                  'error': projectErrorText(context, e),
                }),
                style: TextStyle(color: c.textMuted),
              ),
              const SizedBox(height: AppTokens.s8),
              TextButton(
                onPressed: back,
                child: Text(context.tr('Back to projects')),
              ),
            ],
          ),
        ),
        data: (p) => _DetailBody(project: p),
      ),
        ),
      ],
    );
  }
}

class _ProjectHeader extends ConsumerWidget {
  const _ProjectHeader({
    required this.project,
    required this.onBack,
    required this.onRefresh,
  });
  final Project? project;
  final VoidCallback onBack;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final p = project;
    final tint = p != null && p.archived ? c.textMuted : c.accent;
    final name = p?.name ?? context.tr('Project');
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s24,
        vertical: AppTokens.s12,
      ),
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: context.tr('Back to projects'),
            icon: const Icon(Icons.arrow_back, size: 18),
            onPressed: onBack,
          ),
          const SizedBox(width: AppTokens.s8),
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppTokens.rMd),
            ),
            child: Text(
              initial,
              style: TextStyle(
                color: tint,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (p != null && p.isGit) ...[
                      const SizedBox(width: AppTokens.s8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceAlt,
                          borderRadius: BorderRadius.circular(AppTokens.rSm),
                        ),
                        child: Text(
                          'git',
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 11,
                            fontFamily: AppTokens.fontMono,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (p != null)
                  Text(
                    p.root,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 12,
                      fontFamily: AppTokens.fontMono,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppTokens.s16),
          IconButton(
            tooltip: context.tr('Refresh'),
            icon: const Icon(Icons.refresh, size: 18),
            onPressed: onRefresh,
          ),
          const SizedBox(width: AppTokens.s4),
          FilledButton.icon(
            onPressed: p == null || p.archived
                ? null
                : () => startSessionInProject(context, ref, p),
            icon: const Icon(Icons.add, size: 16),
            label: Text(context.tr('Session in project')),
          ),
        ],
      ),
    );
  }
}

class _DetailBody extends StatefulWidget {
  const _DetailBody({required this.project});
  final Project project;

  @override
  State<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends State<_DetailBody>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = widget.project;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!p.rootExists)
          _Banner(
            icon: Icons.warning_amber_rounded,
            color: AppTokens.warning,
            text: context.tr(
              'The project folder no longer exists. Sessions cannot start in it until you point the project at a folder that does (Overview).',
            ),
          ),
        if (p.archived)
          _Banner(
            icon: Icons.archive_outlined,
            color: c.textMuted,
            text: context.tr(
              'This project is archived: it takes no new sessions or boards. Restore it in Overview.',
            ),
          ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16),
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: const TextStyle(fontSize: 13),
          tabs: [
            Tab(text: context.tr('Overview')),
            Tab(text: context.tr('Context')),
            Tab(text: context.tr('Project facts')),
            Tab(text: context.tr('Boards')),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.tr('Sessions')),
                  const SizedBox(width: AppTokens.s4),
                  Text(
                    '· ${p.chatCount}',
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        Divider(height: 1, color: c.border),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            // Dragging the page would fight the text editors inside.
            physics: const NeverScrollableScrollPhysics(),
            children: [
              ProjectOverviewTab(
                project: p,
                onOpenTab: (i) => _tabs.animateTo(i),
              ),
              ProjectContextTab(project: p),
              ProjectFactsTab(project: p),
              ProjectBoardsTab(project: p),
              ProjectChatsTab(project: p),
            ],
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color.withValues(alpha: 0.1),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s24,
        vertical: AppTokens.s8,
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppTokens.s8),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
