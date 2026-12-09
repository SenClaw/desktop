import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../core/transport/api_client.dart' show ApiException;
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';

/// What a paired Connect device may do, as `/api/channels/:id/policy` serves
/// it. The daemon owns the rules (`channels::policy` in `../senclaw`); this
/// screen only shows and edits the stored policy, so presets are applied by
/// sending `{preset}` and reading back what the daemon made of it.
class ChannelPolicyView {
  ChannelPolicyView(this.channelId, this.policy, this.blocked);

  final int channelId;
  final Map<String, dynamic> policy;
  final int blocked;

  factory ChannelPolicyView.fromJson(Map<String, dynamic> j) => ChannelPolicyView(
        (j['channelId'] as num?)?.toInt() ?? 0,
        ((j['policy'] as Map?) ?? const {}).cast<String, dynamic>(),
        (j['blocked'] as num?)?.toInt() ?? 0,
      );

  String get preset => '${policy['preset'] ?? 'custom'}';

  /// Paired before levels existed: full access until the owner picks one.
  bool get legacy => policy['legacy'] == true;

  Map<String, dynamic> get areas =>
      ((policy['areas'] as Map?) ?? const {}).cast<String, dynamic>();

  /// `none`, `read` or `write`.
  String access(String area) => '${areas[area] ?? 'none'}';

  Set<String> get admin =>
      ((policy['admin'] as List?) ?? const []).map((e) => '$e').toSet();
}

/// Every Connect channel's level, for the channel list.
final channelPoliciesProvider =
    FutureProvider.autoDispose<Map<int, ChannelPolicyView>>((ref) async {
  final r = await ref.read(apiClientProvider).get('/api/channels/policies');
  final items = (r is Map ? r['items'] : null) as List? ?? const [];
  return {
    for (final m in items.whereType<Map>())
      (m['channelId'] as num).toInt():
          ChannelPolicyView.fromJson(m.cast<String, dynamic>()),
  };
});

const kPresets = ['full', 'standard', 'chat', 'read'];

String presetLabel(BuildContext context, String preset) => switch (preset) {
      'full' => context.tr('Full access'),
      'standard' => context.tr('Standard'),
      'chat' => context.tr('Chat only'),
      'read' => context.tr('View only'),
      _ => context.tr('Custom'),
    };

String presetHint(BuildContext context, String preset) => switch (preset) {
      'full' => context.tr('Everything, including plugins, MCP, hooks and files on this computer.'),
      'standard' => context.tr('Daily use: chat, Space, code, cowork, wiki. No admin settings.'),
      'chat' => context.tr('Only chat with its own agents. No other screens.'),
      'read' => context.tr('Look at everything everyday, change nothing.'),
      _ => '',
    };

const _areas = ['chat', 'space', 'code', 'cowork', 'wiki', 'auto', 'skills', 'usage'];
const _admin = ['plugins', 'mcp', 'hooks', 'llm', 'fs', 'runtime', 'auth'];

String _areaLabel(BuildContext context, String a) => switch (a) {
      'chat' => context.tr('Chat and sessions'),
      'space' => context.tr('Space: notes, calendar, apps'),
      'code' => context.tr('Code sessions'),
      'cowork' => context.tr('Cowork and kanban'),
      'wiki' => context.tr('Wiki and knowledge'),
      'auto' => context.tr('Automations'),
      'skills' => context.tr('Skills and patterns'),
      'usage' => context.tr('Usage'),
      _ => a,
    };

String _adminLabel(BuildContext context, String a) => switch (a) {
      'plugins' => context.tr('Plugins and marketplace'),
      'mcp' => context.tr('MCP servers'),
      'hooks' => context.tr('Hooks and rules'),
      'llm' => context.tr('Models and providers'),
      'fs' => context.tr('Files and browser on this computer'),
      'runtime' => context.tr('Runtimes and sandbox'),
      'auth' => context.tr('Access, channels and pairing'),
      _ => a,
    };

/// A level picker for a new pairing: four cards, standard first chosen.
class PresetPicker extends StatelessWidget {
  const PresetPicker({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        for (final p in ['standard', 'chat', 'read', 'full'])
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.s8),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppTokens.rMd),
              onTap: () => onChanged(p),
              child: Container(
                padding: const EdgeInsets.all(AppTokens.s12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppTokens.rMd),
                  border: Border.all(
                      color: value == p ? AppTokens.brand : c.borderStrong),
                ),
                child: Row(children: [
                  Icon(value == p ? Icons.radio_button_checked : Icons.radio_button_off,
                      size: 18, color: value == p ? AppTokens.brand : c.textMuted),
                  const SizedBox(width: AppTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Text(presetLabel(context, p),
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                          if (p == 'standard') ...[
                            const SizedBox(width: AppTokens.s8),
                            ScPill(context.tr('default'), tone: ScTone.accent),
                          ],
                        ]),
                        const SizedBox(height: 2),
                        Text(presetHint(context, p),
                            style: TextStyle(color: c.textMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}

/// The channel's level, its recent requests, and what its agent may do.
class ChannelPermissionsDialog extends ConsumerStatefulWidget {
  const ChannelPermissionsDialog({super.key, required this.channelId, required this.name});
  final int channelId;
  final String name;

  @override
  ConsumerState<ChannelPermissionsDialog> createState() => _ChannelPermissionsDialogState();
}

enum _Tab { permissions, activity, agent }

class _ChannelPermissionsDialogState extends ConsumerState<ChannelPermissionsDialog> {
  ChannelPolicyView? _view;
  List<Map<String, dynamic>> _activity = const [];
  bool _blockedOnly = false;
  _Tab _tab = _Tab.permissions;
  String? _error;
  bool _saving = false;

  String get _base => '/api/channels/${widget.channelId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = ref.read(apiClientProvider);
      final p = await api.get('$_base/policy');
      final a = await api.get('$_base/activity');
      if (!mounted) return;
      setState(() {
        _view = ChannelPolicyView.fromJson((p as Map).cast<String, dynamic>());
        _activity = ((a is Map ? a['items'] : null) as List? ?? const [])
            .whereType<Map>()
            .map((m) => m.cast<String, dynamic>())
            .toList();
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : '$e');
    }
  }

  Future<void> _send(Future<dynamic> Function() call) async {
    setState(() => _saving = true);
    try {
      final r = await call();
      if (!mounted) return;
      setState(() => _view = ChannelPolicyView.fromJson((r as Map).cast<String, dynamic>()));
      ref.invalidate(channelPoliciesProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e is ApiException ? e.message : '$e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _setPreset(String preset) =>
      _send(() => ref.read(apiClientProvider).put('$_base/policy', body: {'preset': preset}));

  /// Any hand edit makes the level custom.
  void _edit(void Function(Map<String, dynamic> p) change) {
    final p = Map<String, dynamic>.from(_view!.policy);
    p['areas'] = Map<String, dynamic>.from(_view!.areas);
    p['admin'] = _view!.admin.toList();
    change(p);
    p['preset'] = 'custom';
    p.remove('legacy');
    _send(() => ref.read(apiClientProvider).put('$_base/policy', body: {'policy': p}));
  }

  void _setAccess(String area, String level) => _edit((p) {
        final areas = p['areas'] as Map<String, dynamic>;
        if (level == 'none') {
          areas.remove(area);
        } else {
          areas[area] = level;
        }
      });

  Future<void> _grant(String scope) async {
    await _send(() => ref.read(apiClientProvider).post('$_base/grant', body: {'scope': scope}));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = _view;
    return Dialog(
      backgroundColor: c.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.shield_outlined, size: 20),
                const SizedBox(width: AppTokens.s8),
                Expanded(
                  child: Text(widget.name,
                      style: TextStyle(
                          color: c.textPrimary, fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                if (_saving)
                  const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                ScButton.icon(
                    icon: Icons.close,
                    tooltip: context.tr('Close'),
                    onPressed: () => Navigator.of(context).pop()),
              ]),
              const SizedBox(height: AppTokens.s12),
              ScSegmented<_Tab>(
                segments: [
                  ScSegment(_Tab.permissions, context.tr('Permissions')),
                  ScSegment(
                      _Tab.activity,
                      v != null && v.blocked > 0
                          ? context.trArgs('Activity ({n} blocked)', {'n': v.blocked})
                          : context.tr('Activity')),
                  ScSegment(_Tab.agent, context.tr('Agent')),
                ],
                value: _tab,
                onChanged: (t) {
                  setState(() => _tab = t);
                  if (t == _Tab.activity) _load();
                },
              ),
              const SizedBox(height: AppTokens.s16),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppTokens.danger))
              else if (v == null)
                const Center(child: CircularProgressIndicator())
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: switch (_tab) {
                      _Tab.permissions => _permissions(context, v),
                      _Tab.activity => _activityTab(context),
                      _Tab.agent => _agentTab(context, v),
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _permissions(BuildContext context, ChannelPolicyView v) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (v.legacy)
          _Notice(
            text: context.tr(
                'This device was paired before access levels existed and still has full access. Pick a level to limit it.'),
          ),
        Wrap(
          spacing: AppTokens.s8,
          runSpacing: AppTokens.s8,
          children: [
            for (final p in [...kPresets, 'custom'])
              ScFilterChip(
                label: presetLabel(context, p),
                selected: !v.legacy && v.preset == p,
                onTap: p == 'custom' ? () {} : () => _setPreset(p),
              ),
          ],
        ),
        if (presetHint(context, v.preset).isNotEmpty && !v.legacy) ...[
          const SizedBox(height: AppTokens.s8),
          Text(presetHint(context, v.preset), style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
        const SizedBox(height: AppTokens.s16),
        ScGroupCard(
          title: context.tr('Everyday areas'),
          children: [
            for (final a in _areas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppTokens.s4),
                child: Row(children: [
                  Expanded(
                      child: Text(_areaLabel(context, a),
                          style: TextStyle(color: c.textPrimary))),
                  ScSegmented<String>(
                    segments: [
                      ScSegment('none', context.tr('Off')),
                      ScSegment('read', context.tr('Read')),
                      ScSegment('write', context.tr('Read and write')),
                    ],
                    value: v.access(a),
                    onChanged: (level) => _setAccess(a, level),
                  ),
                ]),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.s12),
        ScGroupCard(
          title: context.tr('Chats'),
          children: [
            _switchRow(
              context,
              context.tr('See every chat'),
              context.tr(
                  'Web and desktop chats, other phones and earlier pairings, Telegram — read only on the phone. Off: only the chats this device started.'),
              v.policy['allChats'] as bool? ?? v.admin.contains('other'),
              (on) => _edit((p) => p['allChats'] = on),
            ),
            _switchRow(
              context,
              context.tr('Write into every chat'),
              context.tr(
                  'The phone may also send messages into those chats, such as a web or desktop session. Needs "See every chat" and write on chat.'),
              v.policy['writeAllChats'] as bool? ?? v.admin.contains('other'),
              (on) => _edit((p) {
                p['writeAllChats'] = on;
                if (on) p['allChats'] = true;
              }),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.s12),
        ScGroupCard(
          title: context.tr('Admin'),
          description: context.tr('Never included by write access. Only grant what this device needs.'),
          children: [
            for (final a in _admin)
              Row(children: [
                Expanded(
                    child: Text(_adminLabel(context, a),
                        style: TextStyle(color: c.textPrimary))),
                Switch(
                  value: v.admin.contains(a),
                  onChanged: (on) => _edit((p) {
                    final list = (p['admin'] as List).map((e) => '$e').toSet();
                    on ? list.add(a) : list.remove(a);
                    p['admin'] = list.toList();
                  }),
                ),
              ]),
          ],
        ),
      ],
    );
  }

  Widget _agentTab(BuildContext context, ChannelPolicyView v) {
    final c = context.colors;
    final cap = '${v.policy['autonomyCap'] ?? 'ask'}';
    return ScGroupCard(
      title: context.tr('Agent for this device'),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('Most it may run without asking'),
                style: TextStyle(color: c.textPrimary)),
            const SizedBox(height: AppTokens.s8),
            ScSegmented<String>(
              segments: [
                ScSegment('ask', context.tr('Ask')),
                ScSegment('auto', context.tr('Auto')),
                ScSegment('full', context.tr('Run everything')),
              ],
              value: cap,
              onChanged: (x) => _edit((p) => p['autonomyCap'] = x),
            ),
            const SizedBox(height: AppTokens.s4),
            Text(
                context.tr(
                    'Settings → Agent behavior still applies; this only lowers it for chats from this device.'),
                style: TextStyle(color: c.textMuted, fontSize: 12)),
          ],
        ),
        _switchRow(
          context,
          context.tr('Answer permission cards'),
          context.tr('The phone may approve tool calls and plans.'),
          v.policy['approveCards'] != false,
          (on) => _edit((p) => p['approveCards'] = on),
        ),
        _switchRow(
          context,
          context.tr('Show API keys'),
          context.tr('Off: keys reach the phone as ••••••. Control frames are not end-to-end encrypted.'),
          v.policy['secrets'] == true,
          (on) => _edit((p) => p['secrets'] = on),
        ),
      ],
    );
  }

  Widget _switchRow(BuildContext context, String title, String hint, bool value,
      ValueChanged<bool> onChanged) {
    final c = context.colors;
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: c.textPrimary)),
          Text(hint, style: TextStyle(color: c.textMuted, fontSize: 12)),
        ]),
      ),
      Switch(value: value, onChanged: onChanged),
    ]);
  }

  Widget _activityTab(BuildContext context) {
    final c = context.colors;
    final rows = _blockedOnly ? _activity.where((e) => e['allowed'] != true).toList() : _activity;
    final blocked = _activity.where((e) => e['allowed'] != true).length;
    final hidden = _activity.fold<int>(0, (s, e) => s + ((e['redacted'] as num?)?.toInt() ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: _Kpi(label: context.tr('Allowed'), value: '${_activity.length - blocked}')),
          const SizedBox(width: AppTokens.s8),
          Expanded(child: _Kpi(label: context.tr('Blocked'), value: '$blocked', tone: AppTokens.danger)),
          const SizedBox(width: AppTokens.s8),
          Expanded(child: _Kpi(label: context.tr('API keys hidden'), value: '$hidden')),
        ]),
        const SizedBox(height: AppTokens.s12),
        Row(children: [
          ScSegmented<bool>(
            segments: [
              ScSegment(false, context.tr('All')),
              ScSegment(true, context.tr('Blocked')),
            ],
            value: _blockedOnly,
            onChanged: (b) => setState(() => _blockedOnly = b),
          ),
          const Spacer(),
          ScButton.icon(icon: Icons.refresh, tooltip: context.tr('Refresh'), onPressed: _load),
        ]),
        const SizedBox(height: AppTokens.s8),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppTokens.s16),
            child: Text(context.tr('Nothing yet. Requests from this device since the daemon started show here.'),
                style: TextStyle(color: c.textMuted)),
          ),
        for (final e in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTokens.s4),
            child: Row(children: [
              SizedBox(
                width: 64,
                child: Text(_time('${e['at'] ?? ''}'),
                    style: TextStyle(color: c.textMuted, fontSize: 12)),
              ),
              SizedBox(
                width: 48,
                child: Text('${e['method'] ?? ''}',
                    style: scMono(size: 11, color: c.textMuted)),
              ),
              Expanded(
                child: Text('${e['path'] ?? ''}',
                    overflow: TextOverflow.ellipsis,
                    style: scMono(size: 12, color: c.textPrimary)),
              ),
              const SizedBox(width: AppTokens.s8),
              ScPill('${e['scope'] ?? ''}', mono: true),
              const SizedBox(width: AppTokens.s8),
              if (e['allowed'] == true)
                ScPill(
                    (e['redacted'] as num? ?? 0) > 0 ? context.tr('Key hidden') : context.tr('Allowed'),
                    tone: ScTone.ok)
              else if ('${e['scope']}' == 'chat:other')
                ScPill(context.tr('Blocked'), tone: ScTone.danger)
              else
                ScButton(
                  label: context.tr('Grant'),
                  size: ScButtonSize.sm,
                  onPressed: () => _grant('${e['scope']}'),
                ),
            ]),
          ),
      ],
    );
  }

  static String _time(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, this.tone});
  final String label;
  final String value;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppTokens.s12),
      decoration: BoxDecoration(
          color: c.surfaceAlt, borderRadius: BorderRadius.circular(AppTokens.rMd)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
        Text(value,
            style: TextStyle(
                color: tone ?? c.textPrimary, fontSize: 20, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.s12),
      padding: const EdgeInsets.all(AppTokens.s12),
      decoration: BoxDecoration(
        color: AppTokens.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTokens.rMd),
        border: Border.all(color: AppTokens.warning.withValues(alpha: 0.5)),
      ),
      child: Row(children: [
        const Icon(Icons.warning_amber_rounded, color: AppTokens.warning, size: 18),
        const SizedBox(width: AppTokens.s8),
        Expanded(child: Text(text, style: const TextStyle(color: AppTokens.warning))),
      ]),
    );
  }
}

/// Above the channel list: how many paired devices still have full access
/// because they were paired before levels existed.
class LegacyChannelsNotice extends ConsumerWidget {
  const LegacyChannelsNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(channelPoliciesProvider).valueOrNull?.values.where((v) => v.legacy).length ?? 0;
    if (n == 0) return const SizedBox.shrink();
    return _Notice(
      text: context.trArgs(
          '{n} paired device(s) still have full access because they were paired before access levels existed. Open Permissions on each to pick a level.',
          {'n': n}),
    );
  }
}

/// The level badge and Permissions button of one Connect channel row.
class ChannelLevelBadge extends ConsumerWidget {
  const ChannelLevelBadge({super.key, required this.channelId, required this.name});
  final int channelId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(channelPoliciesProvider).valueOrNull?[channelId];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (v != null)
        ScPill(
          v.legacy
              ? context.tr('Full access · no level chosen')
              : presetLabel(context, v.preset),
          tone: v.legacy ? ScTone.warning : ScTone.accent,
        ),
      if (v != null && v.blocked > 0) ...[
        const SizedBox(width: AppTokens.s4),
        ScPill(context.trArgs('{n} blocked', {'n': v.blocked}), tone: ScTone.danger),
      ],
      ScButton.icon(
        icon: Icons.shield_outlined,
        tooltip: context.tr('Permissions'),
        size: ScButtonSize.sm,
        onPressed: () async {
          await showDialog(
              context: context,
              builder: (_) => ChannelPermissionsDialog(channelId: channelId, name: name));
          ref.invalidate(channelPoliciesProvider);
        },
      ),
    ]);
  }
}
