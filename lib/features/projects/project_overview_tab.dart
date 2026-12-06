// A project's Overview tab: what it is called and where it lives, where its
// facts go, archive/restore, and deleting it for good.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../models/project.dart';
import '../../theme/tokens.dart';
import 'package:go_router/go_router.dart';

import '../chat/agents_provider.dart' show selectedJidProvider;
import '../chat/new_chat_dialog.dart' show showNewChatProvider;
import 'project_dialogs.dart';
import 'project_widgets.dart';
import 'projects_provider.dart';

/// Tab positions in a project page, for the links of the Overview.
const int kProjectContextTab = 1;
const int kProjectSessionsTab = 4;

/// Starts New Session locked to [project]: the page reads the project once and
/// clears it (same as the Sessions tab's button).
void startSessionInProject(BuildContext context, WidgetRef ref, Project project) {
  ref.read(newChatProjectProvider.notifier).state = project.id;
  ref.read(showNewChatProvider.notifier).state = true;
  context.go('/chat');
}

class ProjectOverviewTab extends ConsumerStatefulWidget {
  const ProjectOverviewTab({super.key, required this.project, this.onOpenTab});
  final Project project;

  /// Switches the page to another tab (by index); null leaves the links off.
  final ValueChanged<int>? onOpenTab;

  @override
  ConsumerState<ProjectOverviewTab> createState() => _ProjectOverviewTabState();
}

class _ProjectOverviewTabState extends ConsumerState<ProjectOverviewTab>
    with AutomaticKeepAliveClientMixin {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _root;
  final _rootState = ValueNotifier<RootFieldState>(RootFieldState.idle);
  late String _factsWrite;
  late bool _inheritCommon;
  bool _busy = false;
  String? _error;

  Project get _p => widget.project;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: _p.name);
    _description = TextEditingController(text: _p.description);
    _root = TextEditingController(text: _p.root)
      ..addListener(() => setState(() {}));
    _factsWrite = _p.factsWrite;
    _inheritCommon = _p.inheritCommon;
  }

  @override
  void didUpdateWidget(ProjectOverviewTab old) {
    super.didUpdateWidget(old);
    // A reload brings the saved values back; edits in progress stay. What the
    // form is compared with moves to the new values either way.
    if (old.project.updatedAt != _p.updatedAt && !_dirtyAgainst(old.project)) {
      _name.text = _p.name;
      _description.text = _p.description;
      _root.text = _p.root;
      _factsWrite = _p.factsWrite;
      _inheritCommon = _p.inheritCommon;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _root.dispose();
    _rootState.dispose();
    super.dispose();
  }

  bool _dirtyAgainst(Project p) =>
      _name.text.trim() != p.name ||
      _description.text.trim() != p.description ||
      _root.text.trim() != p.root ||
      _factsWrite != p.factsWrite ||
      _inheritCommon != p.inheritCommon;

  bool get _dirty => _dirtyAgainst(_p);
  bool get _rootChanged => _root.text.trim() != _p.root;
  bool get _canSave =>
      !_busy &&
      _dirty &&
      _name.text.trim().isNotEmpty &&
      (!_rootChanged || _rootState.value.valid);

  void _revert() {
    setState(() {
      _name.text = _p.name;
      _description.text = _p.description;
      _root.text = _p.root;
      _factsWrite = _p.factsWrite;
      _inheritCommon = _p.inheritCommon;
      _error = null;
    });
  }

  Future<void> _save() async {
    final patch = <String, Object?>{
      if (_name.text.trim() != _p.name) 'name': _name.text.trim(),
      if (_description.text.trim() != _p.description)
        'description': _description.text.trim(),
      if (_rootChanged) 'root': _root.text.trim(),
      if (_factsWrite != _p.factsWrite) 'factsWrite': _factsWrite,
      if (_inheritCommon != _p.inheritCommon) 'inheritCommon': _inheritCommon,
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final saved = context.tr('Saved');
    try {
      await ref.read(projectsApiProvider).update(_p.id, patch);
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(saved)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = projectErrorText(context, e);
      });
    }
  }

  Future<void> _toggleArchive() async {
    final messenger = ScaffoldMessenger.of(context);
    final archiving = !_p.archived;
    final msg = context.tr(archiving ? 'Project archived' : 'Project restored');
    try {
      await ref.read(projectsApiProvider).setArchived(_p.id, archiving);
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(projectErrorText(context, e))),
      );
    }
  }

  Future<void> _purge() async {
    final done = await showPurgeProjectDialog(context, _p);
    if (done == null || !mounted) return;
    ref.read(openProjectProvider.notifier).state = null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.trArgs(
            'Project deleted — {facts} facts removed, {chats} sessions detached.',
            {'facts': done.deletedFacts, 'chats': done.detachedChats},
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView(
      padding: const EdgeInsets.all(AppTokens.s24),
      children: [
        _stats(context),
        const SizedBox(height: AppTokens.s16),
        LayoutBuilder(
          builder: (context, box) {
            final left = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _recentSessions(context),
                const SizedBox(height: AppTokens.s16),
                _contextCard(context),
              ],
            );
            final right = _about(context);
            if (box.maxWidth < 860) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  left,
                  const SizedBox(height: AppTokens.s16),
                  right,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: AppTokens.s16),
                Expanded(child: right),
              ],
            );
          },
        ),
        const SizedBox(height: AppTokens.s16),
        _dangerZone(context),
      ],
    );
  }

  Widget _stats(BuildContext context) {
    final c = context.colors;
    Widget tile(String label, String value, {IconData? icon}) => Container(
      constraints: const BoxConstraints(minWidth: 150),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s16,
        vertical: AppTokens.s12,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 11.5)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    String yesNo(bool v) => context.tr(v ? 'Yes' : 'No');
    final created = _p.createdAt == 0
        ? '—'
        : formatStamp(_p.createdAt).substring(0, 10);
    return Wrap(
      spacing: AppTokens.s12,
      runSpacing: AppTokens.s12,
      children: [
        tile(context.tr('Sessions'), '${_p.chatCount}'),
        tile(context.tr('Created'), created),
        tile('CLAUDE.md', yesNo(_p.hasClaudeMd)),
        tile(context.tr('Git repository'), yesNo(_p.isGit)),
      ],
    );
  }

  Widget _cardTitle(BuildContext context, String text, {Widget? trailing}) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _recentSessions(BuildContext context) {
    final c = context.colors;
    final chats = ref.watch(projectChatsProvider(_p.id));
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(
            context,
            context.tr('Recent sessions'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: widget.onOpenTab == null
                      ? null
                      : () => widget.onOpenTab!(kProjectSessionsTab),
                  child: Text(context.tr('All')),
                ),
                const SizedBox(width: AppTokens.s4),
                OutlinedButton.icon(
                  onPressed: _p.archived
                      ? null
                      : () => startSessionInProject(context, ref, _p),
                  icon: const Icon(Icons.add, size: 14),
                  label: Text(context.tr('New session')),
                ),
              ],
            ),
          ),
          chats.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(AppTokens.s16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (e, _) => Text(
              context.trArgs('Load failed: {error}', {
                'error': projectErrorText(context, e),
              }),
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Text(
                  context.tr('No session has been created in this project yet.'),
                  style: TextStyle(color: c.textMuted, fontSize: 12.5),
                );
              }
              return Column(
                children: [
                  for (final chat in list.take(5)) _RecentChatRow(chat: chat),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _contextCard(BuildContext context) {
    final c = context.colors;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(context, context.tr('Context')),
          Text(
            context.tr(
              'Every session of this project starts with its context. Open the Context tab to read or edit it.',
            ),
            style: TextStyle(color: c.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: AppTokens.s8),
          TextButton(
            onPressed: widget.onOpenTab == null
                ? null
                : () => widget.onOpenTab!(kProjectContextTab),
            child: Text(context.tr('Open Context')),
          ),
        ],
      ),
    );
  }

  Widget _about(BuildContext context) {
    final c = context.colors;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(context, context.tr('About')),
                      TextField(
                        controller: _name,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: context.tr('Name'),
                        ),
                      ),
                      const SizedBox(height: AppTokens.s12),
                      TextField(
                        controller: _description,
                        maxLines: 2,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: context.tr('Description'),
                        ),
                      ),
                      const SizedBox(height: AppTokens.s12),
                      ProjectRootField(
                        controller: _root,
                        state: _rootState,
                        projectId: _p.id,
                        unchanged: _p.root,
                      ),
                      if (_rootChanged)
                        Padding(
                          padding: const EdgeInsets.only(top: AppTokens.s4),
                          child: Text(
                            context.tr(
                              'A new folder applies to new sessions and to boards. A session that is already running keeps the folder it started in.',
                            ),
                            style: TextStyle(
                              color: c.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      const SizedBox(height: AppTokens.s12),
                      FactsWriteField(
                        value: _factsWrite,
                        onChanged: (v) => setState(() => _factsWrite = v),
                      ),
                      SwitchListTile(
                        value: _inheritCommon,
                        onChanged: (v) => setState(() => _inheritCommon = v),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          context.tr('Also read the agent’s common facts'),
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          context.tr(
                            'Off: only the project’s own facts are recalled in its chats.',
                          ),
                          style: TextStyle(color: c.textMuted, fontSize: 11.5),
                        ),
                      ),
                      const SizedBox(height: AppTokens.s12),
                      // Rebuilds with the root check, which changes without setState.
                      ListenableBuilder(
                        listenable: _rootState,
                        builder: (context, _) => Row(
                          children: [
                            FilledButton(
                              onPressed: _canSave ? _save : null,
                              child: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(context.tr('Save changes')),
                            ),
                            const SizedBox(width: AppTokens.s8),
                            TextButton(
                              onPressed: _dirty && !_busy ? _revert : null,
                              child: Text(context.tr('Revert')),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: AppTokens.s8),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppTokens.danger,
                              fontSize: 12,
                            ),
                          ),
                        ),
          const SizedBox(height: AppTokens.s12),
          SelectableText(
            _p.id,
            style: TextStyle(
              color: c.textMuted,
              fontSize: 11,
              fontFamily: AppTokens.fontMono,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dangerZone(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const ValueKey('project-danger-zone'),
          tilePadding: const EdgeInsets.symmetric(horizontal: AppTokens.s16),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppTokens.s16,
            0,
            AppTokens.s16,
            AppTokens.s16,
          ),
          title: Text(
            context.tr('Archive or delete project'),
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          children: [
            _section(
              context,
              title: _p.archived ? 'Restore' : 'Archive',
              text: _p.archived
                  ? 'The project is archived: hidden from lists and closed to new sessions and boards. Restoring brings it back.'
                  : 'Hide the project and close it to new sessions and boards. Its sessions, boards, facts and context stay as they are, and you can restore it.',
              button: OutlinedButton(
                onPressed: _toggleArchive,
                child: Text(
                  context.tr(
                    _p.archived ? 'Restore project' : 'Archive project',
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.s16),
            _section(
              context,
              title: 'Delete for good',
              text:
                  'Removes the project, its facts and its context. Its sessions and boards stay, without the project. Nothing in the project folder is touched.',
              button: OutlinedButton(
                onPressed: _purge,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTokens.danger,
                  side: const BorderSide(color: AppTokens.danger),
                ),
                child: Text(context.tr('Delete permanently…')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, {required Widget child}) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppTokens.rLg),
      ),
      child: child,
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required String text,
    required Widget button,
  }) {
    final c = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(title),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                context.tr(text),
                style: TextStyle(color: c.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppTokens.s16),
        button,
      ],
    );
  }
}

class _RecentChatRow extends ConsumerWidget {
  const _RecentChatRow({required this.chat});
  final ProjectChat chat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final isCode = chat.groupType == 'code';
    final raw = chat.lastActive;
    final d = raw == null ? null : DateTime.tryParse(raw);
    final when = raw == null || raw.isEmpty
        ? ''
        : d == null
            ? raw
            : formatStamp(d.toLocal().millisecondsSinceEpoch);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        isCode ? Icons.terminal : Icons.chat_bubble_outline,
        color: c.accent,
        size: 18,
      ),
      title: Text(
        chat.name.isEmpty ? chat.jid : chat.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(when, style: TextStyle(color: c.textMuted, fontSize: 11.5)),
      onTap: () {
        ref.read(showNewChatProvider.notifier).state = false;
        ref.read(selectedJidProvider.notifier).state = chat.jid;
        context.go('/chat');
      },
    );
  }
}
