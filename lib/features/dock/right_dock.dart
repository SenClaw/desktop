import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xterm/xterm.dart';
import '../../core/i18n/l10n.dart';
import '../../core/prefs.dart';
import '../../core/transport/connection.dart';
import 'package:file_picker/file_picker.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_markdown.dart';
import '../../widgets/embedded_web.dart';
import '../chat/groups_provider.dart';
import '../space/space_providers.dart';
import 'changes_tab.dart';
import 'dispatch_provider.dart';
import 'todo_group.dart';
import 'todos_provider.dart';
import '../browser/browser_tab.dart';

/// Whether the right dock is shown, and which tab is active.
final dockVisibleProvider = StateProvider<bool>((ref) => false);
final dockTabProvider = StateProvider<int>((ref) => 0); // 0=Activity 1=Browser

/// Index of the Terminal tab in [dockTabProvider].
const _terminalTab = 4;

/// Console ACTIVITY rendering mode: markdown (default) or raw mono text.
/// Sub-agent activity is markdown — headings, bullets, `code` — and reading it
/// as one unbroken monospace paragraph is what made the feed unusable.
/// Persisted, so the choice survives a restart.
final consoleMarkdownProvider = StateProvider<bool>((ref) =>
    ref.read(prefsHelperProvider).string('chat:consoleMarkdown', '1') == '1');

/// Persisted, drag-resizable dock width (web ResizeGrips).
final dockWidthProvider = StateProvider<double>((ref) {
  final s = ref.read(prefsHelperProvider).string('chat:dockWidth', '');
  return double.tryParse(s) ?? AppTokens.dockMinWidth;
});

/// The active dock tab, with the Terminal kept mounted behind it once opened:
/// closing its socket kills the shell and everything running in it, so leaving
/// the tab must not. Keyed by chat at the call site, so a chat's shell ends with
/// that chat, as before. ExcludeFocus keeps keystrokes out of a hidden terminal.
class DockTabBody extends StatefulWidget {
  const DockTabBody({
    super.key,
    required this.terminalActive,
    required this.terminal,
    required this.child,
  });
  final bool terminalActive;
  final Widget Function() terminal;

  /// Shown when the Terminal is not the active tab.
  final Widget child;

  @override
  State<DockTabBody> createState() => _DockTabBodyState();
}

class _DockTabBodyState extends State<DockTabBody> {
  late bool _terminalOpened = widget.terminalActive;

  @override
  void didUpdateWidget(DockTabBody old) {
    super.didUpdateWidget(old);
    _terminalOpened = _terminalOpened || widget.terminalActive;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_terminalOpened)
          ExcludeFocus(
            excluding: !widget.terminalActive,
            child: Visibility(
              visible: widget.terminalActive,
              maintainState: true,
              child: widget.terminal(),
            ),
          ),
        if (!widget.terminalActive) widget.child,
      ],
    );
  }
}

/// The right-hand dock: Agent Console (sub-agent dispatch activity) + Browser
/// and the other tabs. Ported from the React AppLayout right dock.
class RightDock extends ConsumerWidget {
  const RightDock({super.key, required this.jid});
  final String jid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final tab = ref.watch(dockTabProvider);
    // Allow dragging the dock out to 70% of the window (room for embedded apps),
    // but never below a usable minimum.
    final maxW = (MediaQuery.of(context).size.width * 0.7).clamp(320.0, 2400.0);
    final width = ref.watch(dockWidthProvider).clamp(260.0, maxW);
    final isWide = width >= maxW - 1;

    return Row(children: [
      // Left-edge resize grip (drag left = wider).
      MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragUpdate: (d) {
            final next = (ref.read(dockWidthProvider) - d.delta.dx)
                .clamp(260.0, maxW);
            ref.read(dockWidthProvider.notifier).state = next;
          },
          onHorizontalDragEnd: (_) {
            ref.read(prefsHelperProvider).setString('chat:dockWidth',
                ref.read(dockWidthProvider).toStringAsFixed(0));
          },
          child: Container(width: 5, color: Colors.transparent),
        ),
      ),
      Container(
      width: width,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(left: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          // Tab bar
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.s12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                // Six tabs no longer fit a narrow dock — scroll the tab strip
                // itself instead of the Spacer that used to sit after it, so
                // the header-row buttons stay pinned at the trailing edge.
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _Tab(label: context.tr('Activity'), active: tab == 0, onTap: () =>
                            ref.read(dockTabProvider.notifier).state = 0),
                        const SizedBox(width: AppTokens.s8),
                        // Files holds the changed-files view too (tab 5 is
                        // still where "open Changes" lands; it shows as Files).
                        _Tab(label: context.tr('Files'), active: tab == 2 || tab == 5, onTap: () =>
                            ref.read(dockTabProvider.notifier).state = 2),
                        const SizedBox(width: AppTokens.s8),
                        _Tab(label: context.tr('Terminal'), active: tab == 4, onTap: () =>
                            ref.read(dockTabProvider.notifier).state = 4),
                        const SizedBox(width: AppTokens.s8),
                        _Tab(label: context.tr('Browser'), active: tab == 1, onTap: () =>
                            ref.read(dockTabProvider.notifier).state = 1),
                        const SizedBox(width: AppTokens.s8),
                        _Tab(label: context.tr('Apps'), active: tab == 3, onTap: () =>
                            ref.read(dockTabProvider.notifier).state = 3),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip:
                      isWide ? context.tr('Shrink') : context.tr('Expand (70%)'),
                  icon: Icon(
                      isWide
                          ? Icons.close_fullscreen
                          : Icons.open_in_full,
                      size: 15),
                  onPressed: () {
                    final next = isWide ? AppTokens.dockMinWidth : maxW;
                    ref.read(dockWidthProvider.notifier).state = next;
                    ref.read(prefsHelperProvider).setString(
                        'chat:dockWidth', next.toStringAsFixed(0));
                  },
                ),
                IconButton(
                  tooltip: context.tr('Close'),
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () =>
                      ref.read(dockVisibleProvider.notifier).state = false,
                ),
              ],
            ),
          ),
          Expanded(
            child: DockTabBody(
              key: ValueKey(jid),
              terminalActive: tab == _terminalTab,
              terminal: () => _TerminalTab(jid: jid),
              child: switch (tab) {
                0 => const _ConsoleTab(),
                1 => BrowserTab(key: ValueKey(jid), jid: jid),
                3 => const _AppsDockTab(),
                _ => _FilesAndChanges(jid: jid, changes: tab == 5),
              },
            ),
          ),
        ],
      ),
      ),
    ]);
  }
}

/// The dock's Files tab: the workspace tree, or with "Changes" the files this
/// chat's agent changed. One tab, two views; tab index 5 is the Changes view.
class _FilesAndChanges extends ConsumerWidget {
  const _FilesAndChanges({required this.jid, required this.changes});
  final String jid;
  final bool changes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    // Count of recorded steps, known only once the Changes view has loaded
    // them (the provider is not started from the Files view).
    final cp = changes ? ref.watch(checkpointsProvider(jid)) : null;
    final changeCount = cp == null || cp.loading
        ? null
        : cp.items.where((i) => !i.isBaseline).length;
    Widget seg(String label, bool on, int tab, {int? count}) => InkWell(
          onTap: () => ref.read(dockTabProvider.notifier).state = tab,
          borderRadius: BorderRadius.circular(AppTokens.rSm),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.s12, vertical: AppTokens.s4),
            decoration: BoxDecoration(
              color: on ? c.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTokens.rSm),
            ),
            child: Text(
                count == null
                    ? context.tr(label)
                    : '${context.tr(label)} · $count',
                style: TextStyle(
                    color: on ? c.accent : c.textSecondary,
                    fontSize: 12,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s12, AppTokens.s8, AppTokens.s12, AppTokens.s4),
          child: Row(children: [
            seg('Files', !changes, 2),
            const SizedBox(width: AppTokens.s4),
            seg('Changes', changes, 5, count: changeCount),
          ]),
        ),
        Expanded(
          child: changes
              ? ChangesTab(key: ValueKey('changes-$jid'), jid: jid)
              : _FilesTab(jid: jid),
        ),
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.s12, vertical: AppTokens.s6),
        decoration: BoxDecoration(
          color: active ? c.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.rMd),
        ),
        child: Text(label,
            style: TextStyle(
              color: active ? c.accent : c.textMuted,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            )),
      ),
    );
  }
}

class _ConsoleTab extends ConsumerWidget {
  const _ConsoleTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final d = ref.watch(dispatchProvider);
    final todos = ref.watch(agentTodosProvider);
    final groups = ref.watch(groupsProvider);
    final markdown = ref.watch(consoleMarkdownProvider);
    // Chronological feed (oldest → newest), capped to the most recent 80.
    final shown = d.activity.length > 80
        ? d.activity.sublist(d.activity.length - 80)
        : d.activity;
    if (d.parents.isEmpty && d.activity.isEmpty && todos.isEmpty) {
      return Center(
        child: Text(context.tr('No sub-agent activity'),
            style: TextStyle(color: c.textMuted, fontSize: 12)),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(AppTokens.s12),
      children: [
        // Agent todos (TodoWrite) — web AgentTodoPanel.
        for (final entry in todos.entries) ...[
          TodoGroup(
            title: groups
                    .where((g) => g.jid == entry.key)
                    .map((g) => g.name)
                    .firstOrNull ??
                entry.key.split(':').last,
            todos: entry.value,
            onRemove: () =>
                ref.read(agentTodosProvider.notifier).remove(entry.key),
          ),
          const Divider(height: AppTokens.s24),
        ],
        for (final p in d.parents) ...[
          Row(children: [
            Expanded(
              child: Text(p.goal.isEmpty ? context.tr('Dispatch') : p.goal,
                  style: TextStyle(
                      color: c.textPrimary, fontWeight: FontWeight.w700)),
            ),
            InkWell(
              onTap: () => _confirmRemove(
                  context,
                  context.tr('Remove this DAG card?'),
                  () => ref
                      .read(dispatchProvider.notifier)
                      .removeParent(p.id)),
              borderRadius: BorderRadius.circular(AppTokens.rFull),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(Icons.close, size: 14, color: c.textMuted),
              ),
            ),
          ]),
          const SizedBox(height: AppTokens.s8),
          for (final t in p.tasks)
            _TaskRow(
              label: t.label,
              status: t.status,
              onDelete: () => _confirmRemove(
                  context,
                  context.trArgs('Remove task "{label}"?', {'label': t.label}),
                  () => ref
                      .read(dispatchProvider.notifier)
                      .removeTask(p.id, t.id)),
            ),
          const Divider(height: AppTokens.s24),
        ],
        if (d.activity.isNotEmpty) ...[
          Row(children: [
            Text(context.tr('ACTIVITY'),
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                )),
            const Spacer(),
            _DockIcon(
              icon: markdown ? Icons.notes_rounded : Icons.data_object_rounded,
              tooltip: markdown
                  ? context.tr('View as plain text')
                  : context.tr('View as markdown'),
              onTap: () {
                ref.read(consoleMarkdownProvider.notifier).state = !markdown;
                ref
                    .read(prefsHelperProvider)
                    .setString('chat:consoleMarkdown', markdown ? '0' : '1');
              },
            ),
            _DockIcon(
              icon: Icons.copy_all_rounded,
              tooltip: context.tr('Copy all activity'),
              onTap: () => _copyToClipboard(
                  context, shown.map((a) => a.text).join('\n\n')),
            ),
          ]),
          const SizedBox(height: AppTokens.s4),
          // Chronological feed (oldest → newest), capped to the most recent 80.
          for (final a in shown)
            _ActivityLine(text: a.text, markdown: markdown),
        ],
      ],
    );
  }
}

/// Small square icon button sized for the dock's header rows (the stock
/// `IconButton` reserves 48px and wraps the ACTIVITY row on a narrow dock).
class _DockIcon extends StatelessWidget {
  const _DockIcon(
      {required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.rSm),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.s4),
          child: Icon(icon, size: 14, color: context.colors.textMuted),
        ),
      ),
    );
  }
}

/// Copy [text] and confirm it — the button gives no other feedback, and a
/// silent copy is indistinguishable from a dead button.
Future<void> _copyToClipboard(BuildContext context, String text) async {
  if (text.trim().isEmpty) return;
  final copied = context.tr('Copied');
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger.showSnackBar(SnackBar(
      content: Text(copied), duration: const Duration(seconds: 1)));
}

/// One ACTIVITY entry: rendered markdown or raw mono text, with a copy button
/// that appears on hover. Raw mode uses `SelectableText` so a single line can
/// be part-selected; markdown mode keeps link taps working.
class _ActivityLine extends StatefulWidget {
  const _ActivityLine({required this.text, required this.markdown});
  final String text;
  final bool markdown;

  @override
  State<_ActivityLine> createState() => _ActivityLineState();
}

class _ActivityLineState extends State<_ActivityLine> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = TextStyle(
      color: c.textSecondary,
      fontSize: 12,
      fontFamily: widget.markdown ? null : AppTokens.fontMono,
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        // Markdown entries have no "• " prefix to separate them, so they get
        // more breathing room or a run of short entries reads as one block.
        padding: EdgeInsets.symmetric(vertical: widget.markdown ? 6 : 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: widget.markdown
                  ? AppMarkdown(widget.text, style: style)
                  : SelectableText('• ${widget.text}', style: style),
            ),
            // Space is reserved whether or not the button shows, so hovering
            // never reflows the line under the cursor.
            SizedBox(
              width: 22,
              child: AnimatedOpacity(
                opacity: _hover ? 1 : 0,
                duration: const Duration(milliseconds: 120),
                child: _DockIcon(
                  icon: Icons.copy_outlined,
                  tooltip: context.tr('Copy'),
                  onTap: () => _copyToClipboard(context, widget.text),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Confirm-then-run dialog for destructive Console actions (local removal).
Future<void> _confirmRemove(
    BuildContext context, String message, VoidCallback onConfirm) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dctx) => AlertDialog(
      backgroundColor: dctx.colors.surface,
      content: Text(message, style: TextStyle(color: dctx.colors.textPrimary)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(dctx.tr('Cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTokens.danger),
          onPressed: () => Navigator.pop(dctx, true),
          child: Text(dctx.tr('Remove')),
        ),
      ],
    ),
  );
  if (ok == true) onConfirm();
}

class _TaskRow extends StatelessWidget {
  const _TaskRow(
      {required this.label, required this.status, this.onDelete});
  final String label;
  final String status;
  final VoidCallback? onDelete;

  Color _color() => switch (status) {
        'done' => AppTokens.success,
        'error' || 'timeout' => AppTokens.danger,
        'processing' => AppTokens.warning,
        _ => AppTokens.brandAlt,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: _color(), shape: BoxShape.circle),
          ),
          const SizedBox(width: AppTokens.s8),
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textPrimary, fontSize: 14)),
          ),
          Text(status, style: TextStyle(color: c.textMuted, fontSize: 12)),
          if (onDelete != null)
            InkWell(
              onTap: onDelete,
              borderRadius: BorderRadius.circular(AppTokens.rFull),
              child: Padding(
                padding: const EdgeInsets.only(left: AppTokens.s6),
                child: Icon(Icons.delete_outline,
                    size: 14, color: c.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}


/// Files tab — browses the CURRENT chat session's workspace dir (the group's
/// `allowedWorkDirs`). Switching sessions re-roots the browser; chats without a
/// workspace show an empty state. Lists via /api/workspace/files and reads via
/// /api/workspace/file. The folder-picker can override the root for this view.
class _FilesTab extends ConsumerStatefulWidget {
  const _FilesTab({required this.jid});
  final String jid;
  @override
  ConsumerState<_FilesTab> createState() => _FilesTabState();
}

class _FilesTabState extends ConsumerState<_FilesTab> {
  String? _root;
  // The workspace root we started at — navigation can't go above this.
  String? _baseRoot;
  // User-picked override (folder-picker); cleared when the session changes.
  String? _manualRoot;
  // Last session jid + last reconciled base, to detect changes in build.
  String? _lastJid;
  String? _loadedBase;
  List<Map<String, dynamic>> _entries = const [];
  bool _loading = false;
  String? _openPath; // file currently being viewed
  String _content = '';
  bool _truncated = false;

  Future<void> _list(String path, {bool asBase = false}) async {
    setState(() {
      _loading = true;
      _openPath = null;
    });
    try {
      final r = await ref
          .read(apiClientProvider)
          .get('/api/workspace/files', query: {'path': path, 'depth': 1});
      final entries = ((r is Map ? r['entries'] : null) as List?)
              ?.whereType<Map>()
              .map((m) => m.cast<String, dynamic>())
              .toList() ??
          <Map<String, dynamic>>[];
      entries.sort((a, b) {
        final d = (b['is_dir'] == true ? 1 : 0) - (a['is_dir'] == true ? 1 : 0);
        return d != 0
            ? d
            : '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase());
      });
      if (mounted) {
        setState(() {
          _root = '${(r is Map ? r['root'] : null) ?? path}';
          // Anchor the boundary to the server-resolved root on a base load.
          if (asBase || _baseRoot == null) _baseRoot = _root;
          _entries = entries;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String path) async {
    setState(() => _loading = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .get('/api/workspace/file', query: {'path': path});
      if (mounted) {
        setState(() {
          _openPath = path;
          _content = '${(r is Map ? r['content'] : null) ?? ''}';
          _truncated = r is Map && r['truncated'] == true;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _openPath = path;
          _content = context.trArgs('Failed to read: {e}', {'e': e});
          _loading = false;
        });
      }
    }
  }

  String? get _parent {
    if (_root == null) return null;
    // Never navigate above the workspace root the tab was opened at.
    if (_baseRoot != null && _root == _baseRoot) return null;
    final i = _root!.lastIndexOf('/');
    final p = i > 0 ? _root!.substring(0, i) : null;
    // Guard against escaping the base root via a shorter path.
    if (p == null || (_baseRoot != null && !p.startsWith(_baseRoot!))) {
      return null;
    }
    return p;
  }

  Future<void> _pickRoot() async {
    final p = await FilePicker.platform.getDirectoryPath();
    if (p != null) {
      _manualRoot = p; // override the session dir for this view
      _loadedBase = p;
      _list(p, asBase: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Resolve this session's workspace dir; re-root when the session changes.
    final groups = ref.watch(groupsProvider);
    final match = groups.where((g) => g.jid == widget.jid);
    final sessionDir = match.isEmpty ? null : match.first.workDir;
    if (_lastJid != widget.jid) {
      _lastJid = widget.jid;
      _manualRoot = null; // a new session drops any manual override
    }
    final effective = _manualRoot ?? sessionDir;
    if (effective != _loadedBase) {
      _loadedBase = effective;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (effective == null) {
          setState(() {
            _root = null;
            _baseRoot = null;
            _entries = const [];
            _openPath = null;
          });
        } else {
          _list(effective, asBase: true);
        }
      });
    }
    if (_root == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.folder_off_outlined, size: 32, color: c.textMuted),
          const SizedBox(height: AppTokens.s8),
          Text(context.tr('No workspace for this chat'),
              style: TextStyle(color: c.textMuted, fontSize: 12)),
          const SizedBox(height: AppTokens.s8),
          OutlinedButton.icon(
            onPressed: _pickRoot,
            icon: const Icon(Icons.folder_open, size: 16),
            label: Text(context.tr('Open folder')),
          ),
        ]),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Path bar: workspace folder (mono, muted, cut from the left) plus
        // open-folder / reload.
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s12, AppTokens.s4, AppTokens.s4, AppTokens.s4),
          child: Row(children: [
            Icon(Icons.folder_outlined, size: 14, color: c.textMuted),
            const SizedBox(width: AppTokens.s6),
            Expanded(
              child: Tooltip(
                message: _root!,
                child: Text('\u200E$_root',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.left,
                    style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontFamily: AppTokens.fontMono)),
              ),
            ),
            IconButton(
              tooltip: context.tr('Open folder'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.drive_folder_upload_outlined, size: 16),
              onPressed: _pickRoot,
            ),
            IconButton(
              tooltip: context.tr('Reload'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.refresh, size: 16),
              onPressed: () => _list(_root!),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _openPath != null
                  ? _fileView(context)
                  : _listView(context),
        ),
      ],
    );
  }

  Widget _listView(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.s4),
      children: [
        if (_parent != null)
          _FileRow(
            icon: Icons.arrow_upward,
            iconColor: c.textMuted,
            name: '..',
            onTap: () => _list(_parent!),
          ),
        for (final e in _entries)
          _FileRow(
            icon: e['is_dir'] == true
                ? Icons.folder_outlined
                : _fileIcon('${e['name']}'),
            iconColor: e['is_dir'] == true
                ? c.accent
                : _fileTint(c, '${e['name']}'),
            name: '${e['name']}',
            isDir: e['is_dir'] == true,
            onTap: () => e['is_dir'] == true
                ? _list('${e['path']}')
                : _open('${e['path']}'),
          ),
      ],
    );
  }

  Widget _fileView(BuildContext context) {
    final c = context.colors;
    final name = _openPath!.split('/').last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTokens.s8, AppTokens.s4, AppTokens.s8, AppTokens.s4),
          child: Row(children: [
            IconButton(
              tooltip: context.tr('Back'),
              icon: const Icon(Icons.arrow_back, size: 16),
              onPressed: () => setState(() => _openPath = null),
            ),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppTokens.s12),
            child: SelectableText(
              _content.isEmpty ? context.tr('(empty file)') : _content,
              style: const TextStyle(
                  fontSize: 12, height: 1.4, fontFamily: AppTokens.fontMono),
            ),
          ),
        ),
        if (_truncated)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTokens.s8),
            color: AppTokens.warning.withValues(alpha: 0.12),
            child: Text(context.tr('Truncated to 512 KB'),
                style: TextStyle(color: c.textMuted, fontSize: 11)),
          ),
      ],
    );
  }
}

String _ext(String name) {
  final i = name.lastIndexOf('.');
  return i <= 0 ? '' : name.substring(i + 1).toLowerCase();
}

IconData _fileIcon(String name) => switch (_ext(name)) {
      'md' || 'txt' || 'rst' => Icons.description_outlined,
      'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'svg' =>
        Icons.image_outlined,
      'json' || 'yaml' || 'yml' || 'toml' || 'lock' =>
        Icons.data_object_outlined,
      _ => Icons.insert_drive_file_outlined,
    };

/// Tint by file kind: code, markup/docs, data, images; others stay muted.
Color _fileTint(AppColors c, String name) => switch (_ext(name)) {
      'dart' || 'rs' || 'ts' || 'tsx' || 'js' || 'jsx' || 'py' || 'go' ||
      'swift' || 'kt' || 'java' || 'c' || 'cc' || 'cpp' || 'h' || 'sh' =>
        AppTokens.brand,
      'md' || 'txt' || 'rst' || 'html' || 'css' => AppTokens.cyan,
      'json' || 'yaml' || 'yml' || 'toml' || 'lock' => AppTokens.warning,
      'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'svg' =>
        AppTokens.brandAlt,
      _ => c.textMuted,
    };

/// One 28px row of the Files tab: chevron for folders, kind-tinted icon, name.
class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.icon,
    required this.iconColor,
    required this.name,
    required this.onTap,
    this.isDir = false,
  });
  final IconData icon;
  final Color iconColor;
  final String name;
  final bool isDir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      hoverColor: c.surfaceAlt,
      child: SizedBox(
        height: 28,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.s8),
          child: Row(children: [
            SizedBox(
              width: 16,
              child: isDir
                  ? Icon(Icons.chevron_right, size: 16, color: c.textMuted)
                  : null,
            ),
            Icon(icon, size: 15, color: iconColor),
            const SizedBox(width: AppTokens.s8),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textPrimary, fontSize: 12.5)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Apps tab — a compact launcher for Space Apps that opens the selected app
/// INSIDE the dock. State is shared with the main Apps screen via
/// [runningAppsProvider], so opening here marks the app running there too (and
/// vice-versa). A `dock-` instanceKey keeps this webview separate from the
/// main surface's so the same app can render in both without clobbering.
class _AppsDockTab extends ConsumerWidget {
  const _AppsDockTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final appsAsync = ref.watch(spaceAppsProvider);
    final running = ref.watch(runningAppsProvider);
    final theme =
        Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';
    return appsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
          child: Text('$e', style: TextStyle(color: c.textMuted, fontSize: 12))),
      data: (apps) {
        final matches = apps.where((a) => a.id == running.activeId);
        final active = matches.isEmpty ? null : matches.first;
        if (active != null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppTokens.s8, AppTokens.s4, AppTokens.s4, AppTokens.s4),
                child: Row(children: [
                  IconButton(
                    tooltip: context.tr('All apps'),
                    icon: const Icon(Icons.grid_view, size: 16),
                    onPressed: () =>
                        ref.read(runningAppsProvider.notifier).background(),
                  ),
                  Expanded(
                    child: Text('${active.icon}  ${active.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: context.tr('Close app'),
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () =>
                        ref.read(runningAppsProvider.notifier).close(active.id),
                  ),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: embeddedWebView(active.url,
                    title: active.name,
                    theme: theme,
                    instanceKey: 'dock-${active.id}'),
              ),
            ],
          );
        }
        if (apps.isEmpty) {
          return Center(
              child: Text(context.tr('No apps installed'),
                  style: TextStyle(color: c.textMuted, fontSize: 12)));
        }
        return ListView(
          padding: const EdgeInsets.all(AppTokens.s8),
          children: [
            for (final a in apps)
              _AppRow(
                app: a,
                running: running.isRunning(a.id),
                onOpen: () => ref.read(runningAppsProvider.notifier).open(a),
              ),
          ],
        );
      },
    );
  }
}

/// Terminal tab — an interactive shell (PTY over WebSocket) rooted at the
/// current chat session's workspace dir (falls back to $HOME server-side).
/// Keyed by jid in the parent so switching sessions starts a fresh shell.
class _TerminalTab extends ConsumerStatefulWidget {
  const _TerminalTab({required this.jid});
  final String jid;
  @override
  ConsumerState<_TerminalTab> createState() => _TerminalTabState();
}

class _TerminalTabState extends ConsumerState<_TerminalTab> {
  late final Terminal _terminal;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _terminal = Terminal(maxLines: 10000);
    _connect();
  }

  void _connect() {
    final cfg = ref.read(appConfigProvider);
    final wsBase = cfg.httpBase.replaceFirst('http', 'ws');
    final groups = ref.read(groupsProvider);
    final match = groups.where((g) => g.jid == widget.jid);
    final cwd = match.isEmpty ? null : match.first.workDir;
    // API token as query param: this is a WS upgrade, so no header slot, and
    // a LAN-exposed daemon gates /api/ws/terminal like any other /api route.
    final tok = cfg.apiToken;
    final query = <String>[
      if (cwd != null) 'cwd=${Uri.encodeComponent(cwd)}',
      if (tok != null && tok.isNotEmpty) 'token=${Uri.encodeComponent(tok)}',
    ].join('&');
    final uri = Uri.parse('$wsBase/api/ws/terminal${query.isEmpty ? '' : '?$query'}');
    try {
      final ch = WebSocketChannel.connect(uri);
      _channel = ch;
      // Keystrokes → PTY (binary so the server never confuses them with the
      // JSON resize control); resize → JSON text frame.
      _terminal.onOutput = (data) => ch.sink.add(utf8.encode(data));
      _terminal.onResize = (w, h, pw, ph) =>
          ch.sink.add(jsonEncode({'type': 'resize', 'cols': w, 'rows': h}));
      _sub = ch.stream.listen(
        (event) {
          if (event is String) {
            _terminal.write(event);
          } else if (event is List<int>) {
            _terminal.write(utf8.decode(event, allowMalformed: true));
          }
        },
        onDone: () {
          if (!_disposed) _terminal.write('\r\n\x1b[90m[session ended]\x1b[0m\r\n');
        },
        onError: (_) {},
      );
    } catch (e) {
      _terminal.write('Failed to connect: $e\r\n');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _channel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final match = ref.watch(groupsProvider).where((g) => g.jid == widget.jid);
    final cwd = match.isEmpty ? null : match.first.workDir;
    final folder = cwd == null || cwd.isEmpty
        ? null
        : cwd.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).lastOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.s12, vertical: AppTokens.s8),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border))),
          child: Row(children: [
            Flexible(
              child: Container(
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(AppTokens.rFull),
                ),
                child: Text(
                  folder == null
                      ? context.tr('Shell')
                      : '${context.tr('Shell')} · $folder',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: c.accent,
                      fontSize: 11,
                      fontFamily: AppTokens.fontMono),
                ),
              ),
            ),
            const Spacer(),
            OutlinedButton(
              onPressed: () => _terminal.write('\x1b[2J\x1b[3J\x1b[H'),
              style: OutlinedButton.styleFrom(
                textStyle: const TextStyle(fontSize: 12),
                minimumSize: const Size(0, 26),
                padding: const EdgeInsets.symmetric(horizontal: 9),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(context.tr('Clear')),
            ),
          ]),
        ),
        Expanded(
          child: ColoredBox(
            color: const Color(0xFF0A0A17),
            child: TerminalView(
              _terminal,
              padding: const EdgeInsets.all(AppTokens.s8),
            ),
          ),
        ),
      ],
    );
  }
}

/// One Space App in the dock launcher: letter icon, name, status pill and
/// an Open (running) or Run (stopped) button, both of which open the app.
class _AppRow extends StatelessWidget {
  const _AppRow(
      {required this.app, required this.running, required this.onOpen});
  final SpaceApp app;
  final bool running;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = app.name;
    final letter = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final pill = running ? AppTokens.success : c.textMuted;
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.rMd),
      onTap: onOpen,
      child: SizedBox(
        height: 30,
        child: Row(children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(AppTokens.rMd),
            ),
            child: Text(letter,
                style: TextStyle(
                    color: c.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: AppTokens.s8),
          Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textPrimary, fontSize: 13)),
          ),
          Container(
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: pill.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppTokens.rFull),
            ),
            child: Text(
                running ? context.tr('Running') : context.tr('Stopped'),
                style: TextStyle(color: pill, fontSize: 11)),
          ),
          const SizedBox(width: AppTokens.s8),
          OutlinedButton(
            onPressed: onOpen,
            style: OutlinedButton.styleFrom(
              textStyle: const TextStyle(fontSize: 12),
              minimumSize: const Size(0, 26),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(running ? context.tr('Open') : context.tr('Run')),
          ),
        ]),
      ),
    );
  }
}
