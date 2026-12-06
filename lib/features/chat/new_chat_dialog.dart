import 'dart:io' show File, Platform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/i18n/l10n.dart';
import '../../core/prefs.dart';
import '../../core/transport/connection.dart';
import '../../models/project.dart';
import '../../theme/tokens.dart';
import '../cowork/cowork_providers.dart';
import '../projects/project_widgets.dart' show ProjectPicker;
import '../projects/projects_provider.dart'
    show activeProjectsProvider, newChatProjectProvider;
import '../workflow/workflow_quick_start.dart';
import 'agents_provider.dart';
import 'audio_service.dart';
import 'conversation_provider.dart';
import 'groups_provider.dart';
import 'image_attachment.dart';
import 'mini_chat_screen.dart' show subWindowIdProvider;
import 'widgets/slash_mention_input.dart';

class LlmConfig {
  final String id;
  final String label;
  // Full endpoint fields (GET /api/llm-config returns these, apiKey included)
  // so the editor can pre-fill when editing an existing endpoint.
  final String provider;
  final String baseUrl;
  final String apiKey;
  final String modelName;
  final String adapt;
  final int maxTokens;
  final int contextLength;

  /// Explicit vision-support override; null = daemon auto-infers from the
  /// model name (mirrors the web LLMSettings tri-state).
  final bool? vision;

  /// Edit-tool matching strategy for this model; null = daemon default
  /// (`exact`). One of `exact` | `fuzzy` | `udiff` | `whole`.
  final String? editFormat;
  const LlmConfig(
    this.id,
    this.label, {
    this.provider = '',
    this.baseUrl = '',
    this.apiKey = '',
    this.modelName = '',
    this.adapt = '',
    this.maxTokens = 0,
    this.contextLength = 0,
    this.vision,
    this.editFormat,
  });
}

/// LLM config list + the active model id per role (main/quick/cognitive).
/// A named class (not a record) so its provider type is stable across changes.
class LlmConfigData {
  final List<LlmConfig> configs;
  final String? activeId;
  final String? activeQuickId;
  final String? activeCognitiveId;
  const LlmConfigData({
    this.configs = const [],
    this.activeId,
    this.activeQuickId,
    this.activeCognitiveId,
  });
}

/// LLM configs for the model picker (`GET /api/llm-config`).
final llmConfigsProvider = FutureProvider<LlmConfigData>((ref) async {
  final r = await ref.read(apiClientProvider).get('/api/llm-config');
  if (r is! Map) return const LlmConfigData();
  final configs = ((r['configs'] as List?) ?? const [])
      .whereType<Map>()
      .map((m) => LlmConfig(
            '${m['id']}',
            '${m['label'] ?? m['id']}',
            provider: '${m['provider'] ?? ''}',
            baseUrl: '${m['baseURL'] ?? ''}',
            apiKey: '${m['apiKey'] ?? ''}',
            modelName: '${m['modelName'] ?? ''}',
            adapt: '${m['adapt'] ?? ''}',
            maxTokens: (m['maxTokens'] as num?)?.toInt() ?? 0,
            contextLength: (m['contextLength'] as num?)?.toInt() ?? 0,
            vision: m['vision'] is bool ? m['vision'] as bool : null,
            editFormat:
                m['editFormat'] is String ? m['editFormat'] as String : null,
          ))
      .toList();
  return LlmConfigData(
    configs: configs,
    activeId: r['activeId'] as String?,
    activeQuickId: r['activeQuickId'] as String?,
    activeCognitiveId: r['activeCognitiveId'] as String?,
  );
});

/// Whether the New Chat page is shown in the conversation area (replaces the
/// old modal dialog — the form now lives inline as a full page).
final showNewChatProvider = StateProvider<bool>((ref) => false);

/// Full-page New Chat form, rendered inside the conversation area (web
/// NewChatScreen). Replaces the previous modal dialog.
class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});
  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  final _msg = TextEditingController();
  String? _agentFolder;
  String? _modelId; // null = active default
  String _chatType = 'Agent'; // Agent | Plan | Dag (web Segmented)
  String _kind = 'chat'; // chat | code | cowork | schedule
  String? _workDir;
  // The project the session is created in (chat and code only). Chosen here
  // and fixed for the session's life: the daemon does not move a session
  // between projects afterwards.
  String? _projectId;
  String? _templateId; // selected cowork template
  String _freq = 'daily'; // schedule frequency (daily|weekly|monthly|once|advanced)
  final _schedTime = TextEditingController(text: '09:00');
  final _cron = TextEditingController(text: '0 9 * * *');
  bool _creating = false;

  // First-message attachments + mic dictation (parity with the main chat
  // composer in conversation_pane).
  final List<Map<String, String>> _attachments = [];
  final _recorder = AudioRecorder();
  bool _recording = false;
  bool _transcribing = false;

  bool get _isCode => _kind == 'code';
  bool get _isCowork => _kind == 'cowork';
  bool get _isSchedule => _kind == 'schedule';
  bool get _isWorkflow => _kind == 'workflow';

  /// The project picked, while it is still one a session can join.
  Project? get _project => _projectId == null
      ? null
      : ref
          .read(activeProjectsProvider)
          .where((p) => p.id == _projectId)
          .firstOrNull;

  /// The folder of a chat or code session: the project's root when there is a
  /// project (read-only), else what was picked.
  String? get _sessionDir => _project?.root ?? _workDir;

  @override
  void initState() {
    super.initState();
    // "New session here" on a project's page lands on this project.
    _projectId = ref.read(newChatProjectProvider);
    if (_projectId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(newChatProjectProvider.notifier).state = null;
      });
    }
    // The composer no longer owns an onChanged callback, so keep the Start
    // button's enabled state in step with the draft here.
    _msg.addListener(_onDraftChanged);
  }

  void _onDraftChanged() => setState(() {});

  @override
  void dispose() {
    _msg.removeListener(_onDraftChanged);
    _msg.dispose();
    _schedTime.dispose();
    _cron.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _attach() async {
    // Any file: images take the vision/OCR route, everything else is saved by
    // the daemon and its text extracted into the prompt.
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (res == null) return;
    for (final f in res.files) {
      final bytes = f.bytes;
      if (bytes == null) continue;
      final Map<String, String> att;
      if (isImageExtension(f.extension)) {
        att = await buildImageAttachment(bytes, mimeForExtension(f.extension));
      } else {
        if (bytes.length > kMaxDocBytes) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${f.name} > ${kMaxDocBytes ~/ (1024 * 1024)}MB'),
          ));
          continue;
        }
        att = buildDocumentAttachment(
            bytes, documentMimeForExtension(f.extension), f.name);
      }
      if (!mounted) return;
      setState(() => _attachments.add(att));
    }
  }

  /// Toggle mic recording. On stop, send the audio to Whisper and append the
  /// recognized text to the composer.
  Future<void> _toggleMic() async {
    if (_recording) {
      setState(() {
        _recording = false;
        _transcribing = true;
      });
      try {
        final out = await _recorder.stop();
        if (out == null) return;
        Uint8List bytes;
        String filename;
        if (kIsWeb) {
          bytes = (await http.get(Uri.parse(out))).bodyBytes;
          filename = 'recording.webm';
        } else {
          bytes = await File(out).readAsBytes();
          filename = out.split(Platform.pathSeparator).last;
        }
        final text =
            await ref.read(audioServiceProvider).transcribe(bytes, filename);
        if (text.isNotEmpty) {
          final prefix = _msg.text.trimRight();
          setState(
              () => _msg.text = prefix.isEmpty ? text : '$prefix $text');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(context
                    .trArgs('Transcription failed: {e}', {'e': e}))),
          );
        }
      } finally {
        if (mounted) setState(() => _transcribing = false);
      }
      return;
    }
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.tr('Microphone permission denied'))),
        );
      }
      return;
    }
    String path = '';
    if (!kIsWeb) {
      final dir = await getTemporaryDirectory();
      path =
          '${dir.path}${Platform.pathSeparator}senclaw_rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
    }
    await _recorder.start(const RecordConfig(), path: path);
    if (mounted) setState(() => _recording = true);
  }

  /// Attach + mic buttons shared by the full and mini composer toolbars.
  List<Widget> _micAttachButtons(AppColors c) => [
        IconButton(
          tooltip: context.tr('Attach images'),
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.attach_file, size: 18, color: c.textSecondary),
          onPressed: _attach,
        ),
        IconButton(
          tooltip: _recording
              ? context.tr('Stop recording')
              : context.tr('Dictate (Whisper)'),
          visualDensity: VisualDensity.compact,
          icon: _transcribing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_recording ? Icons.stop_circle : Icons.mic_none,
                  size: 18,
                  color: _recording ? AppTokens.danger : c.textSecondary),
          onPressed: _transcribing ? null : _toggleMic,
        ),
      ];

  static const _kRecentDirs = 'senclaw:recent-workdirs';

  Future<void> _pickFolder() async {
    final p = await _pickProject();
    if (p != null) setState(() => _workDir = p.isEmpty ? null : p);
  }

  Future<void> _pickTime() async {
    final parts = _schedTime.text.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.firstOrNull ?? '') ?? 9,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
    );
    final picked = await showTimePicker(
        context: context,
        initialTime: initial,
        builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx)
                .copyWith(alwaysUse24HourFormat: true),
            child: child!));
    if (picked != null) {
      setState(() => _schedTime.text =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  /// Web-style project picker: search + recent projects + add new + "don't
  /// work in a project". Returns null=cancel, ''=clear, or the chosen path.
  Future<String?> _pickProject() async {
    final prefs = ref.read(prefsHelperProvider);
    final recents = prefs.stringSet(_kRecentDirs).toList()..sort();
    var query = '';
    return showDialog<String>(
      context: context,
      builder: (dctx) {
        final c = dctx.colors;
        return StatefulBuilder(builder: (dctx, setLocal) {
          final filtered = recents
              .where((p) => p.toLowerCase().contains(query.toLowerCase()))
              .toList();
          return Dialog(
            backgroundColor: c.surface,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppTokens.s12),
                    child: TextField(
                      autofocus: true,
                      onChanged: (v) => setLocal(() => query = v),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search, size: 16),
                        hintText: dctx.tr('Search projects'),
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      children: [
                        for (final p in filtered)
                          ListTile(
                            dense: true,
                            leading: Icon(Icons.folder_outlined,
                                size: 18, color: c.accent),
                            title: Text(
                                p.split('/').where((s) => s.isNotEmpty).last,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(p,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: c.textMuted, fontSize: 11)),
                            onTap: () => Navigator.of(dctx).pop(p),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppTokens.s16,
                        AppTokens.s8, AppTokens.s16, 2),
                    child: Text(dctx.tr('ADD NEW PROJECT'),
                        style: TextStyle(
                            color: c.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5)),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.add_box_outlined, size: 18),
                    title: Text(dctx.tr('Start from scratch')),
                    subtitle: Text(dctx.tr('Create a new folder'),
                        style: TextStyle(color: c.textMuted, fontSize: 11)),
                    onTap: () async {
                      final created = await _createProjectFolder(dctx);
                      if (created != null && dctx.mounted) {
                        prefs.setStringSet(_kRecentDirs,
                            {...prefs.stringSet(_kRecentDirs), created});
                        Navigator.of(dctx).pop(created);
                      }
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.folder_open_outlined, size: 18),
                    title: Text(dctx.tr('Use an existing folder')),
                    onTap: () async {
                      final dir =
                          await FilePicker.platform.getDirectoryPath();
                      if (dir != null) {
                        prefs.setStringSet(
                            _kRecentDirs, {...prefs.stringSet(_kRecentDirs), dir});
                      }
                      if (dctx.mounted) Navigator.of(dctx).pop(dir);
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.do_not_disturb_alt_outlined,
                        size: 18, color: c.textMuted),
                    title: Text(dctx.tr("Don't work in a project"),
                        style: TextStyle(color: c.textMuted)),
                    onTap: () => Navigator.of(dctx).pop(''),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Future<void> _start() async {
    final text = _msg.text.trim();
    if (text.isEmpty) return;

    // Schedule: create a scheduled task (not a chat).
    if (_isSchedule) {
      setState(() => _creating = true);
      try {
        await ref.read(apiClientProvider).post('/api/space/schedules', body: {
          'prompt': text,
          'label': text.length > 40 ? '${text.substring(0, 40)}…' : text,
          if (_freq == 'advanced')
            'cron_advanced': _cron.text.trim()
          else ...{
            'frequency': _freq,
            'time_local': _schedTime.text.trim(),
          },
          'agent_mode': _chatType,
          if (_modelId != null && _modelId!.isNotEmpty) 'model_id': _modelId,
          if (_agentFolder != null && _agentFolder!.isNotEmpty)
            'agent_folder': _agentFolder,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('Schedule created'))));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(context.trArgs('Failed: {e}', {'e': e}))));
        }
      }
      if (mounted) {
        setState(() => _creating = false);
        ref.read(showNewChatProvider.notifier).state = false;
      }
      return;
    }

    // Cowork: spin up a team from the chosen template, then open its chat and
    // hand it the goal as the first message.
    if (_isCowork) {
      final tmplId = _templateId ??
          ref.read(coworkTemplatesProvider).valueOrNull?.firstOrNull?.id;
      if (tmplId == null) return;
      setState(() => _creating = true);
      final teamId =
          await createTeamFromTemplate(ref, tmplId, workspaceDir: _workDir);
      if (!mounted) return;
      setState(() => _creating = false);
      if (teamId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr('Failed to create team'))));
        return;
      }
      final jid = 'cowork:$teamId';
      ref.read(selectedJidProvider.notifier).state = jid;
      final convo = ref.read(conversationProvider(jid).notifier);
      convo.setAgentMode('Dag');
      convo.sendText(text, attachments: List.of(_attachments));
      ref.read(showNewChatProvider.notifier).state = false;
      return;
    }

    final agents = ref.read(agentsProvider);
    final folder = _agentFolder ??
        ref.read(agentsProvider.notifier).defaultAgent?.folder ??
        'main';
    final agentName =
        agents.where((a) => a.folder == folder).map((a) => a.name).firstOrNull ??
            folder;
    final name = text.length > 40 ? '${text.substring(0, 40)}…' : text;

    final jid = ref.read(groupsProvider.notifier).createChat(
          folder: folder,
          name: name.isEmpty
              ? context.trArgs('New chat with {agent}', {'agent': agentName})
              : name,
          isCode: _isCode,
          workDir: _sessionDir,
          modelId: _modelId,
          projectId: _project?.id,
        );
    ref.read(selectedJidProvider.notifier).state = jid;
    // Instantiates the conversation notifier (subscribes) and queues the
    // first message right after the register:group frame on the same socket.
    final convo = ref.read(conversationProvider(jid).notifier);
    convo.setAgentMode(_chatType); // Agent / Plan / Dag
    convo.sendText(text, attachments: List.of(_attachments));
    ref.read(showNewChatProvider.notifier).state = false;
  }

  /// "Start from scratch": prompt for a path, POST /api/workspace/mkdir, and
  /// return the canonical created path (null on cancel/error).
  Future<String?> _createProjectFolder(BuildContext ctx) async {
    final ctrl = TextEditingController(text: '~/');
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        title: Text(dctx.tr('Start a new project folder')),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: dctx.tr('Folder path'),
              hintText: '~/projects/my-app',
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => Navigator.of(dctx).pop(true),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dctx).pop(false),
              child: Text(dctx.tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.of(dctx).pop(true),
              child: Text(dctx.tr('Create'))),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return null;
    try {
      final r = await ref.read(apiClientProvider).post('/api/workspace/mkdir',
          body: {'path': ctrl.text.trim(), 'recursive': true});
      return (r is Map ? r['path'] as String? : null) ?? ctrl.text.trim();
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
            content: Text(ctx.trArgs('Create failed: {e}', {'e': e}))));
      }
      return null;
    }
  }

  /// The muted line under the page title: the generic invitation, or what the
  /// picked kind (or project) needs.
  String _subtitle() {
    if (_isWorkflow) {
      return context.tr(
          'Pick a saved routine, or describe a new one and let the agent build it.');
    }
    if (_isSchedule) {
      return context.tr('Describe the task and when it should run.');
    }
    if (_isCowork) {
      return context.tr('Pick a template, then describe the goal.');
    }
    if (_project != null && !_isCode) {
      return context.trArgs(
          'In the project “{name}” — it works in the project folder.',
          {'name': _project!.name});
    }
    return context.tr(
        'Pick how to work and where, then tell the agent what you need.');
  }

  static const _suggestions = [
    'Summarize my unread messages',
    'Plan a project roadmap',
    'Research a topic and cite sources',
    'Help me debug an error',
  ];

  /// Profile (agent) dropdown — shared by the full + mini toolbars.
  Widget _profileDropdownInner(AppColors c, List<AgentInfo> agents,
      {String hint = 'Default'}) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _agentFolder,
        isExpanded: true,
        isDense: true,
        hint: Row(children: [
          Icon(Icons.person_outline, size: 13, color: c.textMuted),
          const SizedBox(width: 4),
          Text(context.tr(hint),
              style: TextStyle(color: c.textSecondary, fontSize: 13)),
        ]),
        style: TextStyle(color: c.textPrimary, fontSize: 13),
        items: [
          for (final a in agents)
            DropdownMenuItem(
                value: a.folder,
                child: Text(a.name, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _agentFolder = v),
      ),
    );
  }

  /// Model dropdown — shared by the full + mini toolbars.
  Widget _modelDropdownInner(AppColors c, AsyncValue<LlmConfigData> llm) {
    return llm.maybeWhen(
      data: (d) => DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _modelId,
          isExpanded: true,
          isDense: true,
          hint: Text(context.tr('Model'),
              style: TextStyle(color: c.textSecondary, fontSize: 13)),
          style: TextStyle(color: c.textPrimary, fontSize: 13),
          items: [
            DropdownMenuItem(
                value: null,
                child: Text(context.tr('Active default'),
                    style: TextStyle(color: c.textSecondary, fontSize: 13))),
            for (final m in d.configs)
              DropdownMenuItem(
                  value: m.id,
                  child: Text(m.label, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _modelId = v),
        ),
      ),
      orElse: () => const SizedBox.shrink(),
    );
  }

  /// Compact toolbar for a narrow composer (chat and code): the agent, model
  /// and folder live in the selector row above, so only the mode icons, the
  /// attach / mic buttons and send remain.
  Widget _miniChatToolbar(BuildContext context, AppColors c, bool canStart) {
    return Row(children: [
      _ModeIcons(
        value: _chatType,
        onChanged: (t) => setState(() => _chatType = t),
      ),
      const Spacer(),
      ..._micAttachButtons(c),
      _SendButton(enabled: canStart && !_creating, onTap: _start),
    ]);
  }

  /// Compact two-row schedule toolbar for the narrow mini-chat window: profile +
  /// model on top, then frequency + time/cron + send underneath.
  Widget _miniScheduleToolbar(BuildContext context, AppColors c,
      List<AgentInfo> agents, AsyncValue<LlmConfigData> llm, bool canStart) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Expanded(child: _profileDropdownInner(c, agents, hint: 'Profile')),
          const SizedBox(width: AppTokens.s8),
          Expanded(child: _modelDropdownInner(c, llm)),
        ]),
        const SizedBox(height: AppTokens.s8),
        Row(children: [
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _freq,
                isExpanded: true,
                isDense: true,
                style: TextStyle(color: c.textPrimary, fontSize: 13),
                items: [
                  DropdownMenuItem(
                      value: 'daily', child: Text(context.tr('Daily'))),
                  DropdownMenuItem(
                      value: 'weekly', child: Text(context.tr('Weekly'))),
                  DropdownMenuItem(
                      value: 'monthly', child: Text(context.tr('Monthly'))),
                  DropdownMenuItem(
                      value: 'once', child: Text(context.tr('Once'))),
                  DropdownMenuItem(
                      value: 'advanced', child: Text(context.tr('Advanced'))),
                ],
                onChanged: (v) => setState(() => _freq = v ?? 'daily'),
              ),
            ),
          ),
          const SizedBox(width: AppTokens.s8),
          if (_freq == 'advanced')
            Expanded(
              child: TextField(
                controller: _cron,
                decoration: const InputDecoration(
                    hintText: '0 9 * * *',
                    isDense: true,
                    isCollapsed: true,
                    border: InputBorder.none),
                style: const TextStyle(
                    fontSize: 12, fontFamily: AppTokens.fontMono),
              ),
            )
          else
            GestureDetector(
              onTap: _pickTime,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: c.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppTokens.rMd),
                  border: Border.all(color: c.border),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.schedule, size: 13, color: c.textMuted),
                  const SizedBox(width: 4),
                  Text(_schedTime.text,
                      style:
                          TextStyle(color: c.textPrimary, fontSize: 13)),
                ]),
              ),
            ),
          const SizedBox(width: AppTokens.s8),
          _SendButton(enabled: canStart && !_creating, onTap: _start),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final agents = ref.watch(agentsProvider).where((a) => !a.isSchedule).toList();
    final llm = ref.watch(llmConfigsProvider);
    final projects = ref.watch(activeProjectsProvider);
    // Offered for chat and code only, and only once there is a project to pick.
    final showProject = (_kind == 'chat' || _kind == 'code') &&
        (projects.isNotEmpty || _project != null);
    final canStart = _msg.text.trim().isNotEmpty;
    // The compact mini-chat window hides the quick-suggestion chips (too little
    // room); the full New Chat page still shows them.
    final isMini = ref.watch(subWindowIdProvider) != null;

    // Agent, model and folder are fields of the selector row for chat and code;
    // cowork and schedule keep theirs in the composer toolbar.
    final isConversation = _kind == 'chat' || _kind == 'code';
    final projectLocked = _project != null;

    Widget field(String label, double width, Widget child) =>
        _LabeledField(label: context.tr(label), width: width, child: child);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          AppTokens.s24, isMini ? AppTokens.s24 : 56, AppTokens.s24, AppTokens.s24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('Start a new session'),
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 24,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTokens.s4),
              Text(_subtitle(),
                  style: TextStyle(color: c.textMuted, fontSize: 13.5)),
              const SizedBox(height: AppTokens.s20),
              _KindCards(
                kind: _kind,
                onChanged: (k) => setState(() {
                  _kind = k;
                  if (k != 'code') _workDir = null;
                  // Only chat and code sessions can be in a project.
                  if (k != 'chat' && k != 'code') _projectId = null;
                }),
              ),
              if (isConversation) ...[
                const SizedBox(height: AppTokens.s16),
                Wrap(
                  spacing: AppTokens.s16,
                  runSpacing: AppTokens.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (showProject)
                      field(
                          'Project',
                          220,
                          ProjectPicker(
                              value: _project?.id,
                              onChanged: (id) =>
                                  setState(() => _projectId = id))),
                    field('Agent', 180, _profileDropdownInner(c, agents)),
                    if (llm.hasValue)
                      field('Model', 180, _modelDropdownInner(c, llm)),
                    if (_isCode)
                      _LabeledField(
                        label: context.tr('Folder'),
                        child: _FolderPill(
                            workDir: _sessionDir,
                            onTap: projectLocked ? null : _pickFolder),
                      ),
                  ],
                ),
                if (_project?.root != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppTokens.s8),
                    child: Tooltip(
                      message: context.tr('The folder follows the project'),
                      child: Row(children: [
                        Icon(Icons.lock_outline, size: 12, color: c.textMuted),
                        const SizedBox(width: AppTokens.s4),
                        Flexible(
                          child: Text(_project!.root,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 11.5,
                                  fontFamily: AppTokens.fontMono)),
                        ),
                      ]),
                    ),
                  ),
              ],
              const SizedBox(height: AppTokens.s20),
              // Workflow kind swaps the composer for the quick-start panel
              // (pick & run a saved workflow, or create one with the agent).
              if (_isWorkflow)
                const WorkflowQuickStart()
              else ...[
              // Unified input card: textarea + toolbar in one rounded surface.
              Container(
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppTokens.rXl),
                  border: Border.all(color: c.accent),
                  boxShadow: [
                    BoxShadow(
                        color: c.accent.withValues(alpha: 0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 8)),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppTokens.s16, AppTokens.s12, AppTokens.s16, 0),
                      // Same `/ # @` affordances as an open conversation. Files
                      // are only offered once a workspace is picked.
                      child: SlashMentionField(
                        controller: _msg,
                        onSend: canStart ? _start : () {},
                        fileScope: mentionScopeForPath(_sessionDir),
                        autofocus: true,
                        minLines: 3,
                        decoration: InputDecoration(
                          hintText: context.tr(
                              'Ask anything, or describe a task…   / # skill · @ file'),
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                      ),
                    ),
                    if (_attachments.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                            AppTokens.s16, AppTokens.s8, AppTokens.s16, 0),
                        child: Wrap(
                          spacing: AppTokens.s8,
                          runSpacing: AppTokens.s8,
                          children: [
                            for (var i = 0; i < _attachments.length; i++)
                              // Documents show their filename; a picked image
                              // has none, so it stays numbered.
                              Chip(
                                label: Text(
                                    _attachments[i]['name'] ??
                                        context.trArgs(
                                            'image {n}', {'n': i + 1}),
                                    style: const TextStyle(fontSize: 12)),
                                avatar: Icon(
                                  (_attachments[i]['mimeType'] ?? '')
                                          .startsWith('image/')
                                      ? Icons.image_outlined
                                      : Icons.description_outlined,
                                  size: 14,
                                ),
                                onDeleted: () => setState(
                                    () => _attachments.removeAt(i)),
                              ),
                          ],
                        ),
                    ),
                    Divider(height: AppTokens.s16, color: c.border),
                    // Toolbar row.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppTokens.s8, 0, AppTokens.s8, AppTokens.s8),
                      child: LayoutBuilder(builder: (context, constraints) {
                        // Adapt to available width, not just the mini window:
                        // narrow → compact two-row toolbar; wide → single row.
                        final compact = constraints.maxWidth < 460;
                        return compact && !_isCowork
                          ? (_isSchedule
                              ? _miniScheduleToolbar(
                                  context, c, agents, llm, canStart)
                              : _miniChatToolbar(context, c, canStart))
                          : Row(
                        children: [
                          if (_isCowork) ...[
                            _FolderPill(
                                workDir: _workDir, onTap: _pickFolder),
                            Container(
                                width: 1,
                                height: 16,
                                color: c.border,
                                margin: const EdgeInsets.symmetric(
                                    horizontal: AppTokens.s4)),
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: Builder(builder: (_) {
                                  final tmpls = ref
                                          .watch(coworkTemplatesProvider)
                                          .valueOrNull ??
                                      const [];
                                  final sel =
                                      _templateId ?? tmpls.firstOrNull?.id;
                                  return DropdownButton<String>(
                                    value: tmpls.any((t) => t.id == sel)
                                        ? sel
                                        : null,
                                    isExpanded: true,
                                    isDense: true,
                                    hint: Row(children: [
                                      Icon(Icons.groups_outlined,
                                          size: 13, color: c.textMuted),
                                      const SizedBox(width: 4),
                                      Text(context.tr('Pick a team template'),
                                          style: TextStyle(
                                              color: c.textSecondary,
                                              fontSize: 13)),
                                    ]),
                                    style: TextStyle(
                                        color: c.textPrimary, fontSize: 13),
                                    items: [
                                      for (final t in tmpls)
                                        DropdownMenuItem(
                                            value: t.id,
                                            child: Text('${t.icon} ${t.name}',
                                                overflow:
                                                    TextOverflow.ellipsis)),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _templateId = v),
                                  );
                                }),
                              ),
                            ),
                          ] else if (_isSchedule) ...[
                            // Order: Profile · Model · schedule type · time.
                            // Profile (agent) to run the schedule.
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _agentFolder,
                                  isExpanded: true,
                                  isDense: true,
                                  hint: Row(children: [
                                    Icon(Icons.person_outline,
                                        size: 13, color: c.textMuted),
                                    const SizedBox(width: 4),
                                    Text(context.tr('Profile'),
                                        style: TextStyle(
                                            color: c.textSecondary,
                                            fontSize: 13)),
                                  ]),
                                  style: TextStyle(
                                      color: c.textPrimary, fontSize: 13),
                                  items: [
                                    for (final a in agents)
                                      DropdownMenuItem(
                                          value: a.folder,
                                          child: Text(a.name,
                                              overflow:
                                                  TextOverflow.ellipsis)),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _agentFolder = v),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppTokens.s8),
                            // Model.
                            Expanded(
                              child: llm.maybeWhen(
                                data: (d) => DropdownButtonHideUnderline(
                                  child: DropdownButton<String?>(
                                    value: _modelId,
                                    isExpanded: true,
                                    isDense: true,
                                    hint: Text(context.tr('Model'),
                                        style: TextStyle(
                                            color: c.textSecondary,
                                            fontSize: 13)),
                                    style: TextStyle(
                                        color: c.textPrimary, fontSize: 13),
                                    items: [
                                      DropdownMenuItem(
                                          value: null,
                                          child: Text(context.tr('Default'),
                                              style: TextStyle(
                                                  color: c.textSecondary,
                                                  fontSize: 13))),
                                      for (final m in d.configs)
                                        DropdownMenuItem(
                                            value: m.id,
                                            child: Text(m.label,
                                                overflow:
                                                    TextOverflow.ellipsis)),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _modelId = v),
                                  ),
                                ),
                                orElse: () => const SizedBox.shrink(),
                              ),
                            ),
                            const SizedBox(width: AppTokens.s8),
                            // Schedule type (loại lịch).
                            SizedBox(
                              width: 100,
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _freq,
                                  isExpanded: true,
                                  isDense: true,
                                  style: TextStyle(
                                      color: c.textPrimary, fontSize: 13),
                                  items: [
                                    DropdownMenuItem(
                                        value: 'daily',
                                        child: Text(context.tr('Daily'))),
                                    DropdownMenuItem(
                                        value: 'weekly',
                                        child: Text(context.tr('Weekly'))),
                                    DropdownMenuItem(
                                        value: 'monthly',
                                        child: Text(context.tr('Monthly'))),
                                    DropdownMenuItem(
                                        value: 'once',
                                        child: Text(context.tr('Once'))),
                                    DropdownMenuItem(
                                        value: 'advanced',
                                        child: Text(context.tr('Advanced'))),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _freq = v ?? 'daily'),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppTokens.s8),
                            if (_freq == 'advanced')
                              SizedBox(
                                width: 120,
                                child: TextField(
                                  controller: _cron,
                                  decoration: const InputDecoration(
                                      hintText: '0 9 * * *',
                                      isDense: true,
                                      isCollapsed: true,
                                      border: InputBorder.none),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontFamily: AppTokens.fontMono),
                                ),
                              )
                            else
                              GestureDetector(
                                onTap: _pickTime,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: c.surfaceAlt,
                                    borderRadius:
                                        BorderRadius.circular(AppTokens.rMd),
                                    border: Border.all(color: c.border),
                                  ),
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.schedule,
                                            size: 13, color: c.textMuted),
                                        const SizedBox(width: 4),
                                        Text(_schedTime.text,
                                            style: TextStyle(
                                                color: c.textPrimary,
                                                fontSize: 13)),
                                      ]),
                                ),
                              ),
                          ] else ...[
                          _ModeIcons(
                            value: _chatType,
                            onChanged: (t) => setState(() => _chatType = t),
                          ),
                          const Spacer(),
                          ..._micAttachButtons(c),
                          ],
                          const SizedBox(width: AppTokens.s8),
                          _SendButton(
                              enabled: canStart && !_creating, onTap: _start),
                        ],
                      );
                      }),
                    ),
                  ],
                ),
              ),
              if (!isMini) ...[
                const SizedBox(height: AppTokens.s8),
                Text(context.tr('Enter to send · Shift+Enter for a new line'),
                    style: TextStyle(color: c.textMuted, fontSize: 11.5)),
              ],
              // Suggestion chips — full window only (hidden in the mini chat).
              if (!isMini) ...[
                const SizedBox(height: AppTokens.s20),
                Text(context.tr('Suggestions'),
                    style: TextStyle(
                        color: c.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: AppTokens.s8),
                Wrap(
                  spacing: AppTokens.s8,
                  runSpacing: AppTokens.s8,
                  children: [
                    for (final s in _suggestions)
                      _SuggestionChip(
                          text: context.tr(s),
                          onTap: () =>
                              setState(() => _msg.text = context.tr(s))),
                  ],
                ),
              ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Session kinds behind the selector's More menu: (kind, label).
const _moreKinds = [
  ('cowork', '👥 Cowork'),
  ('schedule', '🕐 Schedule'),
  ('workflow', '🔁 Workflow'),
];

/// Chat and Code cards, plus a More card for Cowork / Schedule / Workflow.
/// Chat and Code are conversations; the rest create something that runs on its
/// own (a team, a schedule, a workflow), so they sit behind More, which then
/// shows the picked one as the selected card.
class _KindCards extends StatelessWidget {
  const _KindCards({required this.kind, required this.onChanged});
  final String kind;
  final void Function(String) onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final other = _moreKinds.where((k) => k.$1 == kind).firstOrNull;

    Widget card({
      required bool selected,
      required IconData icon,
      required Widget title,
      required Widget sub,
    }) =>
        AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(AppTokens.s12),
          decoration: BoxDecoration(
            color: selected ? c.accent.withValues(alpha: 0.06) : c.surface,
            borderRadius: BorderRadius.circular(AppTokens.rLg),
            border: Border.all(color: selected ? c.accent : c.border),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: selected
                    ? c.accent.withValues(alpha: 0.14)
                    : c.surfaceAlt,
                borderRadius: BorderRadius.circular(AppTokens.rMd),
              ),
              child: Icon(icon,
                  size: 18, color: selected ? c.accent : c.textSecondary),
            ),
            const SizedBox(width: AppTokens.s12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [title, const SizedBox(height: 2), sub]),
            ),
          ]),
        );

    Widget title(String text, bool selected) => Text(text,
        style: TextStyle(
            color: c.textPrimary, fontSize: 14, fontWeight: FontWeight.w700));
    Widget sub(String text) => Text(text,
        style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.3));

    Widget kindCard(String value, IconData icon, String name, String blurb) =>
        Expanded(
          flex: 5,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(value),
              child: card(
                selected: kind == value,
                icon: icon,
                title: title(context.tr(name), kind == value),
                sub: sub(context.tr(blurb)),
              ),
            ),
          ),
        );

    final moreSelected = other != null;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        kindCard('chat', Icons.chat_bubble_outline, 'Chat',
            'Ask, research, write. No folder needed.'),
        const SizedBox(width: AppTokens.s12),
        kindCard('code', Icons.code, 'Code',
            'Read, edit and run code in a folder.'),
        const SizedBox(width: AppTokens.s12),
        Expanded(
          flex: 4,
          child: PopupMenuButton<String>(
            key: const ValueKey('new-session-more-kinds'),
            tooltip: context.tr('More session kinds'),
            padding: EdgeInsets.zero,
            onSelected: onChanged,
            itemBuilder: (_) => [
              for (final (value, label) in _moreKinds)
                PopupMenuItem(value: value, child: Text(context.tr(label))),
            ],
            child: card(
              selected: moreSelected,
              icon: Icons.more_horiz,
              title: Row(children: [
                Flexible(
                  child: title(
                      context.tr(moreSelected ? other.$2 : 'More'),
                      moreSelected),
                ),
                Icon(Icons.arrow_drop_down, size: 18, color: c.textSecondary),
              ]),
              // RichText, not Text: the kind names listed here are not session
              // labels, so a lookup by label text must only meet the menu items.
              sub: RichText(
                textScaler: MediaQuery.textScalerOf(context),
                text: TextSpan(
                    text: context.tr('Cowork · Schedule · Workflow'),
                    style: TextStyle(
                        color: c.textMuted, fontSize: 12, height: 1.3)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A muted label before an outlined field. [width] fixes the field's width
/// (needed by dropdowns); without it the field hugs its child.
class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child, this.width});
  final String label;
  final double? width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
      const SizedBox(width: AppTokens.s8),
      Container(
        width: width,
        padding:
            const EdgeInsets.symmetric(horizontal: AppTokens.s8, vertical: 5),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.rMd),
          border: Border.all(color: c.border),
        ),
        child: child,
      ),
    ]);
  }
}

/// Agent / Plan / Dag icon segmented (web ⚡/💡/🔀).
class _ModeIcons extends StatelessWidget {
  const _ModeIcons({required this.value, required this.onChanged});
  final String value;
  final void Function(String) onChanged;
  static const _opts = [
    ('Agent', Icons.bolt, 'Agent — full tool access'),
    ('Plan', Icons.lightbulb_outline, 'Plan — research then propose'),
    ('Dag', Icons.account_tree_outlined, 'DAG — multi-agent dispatch'),
  ];
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTokens.rLg),
        border: Border.all(color: c.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (val, icon, tip) in _opts)
          Tooltip(
            message: context.tr(tip),
            child: GestureDetector(
              onTap: () => onChanged(val),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s8, vertical: AppTokens.s4),
                decoration: BoxDecoration(
                  color: value == val ? c.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.rMd),
                ),
                child: Icon(icon,
                    size: 16,
                    color: value == val ? Colors.white : c.textSecondary),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Round send button (web Start arrow).
class _SendButton extends StatelessWidget {
  const _SendButton({required this.enabled, required this.onTap});
  final bool enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: context.tr('Start (Enter)'),
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: enabled ? c.accent : c.surfaceAlt,
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.arrow_upward,
              size: 16, color: enabled ? Colors.white : c.textMuted),
        ),
      ),
    );
  }
}

/// Folder pill (Code chats) — picks a workspace folder.
class _FolderPill extends StatelessWidget {
  const _FolderPill({required this.workDir, required this.onTap});
  final String? workDir;

  /// Null locks the folder: it is the project's, and only the project changes it.
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final has = workDir != null;
    final name = has
        ? (workDir!.split('/').where((s) => s.isNotEmpty).lastOrNull ??
            context.tr('Folder'))
        : context.tr('Folder');
    return Tooltip(
      message: onTap == null ? context.tr('The folder follows the project') : '',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: has ? c.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.rMd),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.folder_open_outlined,
                size: 13, color: has ? c.accent : c.textMuted),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: has ? c.accent : c.textSecondary, fontSize: 12)),
            ),
            if (onTap == null) ...[
              const SizedBox(width: 4),
              Icon(Icons.lock_outline, size: 11, color: c.accent),
            ],
          ]),
        ),
      ),
    );
  }
}

/// A suggestion chip that fills the input when tapped.
class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: AppTokens.s12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTokens.rXl),
          border: Border.all(color: c.border),
        ),
        child: Text(text,
            style: TextStyle(color: c.textSecondary, fontSize: 12)),
      ),
    );
  }
}
