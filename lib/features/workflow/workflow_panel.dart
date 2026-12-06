import 'dart:convert';
import 'dart:io' show File;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/l10n.dart';
import '../../models/workflow_models.dart';
import '../../theme/tokens.dart';
import 'workflow_providers.dart';
import 'workflow_run_dialog.dart';
import 'workflow_runs_screen.dart' show openWorkflowRunProvider;

const _newWorkflowTemplate = '''---
name: my-workflow
description: What this routine does
inputs:
  - { name: topic, required: true }
steps:
  - id: fetch
    kind: script
    run: |
      echo "input: \$WF_INPUT_TOPIC"
  - id: analyze
    kind: agent
    persona: researcher
    prompt: |
      Analyze "{{input.topic}}". Raw data: {{steps.fetch.result}}
    observe: { label: "Result", from: result, as: inline }
---
(Notes for humans — the markdown body is not executed)
''';

/// Workflow TEMPLATE manager (Plugins → Workflow): author (by hand or via a
/// one-shot agent), import/export, tune guidance, and delete the `.md`
/// definitions. Runs are monitored on their own screen (/workflow-runs).
class WorkflowPanel extends ConsumerStatefulWidget {
  const WorkflowPanel({super.key});
  @override
  ConsumerState<WorkflowPanel> createState() => _WorkflowPanelState();
}

class _WorkflowPanelState extends ConsumerState<WorkflowPanel> {
  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _refreshAll() {
    ref.invalidate(workflowsProvider);
    ref.invalidate(workflowRunsProvider);
  }

  // ── Dialogs ──

  Future<void> _openEditor({String? name, String? initialContent}) async {
    String content = initialContent ?? _newWorkflowTemplate;
    if (name != null) {
      try {
        (_, content) = await fetchWorkflowDefinition(ref, name);
      } catch (e) {
        _snack(L10n.global.tArgs('Cannot load definition: {e}', {'e': e}));
        return;
      }
    }
    if (!mounted) return;
    final controller = TextEditingController(text: content);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _EditorDialog(
        title: name == null
            ? ctx.tr('New workflow')
            : ctx.trArgs('Edit: {name}', {'name': name}),
        controller: controller,
      ),
    );
    if (saved != true) return;
    try {
      if (name == null) {
        final created = await createWorkflow(ref, controller.text);
        _snack(L10n.global.tArgs('Created workflow "{name}"', {'name': created}));
      } else {
        await updateWorkflow(ref, name, controller.text);
        _snack(L10n.global.tArgs('Saved "{name}"', {'name': name}));
      }
    } catch (e) {
      _snack(L10n.global.tArgs('Save failed: {e}', {'e': e}));
    }
  }

  /// Runtime settings dialog: LLM parallel requests + no-result retries.
  Future<void> _openSettings() async {
    int llmParallel;
    int agentRetries;
    try {
      (llmParallel, agentRetries) = await fetchWorkflowSettings(ref);
    } catch (e) {
      _snack(L10n.global.tArgs('Cannot load settings: {e}', {'e': e}));
      return;
    }
    if (!mounted) return;
    final c = context.colors;
    final llmCtrl = TextEditingController(text: '$llmParallel');
    final retryCtrl = TextEditingController(text: '$agentRetries');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Execution settings')),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: llmCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: ctx.tr('Parallel LLM requests (1–16)'),
                  helperText: ctx.tr(
                      'Many providers allow only 1 request at a time. Agent steps beyond the budget WAIT as pending — their timeout only starts when they run.'),
                  helperMaxLines: 4,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              TextField(
                controller: retryCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: ctx.tr('Retries when no result (0–5)'),
                  helperText: ctx.tr(
                      'Agent steps that hit a session error or return empty text are retried this many times before failing.'),
                  helperMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppTokens.s8),
              Text(ctx.tr('Applied live — queued steps pick it up immediately.'),
                  style: TextStyle(color: c.textMuted, fontSize: 11)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final p = (int.tryParse(llmCtrl.text.trim()) ?? 1).clamp(1, 16);
      final r = (int.tryParse(retryCtrl.text.trim()) ?? 1).clamp(0, 5);
      await saveWorkflowSettings(ref, p, r);
      _snack(L10n.global
          .tArgs('Settings saved: {p} parallel, {r} retries', {'p': p, 'r': r}));
    } catch (e) {
      _snack(L10n.global.tArgs('Save failed: {e}', {'e': e}));
    }
  }

  /// "Draft with agent": describe the routine in plain language; a one-shot
  /// agent authors the .md (validated server-side), which lands in the
  /// editor for review — nothing is saved until the user confirms.
  Future<void> _draft() async {
    final descCtrl = TextEditingController();
    var busy = false;
    final content = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(ctx.tr('✨ Draft with agent')),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ctx.tr(
                      'Describe the routine — the agent picks matching personas, '
                      'builds the steps + guidance, and returns a draft for review. '
                      'Takes ~30–120s.'),
                  style: TextStyle(
                      color: ctx.colors.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: AppTokens.s8),
                TextField(
                  controller: descCtrl,
                  maxLines: 5,
                  enabled: !busy,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: ctx.tr(
                        'e.g. Weekly: research a topic from 3 angles in parallel, fetch pricing with a script, then summarize into one report.'),
                  ),
                ),
                if (busy) ...[
                  const SizedBox(height: AppTokens.s12),
                  const Center(child: CircularProgressIndicator()),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: Text(ctx.tr('Cancel')),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (descCtrl.text.trim().isEmpty) return;
                      setDlg(() => busy = true);
                      try {
                        final (_, md) =
                            await draftWorkflow(ref, descCtrl.text);
                        if (ctx.mounted) Navigator.pop(ctx, md);
                      } catch (e) {
                        setDlg(() => busy = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                              content: Text(ctx.trArgs(
                                  'Draft failed: {e}', {'e': e}))));
                        }
                      }
                    },
              child: Text(busy ? ctx.tr('Drafting…') : ctx.tr('Draft')),
            ),
          ],
        ),
      ),
    );
    if (content == null || content.isEmpty || !mounted) return;
    await _openEditor(initialContent: content);
  }

  /// Tune-guidance form: workflow-level guidance + per-agent-step guidance
  /// and per-step timeout, saved via targeted PATCH (never rewrites the DAG).
  Future<void> _openTune(WorkflowDefSummary def) async {
    final wfCtrl = TextEditingController(text: def.guidance ?? '');
    final wsCtrl = TextEditingController(text: def.workspace ?? '');
    final stepGuidance = {
      for (final s in def.steps)
        if (s.kind == 'agent') s.id: TextEditingController(text: s.guidance ?? ''),
    };
    final stepTimeout = {
      for (final s in def.steps)
        s.id: TextEditingController(text: s.timeout?.toString() ?? ''),
    };
    final c = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.trArgs('Tune guidance: {name}', {'name': def.name})),
        content: SizedBox(
          width: 620,
          height: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ctx.tr(
                      'Guidance is the RULES layer (persona = identity, prompt = task). '
                      'Editing here never touches the DAG structure; empty = remove.'),
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: AppTokens.s12),
                Text(ctx.tr('Workflow guidance (applies to all agent steps)'),
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                TextField(
                  controller: wfCtrl,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(border: OutlineInputBorder()),
                ),
                const SizedBox(height: AppTokens.s12),
                Text(ctx.tr('Workspace (cwd of every step, persists across runs)'),
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                TextField(
                  controller: wsCtrl,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    isDense: true,
                    hintText: ctx.tr('empty = default per-workflow directory'),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: AppTokens.s12),
                for (final s in def.steps) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: AppTokens.s8),
                    padding: const EdgeInsets.all(AppTokens.s8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTokens.rMd),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Text(s.id,
                              style: TextStyle(
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13)),
                          const SizedBox(width: AppTokens.s6),
                          Text(
                              s.kind == 'agent'
                                  ? 'agent · ${s.persona ?? '?'}'
                                  : 'script',
                              style: TextStyle(
                                  color: s.kind == 'agent'
                                      ? AppTokens.brand
                                      : AppTokens.cyan,
                                  fontSize: 11)),
                          const Spacer(),
                          Text('${ctx.tr('timeout (s)')}: ',
                              style: TextStyle(
                                  color: c.textSecondary, fontSize: 11)),
                          SizedBox(
                            width: 70,
                            child: TextField(
                              controller: stepTimeout[s.id],
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                isDense: true,
                                hintText: '600',
                              ),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ]),
                        if (s.kind == 'agent') ...[
                          const SizedBox(height: AppTokens.s6),
                          TextField(
                            controller: stepGuidance[s.id],
                            maxLines: 3,
                            decoration: InputDecoration(
                              border: const OutlineInputBorder(),
                              hintText: ctx.tr(
                                  'Rules for this step: output format, scope, tone…'),
                            ),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final steps = <Map<String, dynamic>>[];
      for (final s in def.steps) {
        final entry = <String, dynamic>{'id': s.id};
        if (s.kind == 'agent') entry['guidance'] = stepGuidance[s.id]!.text;
        final t = int.tryParse(stepTimeout[s.id]!.text.trim());
        if (t != null && t > 0) entry['timeout'] = t;
        steps.add(entry);
      }
      await patchWorkflowFields(ref, def.name, {
        'guidance': wfCtrl.text,
        'workspace': wsCtrl.text,
        'steps': steps,
      });
      _snack(L10n.global
          .tArgs('Saved guidance for "{name}"', {'name': def.name}));
    } catch (e) {
      _snack(L10n.global.tArgs('Save failed: {e}', {'e': e}));
    }
  }

  Future<void> _import() async {
    String? content;
    // Native: real file dialog. Web build (or cancel): fall back to paste.
    if (!kIsWeb) {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['md', 'markdown', 'txt'],
        withData: true,
      );
      if (picked == null) return;
      final f = picked.files.first;
      content = f.bytes != null
          ? utf8.decode(f.bytes!, allowMalformed: true)
          : (f.path != null ? await File(f.path!).readAsString() : null);
    } else {
      final controller = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => _EditorDialog(
          title: ctx.tr('Import workflow (paste .md content)'),
          controller: controller,
          okLabel: 'Import',
        ),
      );
      if (ok != true) return;
      content = controller.text;
    }
    if (content == null || content.trim().isEmpty) return;
    try {
      final created = await createWorkflow(ref, content);
      _snack(
          L10n.global.tArgs('Imported workflow "{name}"', {'name': created}));
    } catch (e) {
      final msg = '$e';
      if (msg.contains('already exists') && mounted) {
        final overwrite = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(ctx.tr('Workflow already exists')),
            content: Text(ctx.tr('Overwrite the existing definition?')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(ctx.tr('Cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(ctx.tr('Overwrite'))),
            ],
          ),
        );
        if (overwrite == true) {
          try {
            final created =
                await createWorkflow(ref, content, overwrite: true);
            _snack(L10n.global.tArgs(
                'Imported workflow "{name}" (overwritten)', {'name': created}));
          } catch (e2) {
            _snack(L10n.global.tArgs('Import failed: {e}', {'e': e2}));
          }
        }
      } else {
        _snack(L10n.global.tArgs('Import failed: {e}', {'e': msg}));
      }
    }
  }

  Future<void> _export(String name) async {
    try {
      final (fileName, content) = await fetchWorkflowDefinition(ref, name);
      if (!mounted) return;
      if (!kIsWeb) {
        // Native: save-file dialog straight to disk.
        final path = await FilePicker.platform.saveFile(
          dialogTitle: L10n.global.t('Export workflow'),
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: ['md'],
        );
        if (path == null) return;
        await File(path).writeAsString(content);
        _snack(L10n.global.tArgs('Exported to {path}', {'path': path}));
        return;
      }
      // Web build: show + copy.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.trArgs('Export: {name}', {'name': fileName})),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: SelectableText(content,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: content));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(ctx.tr('Copy to clipboard')),
            ),
            FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.tr('Close'))),
          ],
        ),
      );
    } catch (e) {
      _snack(L10n.global.tArgs('Export failed: {e}', {'e': e}));
    }
  }

  Future<void> _delete(String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.trArgs('Delete workflow "{name}"?', {'name': name})),
        content:
            Text(ctx.tr('Run history and the workspace directory are kept.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTokens.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await deleteWorkflow(ref, name);
      _snack(L10n.global.tArgs('Deleted "{name}"', {'name': name}));
    } catch (e) {
      _snack(L10n.global.tArgs('Delete failed: {e}', {'e': e}));
    }
  }

  /// Trigger a run, then jump to the run monitor with the new run selected.
  Future<void> _run(WorkflowDefSummary def) async {
    await showWorkflowRunDialog(context, ref, def, onStarted: (runId) {
      ref.read(openWorkflowRunProvider.notifier).state = runId;
      if (mounted) context.go('/workflow-runs');
    });
  }

  void _showDetail(WorkflowDefSummary def) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _DetailDialog(
        def: def,
        onRun: () {
          Navigator.pop(ctx);
          _run(def);
        },
        onEdit: () {
          Navigator.pop(ctx);
          _openEditor(name: def.name);
        },
      ),
    );
  }

  // ── Build ──

  String? _selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final defs = ref.watch(workflowsProvider);

    return Padding(
      padding: const EdgeInsets.all(AppTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Text(
                    context.tr(
                        'Multi-step chains of agents and scripts, run on demand or on a schedule.'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12)),
              ),
              const SizedBox(width: AppTokens.s12),
              Flexible(
                flex: 3,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppTokens.s8,
                  runSpacing: AppTokens.s8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context.go('/workflow-runs'),
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: Text(context.tr('Run history')),
                    ),
                    OutlinedButton.icon(
                      onPressed: _draft,
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: Text(context.tr('Draft with agent')),
                    ),
                    OutlinedButton.icon(
                      onPressed: _import,
                      icon: const Icon(Icons.upload_outlined, size: 16),
                      label: Text(context.tr('Import')),
                    ),
                    FilledButton.icon(
                      onPressed: () => _openEditor(),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(context.tr('New workflow')),
                    ),
                    IconButton(
                      onPressed: _openSettings,
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      tooltip: context
                          .tr('Execution settings (LLM parallel, retries)'),
                    ),
                    IconButton(
                      onPressed: _refreshAll,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      tooltip: context.tr('Refresh'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.s12),
          Expanded(child: _buildDefs(c, defs)),
        ],
      ),
    );
  }

  Widget _buildDefs(AppColors c, AsyncValue<List<WorkflowDefSummary>> defs) {
    return defs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
          child: Text(context.trArgs('Cannot load workflows: {e}', {'e': e}),
              style: TextStyle(color: c.textSecondary))),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Text(
                context.tr(
                    'No workflows yet — click "New workflow" or "Import" to add one.\nDefinitions live in ~/senclaw/workflows/*.md'),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontSize: 13)),
          );
        }
        final runs = ref.watch(workflowRunsProvider).valueOrNull ?? const [];
        final sel = list.firstWhere((d) => d.name == _selected,
            orElse: () => list.first);
        List<WorkflowRun> runsOf(String n) =>
            runs.where((r) => r.workflowName == n).toList();
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 360,
              child: ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s8),
                itemBuilder: (ctx, i) {
                  final d = list[i];
                  return _card(c, d, runsOf(d.name), d.name == sel.name);
                },
              ),
            ),
            const SizedBox(width: AppTokens.s16),
            Expanded(child: _detailCard(c, sel, runsOf(sel.name))),
          ],
        );
      },
    );
  }

  // ── Run-derived status (only from data the panel has) ──

  /// Label + colour of a workflow from its newest run (`runs` is newest first).
  (String, Color) _statusOf(AppColors c, List<WorkflowRun> runs) {
    if (runs.isEmpty) return (context.tr('Never run'), c.textMuted);
    switch (runs.first.status) {
      case 'done':
        return (context.tr('Ready'), AppTokens.success);
      case 'partial-failed':
        return (context.tr('Failing'), AppTokens.danger);
      case 'running':
        return (context.tr('Running'), c.accent);
      default:
        return (context.tr('Stopped'), c.textMuted);
    }
  }

  String _when(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return iso;
    String p(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${p(t.month)}-${p(t.day)} ${p(t.hour)}:${p(t.minute)}';
  }

  Widget _card(AppColors c, WorkflowDefSummary d, List<WorkflowRun> runs,
      bool selected) {
    final (label, color) = _statusOf(c, runs);
    return Material(
      color: selected ? c.accent.withValues(alpha: 0.08) : c.surface,
      borderRadius: BorderRadius.circular(AppTokens.rLg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        onTap: () => setState(() => _selected = d.name),
        child: Container(
          padding: const EdgeInsets.all(AppTokens.s12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.rLg),
            border: Border.all(color: selected ? c.accent : c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(d.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14)),
                ),
                const SizedBox(width: AppTokens.s8),
                _chip(c, label, color: color),
              ]),
              if ((d.description ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(d.description!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12)),
                ),
              const SizedBox(height: AppTokens.s8),
              Wrap(spacing: 4, runSpacing: 4, children: [
                _chip(c, context.trArgs('{n} step', {'n': d.stepCount})),
                for (final inp in d.inputs.take(3))
                  _chip(c, inp.name,
                      color: inp.required ? AppTokens.brand : null),
              ]),
              if (runs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppTokens.s8),
                  child: Text(
                      context.trArgs('Last run: {when}',
                          {'when': _when(runs.first.createdAt)}),
                      style: TextStyle(color: c.textMuted, fontSize: 11)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Color _kindColor(AppColors c, String kind) => switch (kind) {
        'agent' => c.accent,
        'approval' => AppTokens.warning,
        _ => c.textMuted,
      };

  String _kindLabel(String kind) => switch (kind) {
        'agent' => context.tr('Agent'),
        'approval' => context.tr('Approval'),
        'script' => context.tr('Script'),
        _ => kind,
      };

  Widget _detailCard(
      AppColors c, WorkflowDefSummary d, List<WorkflowRun> runs) {
    // Step ids that failed in the newest run turn red in the pipeline.
    final failed = <String>{
      if (runs.isNotEmpty)
        for (final s in runs.first.steps)
          if (s.status == 'failed') s.id,
    };
    final recent = runs.take(8).toList();
    return Container(
      padding: const EdgeInsets.all(AppTokens.s16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700)),
                  if ((d.workspace ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(d.workspace!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: c.textMuted,
                              fontSize: 11,
                              fontFamily: AppTokens.fontMono)),
                    ),
                ],
              ),
            ),
            IconButton(
                tooltip: context.tr('Tune guidance'),
                onPressed: () => _openTune(d),
                icon: Icon(Icons.tune_rounded, color: c.textSecondary, size: 18)),
            IconButton(
                tooltip: context.tr('Details'),
                onPressed: () => _showDetail(d),
                icon: Icon(Icons.visibility_outlined,
                    color: c.textSecondary, size: 18)),
            IconButton(
                tooltip: context.tr('Export'),
                onPressed: () => _export(d.name),
                icon: Icon(Icons.download_outlined,
                    color: c.textSecondary, size: 18)),
            IconButton(
                tooltip: context.tr('Delete'),
                onPressed: () => _delete(d.name),
                icon: Icon(Icons.delete_outline,
                    color: AppTokens.danger, size: 18)),
            const SizedBox(width: AppTokens.s4),
            OutlinedButton.icon(
              onPressed: () => _openEditor(name: d.name),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(context.tr('Edit')),
            ),
            const SizedBox(width: AppTokens.s8),
            FilledButton.icon(
              onPressed: () => _run(d),
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: Text(context.tr('Run')),
            ),
          ]),
          const SizedBox(height: AppTokens.s16),
          Expanded(
            child: ListView(
              children: [
                for (var i = 0; i < d.steps.length; i++)
                  _stepRow(c, d.steps[i], i, i == d.steps.length - 1,
                      failed.contains(d.steps[i].id)),
              ],
            ),
          ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: AppTokens.s12),
            Divider(color: c.border, height: 1),
            const SizedBox(height: AppTokens.s12),
            Row(children: [
              Text(context.tr('Recent runs'),
                  style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
              const SizedBox(width: AppTokens.s8),
              Expanded(
                child: Wrap(spacing: 4, runSpacing: 4, children: [
                  for (final r in recent) _runPill(c, r),
                ]),
              ),
              TextButton(
                onPressed: () => context.go('/workflow-runs'),
                child: Text(context.tr('See all')),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _runPill(AppColors c, WorkflowRun r) {
    final (mark, color) = switch (r.status) {
      'done' => ('✓', AppTokens.success),
      'partial-failed' => ('✗', AppTokens.danger),
      'running' => ('…', c.accent),
      _ => ('–', c.textMuted),
    };
    return Tooltip(
      message: '${r.title} · ${_when(r.createdAt)}',
      child: _chip(c, '$mark ${_when(r.createdAt)}', color: color),
    );
  }

  Widget _stepRow(
      AppColors c, WorkflowStepDef s, int i, bool last, bool isError) {
    final color = isError ? AppTokens.danger : _kindColor(c, s.kind);
    final detail = [
      if (s.kind == 'agent' && (s.persona ?? '').isNotEmpty) s.persona!,
      if (s.dependsOn.isNotEmpty)
        context.trArgs('← waits for: {steps}', {'steps': s.dependsOn.join(', ')}),
      if (s.timeout != null) '${s.timeout}s',
    ].join(' · ');
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.15),
                  border: Border.all(color: color),
                ),
                child: Text('${i + 1}',
                    style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
              if (!last)
                Expanded(child: Container(width: 1.5, color: c.borderStrong)),
            ]),
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppTokens.s16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(s.id,
                              style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ),
                        if (detail.isNotEmpty)
                          Text(detail,
                              style:
                                  TextStyle(color: c.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTokens.s8),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _chip(c, _kindLabel(s.kind),
                        color: _kindColor(c, s.kind)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(AppColors c, String label, {Color? color}) {
    final fg = color ?? c.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTokens.rFull),
      ),
      child: Text(label, style: TextStyle(color: fg, fontSize: 11)),
    );
  }
}

// ── Editor dialog (create / edit / import paste) ────────────────────────────

class _EditorDialog extends StatelessWidget {
  const _EditorDialog({
    required this.title,
    required this.controller,
    this.okLabel = 'Save',
  });
  final String title;
  final TextEditingController controller;
  final String okLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 640,
        height: 440,
        child: TextField(
          controller: controller,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: context.tr('Markdown with YAML frontmatter…'),
            hintStyle: TextStyle(color: c.textSecondary),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr(okLabel))),
      ],
    );
  }
}

// ── Detail dialog ────────────────────────────────────────────────────────────

class _DetailDialog extends StatelessWidget {
  const _DetailDialog(
      {required this.def, required this.onRun, required this.onEdit});
  final WorkflowDefSummary def;
  final VoidCallback onRun;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.trArgs('Workflow: {name}', {'name': def.name})),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if ((def.description ?? '').isNotEmpty) ...[
                Text(def.description!,
                    style: TextStyle(color: c.textSecondary, fontSize: 13)),
                const SizedBox(height: AppTokens.s12),
              ],
              if ((def.workspace ?? '').isNotEmpty) ...[
                Text(
                    context.trArgs(
                        'Workspace: {path}', {'path': def.workspace}),
                    style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        fontFamily: 'monospace')),
                const SizedBox(height: AppTokens.s12),
              ],
              if (def.inputs.isNotEmpty) ...[
                Text(context.tr('Inputs'),
                    style: TextStyle(
                        color: c.textPrimary, fontWeight: FontWeight.w600)),
                const SizedBox(height: AppTokens.s6),
                for (final i in def.inputs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• ${i.name}'
                      '${i.required ? ' ${context.tr('(required)')}' : ''}'
                      '${i.defaultValue != null ? ' [${context.trArgs('default: {v}', {'v': i.defaultValue})}]' : ''}'
                      '${i.description != null ? ' — ${i.description}' : ''}',
                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: AppTokens.s12),
              ],
              Text(context.trArgs('Steps ({n})', {'n': def.steps.length}),
                  style: TextStyle(
                      color: c.textPrimary, fontWeight: FontWeight.w600)),
              const SizedBox(height: AppTokens.s6),
              for (final s in def.steps)
                Container(
                  margin: const EdgeInsets.only(bottom: AppTokens.s6),
                  padding: const EdgeInsets.all(AppTokens.s8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTokens.rMd),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Text(s.id,
                            style: TextStyle(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13)),
                        const SizedBox(width: AppTokens.s6),
                        Text(
                            s.kind == 'agent'
                                ? 'agent · ${s.persona ?? '?'}'
                                : 'script',
                            style: TextStyle(
                                color: s.kind == 'agent'
                                    ? AppTokens.brand
                                    : AppTokens.cyan,
                                fontSize: 11)),
                        if (s.timeout != null) ...[
                          const SizedBox(width: AppTokens.s6),
                          Text('${s.timeout}s',
                              style: TextStyle(
                                  color: c.textSecondary, fontSize: 11)),
                        ],
                      ]),
                      if (s.dependsOn.isNotEmpty)
                        Text(
                            context.trArgs('← waits for: {steps}',
                                {'steps': s.dependsOn.join(', ')}),
                            style: TextStyle(
                                color: c.textSecondary, fontSize: 11)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: onEdit, child: Text(context.tr('Edit'))),
        FilledButton.icon(
          onPressed: onRun,
          icon: const Icon(Icons.play_arrow_rounded, size: 16),
          label: Text(context.tr('Run')),
        ),
      ],
    );
  }
}
