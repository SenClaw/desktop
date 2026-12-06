import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/i18n/l10n.dart';
import '../../core/transport/connection.dart';
import '../../models/cowork_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';
import '../cowork/cowork_providers.dart';
import '../projects/project_widgets.dart' show CardGrid;

/// Teams: the live teams spun up from templates, as a card grid with a status
/// filter. "New team" opens the template manager (start a team from a
/// blueprint, edit blueprints, edit personas); the full team detail/Kanban
/// lives on the `/cowork` route (reached via "Open board").
class CoworkPanel extends ConsumerStatefulWidget {
  const CoworkPanel({super.key});

  @override
  ConsumerState<CoworkPanel> createState() => _CoworkPanelState();
}

enum _TeamFilter { all, running, idle }

class _CoworkPanelState extends ConsumerState<CoworkPanel> {
  _TeamFilter _filter = _TeamFilter.all;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final teams = ref.watch(teamsProvider);
    final list = teams.valueOrNull ?? const <CoworkTeam>[];
    bool running(CoworkTeam t) =>
        ref
            .watch(teamTasksProvider(t.id))
            .valueOrNull
            ?.any((k) => k.status == 'in_progress') ??
        false;
    final active = {for (final t in list) t.id: running(t)};
    final shown = switch (_filter) {
      _TeamFilter.all => list,
      _TeamFilter.running => list.where((t) => active[t.id] == true).toList(),
      _TeamFilter.idle => list.where((t) => active[t.id] != true).toList(),
    };
    final runningN = active.values.where((v) => v).length;
    void openManager() => showDialog(
        context: context, builder: (_) => const _TeamTemplatesDialog());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s24, AppTokens.s16, AppTokens.s24, 0),
          child: ScFilterBar(
            chips: [
              ScFilterChip(
                  label: context.tr('All'),
                  count: list.length,
                  selected: _filter == _TeamFilter.all,
                  onTap: () => setState(() => _filter = _TeamFilter.all)),
              ScFilterChip(
                  label: context.tr('Running'),
                  count: runningN,
                  selected: _filter == _TeamFilter.running,
                  onTap: () => setState(() => _filter = _TeamFilter.running)),
              ScFilterChip(
                  label: context.tr('Idle'),
                  count: list.length - runningN,
                  selected: _filter == _TeamFilter.idle,
                  onTap: () => setState(() => _filter = _TeamFilter.idle)),
              Padding(
                padding: const EdgeInsets.only(left: AppTokens.s4),
                child: Text(
                    context.tr('Teams of agents that split a goal into '
                        'tasks and work them together.'),
                    style: TextStyle(color: c.textSecondary, fontSize: 12.5)),
              ),
            ],
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              ScButton.icon(
                tooltip: context.tr('Reload'),
                icon: Icons.refresh,
                onPressed: () {
                  ref.invalidate(coworkTemplatesProvider);
                  ref.invalidate(teamsProvider);
                },
              ),
              const SizedBox(width: AppTokens.s8),
              ScButton(
                label: context.tr('New team'),
                icon: Icons.add,
                variant: ScButtonVariant.primary,
                onPressed: openManager,
              ),
            ]),
          ),
        ),
        Expanded(
          child: teams.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (_) => shown.isEmpty && list.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                            context.tr(
                                'No teams yet — create one from a template'),
                            style: TextStyle(color: c.textMuted)),
                        const SizedBox(height: AppTokens.s12),
                        ScButton(
                            label: context.tr('New team'),
                            icon: Icons.add,
                            onPressed: openManager),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(AppTokens.s24),
                    child: CardGrid(children: [
                      for (final t in shown)
                        _TeamCard(team: t, running: active[t.id] == true),
                      ScAddCard(
                          label:
                              '+ ${context.tr('New team from template')}',
                          minHeight: 150,
                          onTap: openManager),
                    ]),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Team templates and personas: start a team from a blueprint, edit the
/// blueprints, edit the personas the workers use.
class _TeamTemplatesDialog extends StatelessWidget {
  const _TeamTemplatesDialog();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 700),
        child: DefaultTabController(
          length: 2,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppTokens.s24, AppTokens.s16, AppTokens.s16, 0),
                child: Row(children: [
                  Expanded(
                    child: Text(context.tr('Team templates'),
                        style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                  ),
                  Consumer(
                    builder: (context, ref, _) => ScButton(
                      label: context.tr('New template'),
                      icon: Icons.add,
                      variant: ScButtonVariant.primary,
                      onPressed: () => showDialog(
                          context: context,
                          builder: (_) => const _TemplateEditor()),
                    ),
                  ),
                  const SizedBox(width: AppTokens.s8),
                  ScButton.icon(
                    tooltip: context.tr('Close'),
                    icon: Icons.close,
                    onPressed: () => Navigator.pop(context),
                  ),
                ]),
              ),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16),
                labelStyle:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                unselectedLabelStyle: const TextStyle(fontSize: 13),
                labelColor: c.accent,
                unselectedLabelColor: c.textMuted,
                indicatorColor: c.accent,
                tabs: [
                  Tab(text: context.tr('Templates')),
                  Tab(text: context.tr('Personas')),
                ],
              ),
              const Flexible(
                child: SizedBox(
                  height: 520,
                  child: TabBarView(children: [_TemplatesTab(), _PersonasTab()]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Up to [max] pills, then a "+n" overflow pill.
Widget _chipRow(List<String> labels, {int max = 5}) {
  final shown = labels.take(max).toList();
  return Wrap(
    spacing: AppTokens.s6,
    runSpacing: AppTokens.s6,
    children: [
      for (final l in shown) ScPill(l),
      if (labels.length > max) ScPill('+${labels.length - max}'),
    ],
  );
}

class _TemplatesTab extends ConsumerWidget {
  const _TemplatesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final templates = ref.watch(coworkTemplatesProvider);
    return templates.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (list) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.s24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                context.tr('Built-in blueprints + your custom templates. '
                    'Use one to spin up a team.'),
                style: TextStyle(color: c.textMuted, fontSize: 12)),
            const SizedBox(height: AppTokens.s16),
            CardGrid(
                minWidth: 280,
                children: [for (final t in list) _TemplateCard(template: t)]),
          ],
        ),
      ),
    );
  }
}

class _TemplateCard extends ConsumerWidget {
  const _TemplateCard({required this.template});
  final CoworkTemplate template;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = template;
    final roles = <String>[
      for (final m in (t.raw['members'] as List?) ?? const [])
        if (m is Map)
          '${(m['role'] ?? '').toString().isNotEmpty ? m['role'] : (m['folder'] ?? '')}'
    ].where((r) => r.isNotEmpty).toList();
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(t.icon, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: Text(t.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
              ),
              if (t.builtin)
                ScPill(context.tr('built-in'), tone: ScTone.accent),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          SizedBox(
            height: 54,
            child: Text(
                t.description.isEmpty
                    ? context.tr('No description')
                    : t.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 12)),
          ),
          const SizedBox(height: AppTokens.s8),
          if (roles.isNotEmpty) ...[
            _chipRow(roles),
            const SizedBox(height: AppTokens.s8),
          ],
          Text(
              '${t.manager.isEmpty ? 'manager' : t.manager} · '
              '${context.trPlural(t.memberCount, '{n} member', '{n} members')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 12)),
          const SizedBox(height: AppTokens.s12),
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s8,
            children: [
              ScButton(
                size: ScButtonSize.sm,
                variant: ScButtonVariant.primary,
                icon: Icons.bolt,
                label: context.tr('Start team'),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  final started = context.trArgs(
                      'Team created from {name}', {'name': t.name});
                  final id = await createTeamFromTemplate(ref, t.id);
                  if (id != null) {
                    nav.pop();
                    messenger.showSnackBar(
                        SnackBar(content: Text(started)));
                  }
                },
              ),
              ScButton(
                size: ScButtonSize.sm,
                label: context.tr(t.builtin ? 'Clone to edit' : 'Edit'),
                onPressed: () => showDialog(
                    context: context,
                    builder: (_) => _TemplateEditor(template: t)),
              ),
              if (!t.builtin)
                ScButton(
                  size: ScButtonSize.sm,
                  variant: ScButtonVariant.danger,
                  label: context.tr('Delete'),
                  onPressed: () async {
                    await ref
                        .read(apiClientProvider)
                        .delete('/api/cowork/templates/${t.id}');
                    ref.invalidate(coworkTemplatesProvider);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TeamCard extends ConsumerWidget {
  const _TeamCard({required this.team, required this.running});
  final CoworkTeam team;
  final bool running;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = team;
    // Real task counts from the team's own task list; hidden until loaded.
    final tasks = ref.watch(teamTasksProvider(t.id)).valueOrNull;
    final total = tasks?.length ?? 0;
    final done = tasks?.where((k) => k.status == 'done').length ?? 0;
    final roles = [
      for (final m in t.members) m.role.isEmpty ? m.folder : m.role
    ].where((r) => r.isNotEmpty).toList();
    return ScCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(t.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: AppTokens.s8),
              running
                  ? ScPill(context.tr('Running'), tone: ScTone.ok)
                  : ScPill(context.tr('Idle')),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          Text(
              '${t.managerFolder} · '
              '${context.trPlural(t.members.length, '{n} member', '{n} members')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          if (roles.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s8),
            Row(children: [
              for (var i = 0; i < roles.length && i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                ScLetterIcon(roles[i], size: 24),
              ],
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: Text(roles.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textSecondary, fontSize: 12)),
              ),
            ]),
          ],
          if (total > 0) ...[
            const SizedBox(height: AppTokens.s12),
            ScProgress(
              value: done / total,
              trailing: context.trArgs('{done}/{total} tasks done',
                  {'done': done, 'total': total}),
            ),
          ],
          const SizedBox(height: AppTokens.s12),
          Wrap(
            spacing: AppTokens.s8,
            runSpacing: AppTokens.s8,
            children: [
              ScButton(
                size: ScButtonSize.sm,
                onPressed: () {
                  ref.read(openTeamProvider.notifier).state = t.id;
                  context.go('/cowork');
                },
                label: context.tr('Open board'),
              ),
              ScButton(
                size: ScButtonSize.sm,
                onPressed: () => showDialog(
                    context: context,
                    builder: (_) => _TeamSettingsDialog(team: t)),
                label: context.tr('Settings'),
              ),
              ScButton(
                size: ScButtonSize.sm,
                onPressed: () async {
                  await ref.read(apiClientProvider).post(
                      '/api/cowork/teams/${t.id}/save-as-template',
                      body: {});
                  ref.invalidate(coworkTemplatesProvider);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(context.tr('Saved as template'))));
                  }
                },
                label: context.tr('Save as template'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Create or edit a Cowork template (web CoworkPanel editor). Built-in
/// templates open as a clone (blank id → POSTs a new custom template).
class _TemplateEditor extends ConsumerStatefulWidget {
  const _TemplateEditor({this.template});
  final CoworkTemplate? template;
  @override
  ConsumerState<_TemplateEditor> createState() => _TemplateEditorState();
}

class _MemberFields {
  final folder = TextEditingController();
  final role = TextEditingController();
  final resp = TextEditingController();
  final triggers = TextEditingController();
  void dispose() {
    folder.dispose();
    role.dispose();
    resp.dispose();
    triggers.dispose();
  }
}

class _TemplateEditorState extends ConsumerState<_TemplateEditor> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _icon = TextEditingController(text: '🧩');
  final _manager = TextEditingController();
  final _managerRole = TextEditingController(text: 'lead');
  final List<_MemberFields> _members = [];
  bool _autoCreateTasks = true;
  bool _saving = false;
  String? _error;

  bool get _isClone => widget.template?.builtin ?? false;
  // A blank id forces POST (new). Editing a custom template keeps its id (PUT).
  String get _id => _isClone ? '' : (widget.template?.id ?? '');

  @override
  void initState() {
    super.initState();
    final raw = widget.template?.raw ?? const {};
    if (raw.isNotEmpty) {
      _name.text =
          _isClone ? '${raw['name'] ?? ''} (copy)' : '${raw['name'] ?? ''}';
      _description.text = '${raw['description'] ?? ''}';
      _icon.text = '${raw['icon'] ?? '🧩'}';
      _manager.text = '${raw['manager'] ?? raw['manager_folder'] ?? ''}';
      _managerRole.text = '${raw['manager_role'] ?? 'lead'}';
      final settings = (raw['settings'] as Map?) ?? const {};
      _autoCreateTasks = settings['auto_create_tasks'] != false;
      for (final m in (raw['members'] as List?) ?? const []) {
        if (m is Map) {
          final f = _MemberFields()
            ..folder.text = '${m['folder'] ?? ''}'
            ..role.text = '${m['role'] ?? ''}'
            ..resp.text = '${m['responsibilities'] ?? ''}'
            ..triggers.text =
                m['triggers'] is String ? '${m['triggers']}' : '';
          _members.add(f);
        }
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _icon.dispose();
    _manager.dispose();
    _managerRole.dispose();
    for (final m in _members) {
      m.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _manager.text.trim().isEmpty) {
      setState(() =>
          _error = context.tr('Name and manager folder are required'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = {
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'icon': _icon.text.trim().isEmpty ? '🧩' : _icon.text.trim(),
      'manager_folder': _manager.text.trim(),
      'manager_role': _managerRole.text.trim(),
      'members': [
        for (final m in _members)
          if (m.folder.text.trim().isNotEmpty)
            {
              'folder': m.folder.text.trim(),
              'role': m.role.text.trim(),
              'responsibilities': m.resp.text.trim(),
              if (m.triggers.text.trim().isNotEmpty)
                'triggers': m.triggers.text.trim(),
            }
      ],
      'settings': {'auto_create_tasks': _autoCreateTasks},
    };
    try {
      final api = ref.read(apiClientProvider);
      if (_id.isEmpty) {
        await api.post('/api/cowork/templates', body: body);
      } else {
        await api.put('/api/cowork/templates/$_id', body: body);
      }
      ref.invalidate(coworkTemplatesProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 660),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(_id.isEmpty ? 'New template' : 'Edit template'),
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTokens.s12),
              Expanded(
                child: ListView(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 70,
                          child: TextField(
                            controller: _icon,
                            textAlign: TextAlign.center,
                            decoration:
                                InputDecoration(labelText: context.tr('Icon')),
                          ),
                        ),
                        const SizedBox(width: AppTokens.s8),
                        Expanded(
                          child: TextField(
                            controller: _name,
                            decoration:
                                InputDecoration(labelText: context.tr('Name')),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s8),
                    TextField(
                      controller: _description,
                      minLines: 2,
                      maxLines: 3,
                      decoration: InputDecoration(
                          labelText: context.tr('Description')),
                    ),
                    const SizedBox(height: AppTokens.s8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _manager,
                            decoration: InputDecoration(
                                labelText: context.tr('Manager folder')),
                          ),
                        ),
                        const SizedBox(width: AppTokens.s8),
                        Expanded(
                          child: TextField(
                            controller: _managerRole,
                            decoration: InputDecoration(
                                labelText: context.tr('Manager role')),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.s12),
                    Row(
                      children: [
                        Text(context.tr('Members'),
                            style: TextStyle(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w700)),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _members.add(_MemberFields())),
                          icon: const Icon(Icons.add, size: 16),
                          label: Text(context.tr('Add member')),
                        ),
                      ],
                    ),
                    for (var i = 0; i < _members.length; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: AppTokens.s8),
                        padding: const EdgeInsets.all(AppTokens.s8),
                        decoration: BoxDecoration(
                          color: c.surfaceAlt,
                          borderRadius: BorderRadius.circular(AppTokens.rMd),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _members[i].folder,
                                    decoration: InputDecoration(
                                        isDense: true,
                                        hintText:
                                            context.tr('folder (persona)')),
                                  ),
                                ),
                                const SizedBox(width: AppTokens.s8),
                                SizedBox(
                                  width: 130,
                                  child: TextField(
                                    controller: _members[i].role,
                                    decoration: InputDecoration(
                                        isDense: true,
                                        hintText: context.tr('role')),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      size: 16, color: AppTokens.danger),
                                  onPressed: () => setState(() {
                                    _members[i].dispose();
                                    _members.removeAt(i);
                                  }),
                                ),
                              ],
                            ),
                            TextField(
                              controller: _members[i].resp,
                              decoration: InputDecoration(
                                  isDense: true,
                                  hintText: context.tr('responsibilities')),
                            ),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _members[i].triggers,
                              style: const TextStyle(fontSize: 12),
                              decoration: InputDecoration(
                                  isDense: true,
                                  hintText: context.tr(
                                      'triggers JSON e.g. [{"type":"task_assigned"}]')),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: AppTokens.s8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          context.tr('Auto-create tasks on each user message'),
                          style: TextStyle(
                              color: c.textPrimary, fontSize: 14)),
                      value: _autoCreateTasks,
                      onChanged: (v) =>
                          setState(() => _autoCreateTasks = v),
                    ),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppTokens.s8),
                  child: Text(_error!,
                      style: const TextStyle(color: AppTokens.danger)),
                ),
              const SizedBox(height: AppTokens.s12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.tr('Cancel'))),
                  const SizedBox(width: AppTokens.s8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(context.tr('Save')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Edit a live team's behaviour settings (web BehaviourFields):
/// auto-create-tasks + manager preamble → PUT /api/cowork/teams/:id.
class _TeamSettingsDialog extends ConsumerStatefulWidget {
  const _TeamSettingsDialog({required this.team});
  final CoworkTeam team;
  @override
  ConsumerState<_TeamSettingsDialog> createState() =>
      _TeamSettingsDialogState();
}

class _TeamSettingsDialogState extends ConsumerState<_TeamSettingsDialog> {
  late bool _autoCreate;
  late final TextEditingController _preamble;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.team.settings;
    _autoCreate = s['auto_create_tasks'] != false;
    _preamble =
        TextEditingController(text: '${s['manager_preamble'] ?? ''}');
  }

  @override
  void dispose() {
    _preamble.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(apiClientProvider).put(
        '/api/cowork/teams/${widget.team.id}',
        body: {
          'name': widget.team.name,
          'manager_folder': widget.team.managerFolder,
          'workspace_dir': '',
          'settings': {
            'auto_create_tasks': _autoCreate,
            'manager_preamble':
                _preamble.text.trim().isEmpty ? null : _preamble.text.trim(),
          },
        },
      );
      ref.invalidate(teamsProvider);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(context
          .trArgs('{name} · settings', {'name': widget.team.name})),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('Auto-create tasks on each user message'),
                  style: TextStyle(color: c.textPrimary, fontSize: 14)),
              value: _autoCreate,
              onChanged: (v) => setState(() => _autoCreate = v),
            ),
            const SizedBox(height: AppTokens.s8),
            TextField(
              controller: _preamble,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: context.tr('Manager preamble'),
                hintText: context
                    .tr('Extra system instructions prepended for the manager'),
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel'))),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.tr('Save')),
        ),
      ],
    );
  }
}

// ── Personas tab (web /api/cowork/personas) ─────────────────────────────────
class _PersonaInfo {
  final String name;
  final String description;
  const _PersonaInfo(this.name, this.description);
}

final coworkPersonasProvider = FutureProvider<List<_PersonaInfo>>((ref) async {
  final r = await ref.read(apiClientProvider).get('/api/cowork/personas');
  final list = (r is List ? r : (r is Map ? r['personas'] : null)) as List? ??
      const [];
  return list
      .whereType<Map>()
      .map((m) => _PersonaInfo(
          '${m['name'] ?? ''}', '${m['description'] ?? ''}'))
      .toList();
});

class _PersonasTab extends ConsumerWidget {
  const _PersonasTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final personas = ref.watch(coworkPersonasProvider);
    return personas.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (list) => list.isEmpty
          ? Center(
              child: Text(context.tr('No personas'),
                  style: TextStyle(color: c.textMuted)))
          : ListView.builder(
              padding: const EdgeInsets.all(AppTokens.s16),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final p = list[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: AppTokens.s8),
                  padding: const EdgeInsets.all(AppTokens.s12),
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppTokens.rMd),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.person_outline, size: 16, color: c.accent),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name,
                                style: TextStyle(
                                    color: c.textPrimary,
                                    fontWeight: FontWeight.w600)),
                            if (p.description.isNotEmpty)
                              Text(p.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 12)),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => showDialog(
                            context: context,
                            builder: (_) => _PersonaEditor(name: p.name)),
                        icon: const Icon(Icons.edit_outlined, size: 14),
                        label: Text(context.tr('Edit')),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _PersonaEditor extends ConsumerStatefulWidget {
  const _PersonaEditor({required this.name});
  final String name;
  @override
  ConsumerState<_PersonaEditor> createState() => _PersonaEditorState();
}

class _PersonaEditorState extends ConsumerState<_PersonaEditor> {
  final _content = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .get('/api/cowork/personas/${widget.name}/file');
      if (mounted && r is Map) _content.text = '${r['content'] ?? ''}';
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(apiClientProvider).put(
        '/api/cowork/personas/${widget.name}/file',
        body: {'content': _content.text});
    ref.invalidate(coworkPersonasProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.trArgs('Persona · {name}', {'name': widget.name}),
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTokens.s12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : TextField(
                        controller: _content,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        decoration: InputDecoration(
                            hintText: context.tr('Persona markdown…'),
                            border: const OutlineInputBorder()),
                      ),
              ),
              const SizedBox(height: AppTokens.s16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(context.tr('Cancel'))),
                  const SizedBox(width: AppTokens.s8),
                  FilledButton(
                      onPressed: _loading ? null : _save,
                      child: Text(context.tr('Save'))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
