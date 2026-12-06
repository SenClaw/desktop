import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n.dart';
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
import '../../widgets/section_scaffold.dart';
import '../../widgets/ui/ui.dart';
import 'datagen_api.dart';
import 'datagen_catalog.dart';
import 'datagen_import_dialog.dart';
import 'datagen_job_dialog.dart';

/// Datagen — the daemon's dataset-generation jobs (`/api/datagen/*`).
///
/// Same surface as the web page: start a job for any pipeline, watch it fill,
/// cancel it, read what it wrote, delete a dataset — and on "Source datasets",
/// install a dataset people wrote from the catalog or import one from a file,
/// a URL or Hugging Face, then use it as seeds or problems for a new job.
/// Polls only while a job is running, so an idle screen makes no requests.
class DatagenScreen extends ConsumerStatefulWidget {
  const DatagenScreen({super.key});

  @override
  ConsumerState<DatagenScreen> createState() => _DatagenScreenState();
}

class _DatagenScreenState extends ConsumerState<DatagenScreen> {
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _syncPolling(bool anyRunning) {
    if (anyRunning && _poll == null) {
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => ref.invalidate(datagenOverviewProvider));
    } else if (!anyRunning && _poll != null) {
      _poll!.cancel();
      _poll = null;
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _cancel(DatagenJob j) async {
    try {
      await ref.read(apiClientProvider).post('/api/datagen/jobs/${Uri.encodeComponent(j.jobId)}/cancel');
      ref.invalidate(datagenOverviewProvider);
    } catch (e) {
      _toast('$e');
    }
  }

  /// Datasets a new job can read from: finished ones.
  List<String> _readable() =>
      ref.read(datagenOverviewProvider).valueOrNull?.datasets.where((d) => !d.running && d.state != 'failed').map((d) => d.name).toList() ??
      const [];

  /// Open the new-job dialog for `pipeline`, fed from dataset `name`.
  Future<void> _useDataset(String name, String pipeline) async {
    if (await showDatagenJobDialog(context, pipeline: pipeline, from: name, datasets: _readable()) == true) {
      ref.invalidate(datagenOverviewProvider);
    }
  }

  void _openRecords(String name) => showDialog<void>(context: context, builder: (_) => _RecordsDialog(name: name));

  Future<void> _delete(DatagenJob d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Delete this dataset?')),
        content: Text(d.name),
        actions: [
          ScButton(label: ctx.tr('Cancel'), onPressed: () => Navigator.pop(ctx, false)),
          ScButton(
              label: ctx.tr('Delete'), variant: ScButtonVariant.danger, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).delete('/api/datagen/datasets/${Uri.encodeComponent(d.name)}');
      ref.invalidate(datagenOverviewProvider);
    } catch (e) {
      _toast('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(datagenOverviewProvider);
    final running = overview.valueOrNull?.jobs.any((j) => j.running) ?? false;
    // Start or stop the poll after this frame, never during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncPolling(running);
    });

    return SectionScaffold(
      title: context.tr('Datagen'),
      subtitle: context.tr('Datasets built in the background'),
      actions: [
        ScButton.icon(
          tooltip: context.tr('Refresh'),
          icon: Icons.refresh,
          onPressed: () => ref.invalidate(datagenOverviewProvider),
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton(
          icon: Icons.file_upload_outlined,
          label: context.tr('Import file / URL…'),
          onPressed: () async {
            if (await showDatagenImportDialog(context) == true) {
              ref.invalidate(datagenOverviewProvider);
            }
          },
        ),
        const SizedBox(width: AppTokens.s8),
        ScButton(
          icon: Icons.add,
          label: context.tr('New job'),
          variant: ScButtonVariant.primary,
          onPressed: () async {
            if (await showDatagenJobDialog(context, datasets: _readable()) == true) {
              ref.invalidate(datagenOverviewProvider);
            }
          },
        ),
      ],
      body: overview.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (o) => ListView(
          padding: const EdgeInsets.all(AppTokens.s24),
          children: [
            if (o.root.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.s12),
                child: SelectableText(o.root, style: scMono(size: 12, color: context.colors.textMuted)),
              ),
            if (o.jobs.isNotEmpty) ...[
              _Heading(context.trArgs('Jobs · {n}', {'n': o.jobs.length})),
              ...o.jobs.map((j) => _JobRow(
                    job: j,
                    trailing: j.running
                        ? ScButton(
                            label: context.tr('Cancel'),
                            tooltip: context.tr('Cancel'),
                            size: ScButtonSize.sm,
                            onPressed: () => _cancel(j),
                          )
                        : null,
                  )),
              const SizedBox(height: AppTokens.s16),
            ],
            _Heading(context.tr('Datasets')),
            if (o.datasets.isEmpty)
              ScEmpty(message: context.tr('No datasets yet'))
            else
              ...o.datasets.map((d) => _JobRow(
                    job: d,
                    trailing: Wrap(spacing: AppTokens.s6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if (!d.running && d.feedsSeeds)
                        ScButton(
                            size: ScButtonSize.sm,
                            onPressed: () => _useDataset(d.name, 'expand_seeds'),
                            label: context.tr('Use as seeds')),
                      if (!d.running && d.feedsProblems)
                        ScButton(
                            size: ScButtonSize.sm,
                            onPressed: () => _useDataset(d.name, 'reasoning_traces'),
                            label: context.tr('Use as problems')),
                      ScButton.icon(
                        tooltip: context.tr('View records'),
                        size: ScButtonSize.sm,
                        icon: Icons.visibility_outlined,
                        onPressed: () => _openRecords(d.name),
                      ),
                      ScButton.icon(
                        tooltip: context.tr('Delete'),
                        size: ScButtonSize.sm,
                        variant: ScButtonVariant.danger,
                        icon: Icons.delete_outline,
                        onPressed: () => _delete(d),
                      ),
                    ]),
                  )),
            const SizedBox(height: AppTokens.s16),
            _Heading(context.tr('Dataset catalog')),
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.s12),
              child: Text(
                context.tr('Datasets written and labelled by people, ready to use as seeds or to measure with. '
                    'Bundled ones install offline; the others download from Hugging Face when you install them.'),
                style: TextStyle(fontSize: 12.5, color: context.colors.textMuted),
              ),
            ),
            DatagenCatalog(
              entries: o.catalog,
              jobs: o.jobs,
              onView: _openRecords,
              onUseAsSeeds: (n) => _useDataset(n, 'expand_seeds'),
              onUseAsProblems: (n) => _useDataset(n, 'reasoning_traces'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: TextStyle(color: context.colors.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
      );
}

/// Name, pipeline, state, progress and the rejection reasons of one run.
class _JobRow extends StatelessWidget {
  const _JobRow({required this.job, this.trailing});
  final DatagenJob job;
  final Widget? trailing;

  static const _stateTone = {
    'running': ScTone.accent,
    'done': ScTone.ok,
    'failed': ScTone.danger,
    'interrupted': ScTone.warning,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final j = job;
    final tone = _stateTone[j.state] ?? ScTone.neutral;
    final detail = j.error ?? j.note;
    final muted = TextStyle(fontSize: 12, color: c.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.s8),
      child: ScCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(spacing: AppTokens.s8, runSpacing: AppTokens.s4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(j.name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
                    ScPill(context.tr(j.pipeline), mono: true),
                    ScPill(context.tr(j.state), tone: tone),
                    if (j.sourceLabel != null) ScPill(j.sourceLabel!, tone: ScTone.accent),
                    if (j.license != null) ScPill(j.license!),
                  ]),
                ),
                if (trailing != null) ...[const SizedBox(width: AppTokens.s8), trailing!],
              ],
            ),
            const SizedBox(height: 10),
            // An import's target is only a ceiling; its count is what it kept.
            ScProgress(
              value: j.progress,
              tone: tone == ScTone.neutral ? ScTone.accent : tone,
              trailing: j.pipeline == 'import' ? context.trArgs('{n} rows', {'n': j.accepted}) : '${j.accepted}/${j.target}',
            ),
            if (j.model != null && j.model!.isNotEmpty || j.maxLlmCalls > 0) ...[
              const SizedBox(height: AppTokens.s8),
              Wrap(spacing: AppTokens.s16, children: [
                if (j.model != null && j.model!.isNotEmpty) Text(j.model!, style: muted),
                if (j.maxLlmCalls > 0)
                  Text(context.trArgs('LLM calls: {n}/{max}', {'n': j.llmCalls, 'max': j.maxLlmCalls}),
                      style: scMono(size: 12, color: c.textMuted)),
              ]),
            ],
            if (j.rejectedText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppTokens.s4),
                child: Text(context.trArgs('Rejected: {r}', {'r': j.rejectedText}), style: muted),
              ),
            if (detail != null && detail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppTokens.s4),
                child: Text(detail, style: TextStyle(fontSize: 12, color: j.error != null ? c.danger : c.textSecondary)),
              ),
          ],
        ),
      ),
    );
  }
}

/// A page of a dataset's records, ten at a time, as pretty JSON.
class _RecordsDialog extends ConsumerStatefulWidget {
  const _RecordsDialog({required this.name});
  final String name;

  @override
  ConsumerState<_RecordsDialog> createState() => _RecordsDialogState();
}

class _RecordsDialogState extends ConsumerState<_RecordsDialog> {
  static const _pageSize = 10;
  int _offset = 0;
  int _total = 0;
  List<dynamic> _records = const [];
  String? _error;
  bool _loading = true;
  // Pages can come back out of order; only the latest request lands.
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int offset) async {
    final req = ++_req;
    setState(() => _loading = true);
    try {
      final body = await ref.read(apiClientProvider).get(
        '/api/datagen/datasets/${Uri.encodeComponent(widget.name)}/records',
        query: {'offset': offset, 'limit': _pageSize},
      );
      if (!mounted || req != _req) return;
      setState(() {
        _offset = offset;
        _records = (body is Map ? body['records'] as List? : null) ?? const [];
        _total = body is Map && body['total'] is num ? (body['total'] as num).toInt() : 0;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || req != _req) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const pretty = JsonEncoder.withIndent('  ');
    return AlertDialog(
      title: Text(widget.name),
      content: SizedBox(
        width: 720,
        height: 520,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!))
                : _records.isEmpty
                    ? Center(child: Text(context.tr('No records')))
                    : ListView.separated(
                        itemCount: _records.length,
                        separatorBuilder: (_, _) => const SizedBox(height: AppTokens.s8),
                        itemBuilder: (_, i) => ScLogView(text: pretty.convert(_records[i])),
                      ),
      ),
      actions: [
        Text(
          context.trArgs('{from}–{to} of {total}', {
            'from': _total == 0 ? 0 : _offset + 1,
            'to': _offset + _records.length,
            'total': _total,
          }),
          style: TextStyle(fontSize: 12, color: c.textMuted),
        ),
        ScButton.icon(
          tooltip: context.tr('Previous'),
          icon: Icons.chevron_left,
          onPressed: _offset > 0 ? () => _load((_offset - _pageSize).clamp(0, _offset)) : null,
        ),
        ScButton.icon(
          tooltip: context.tr('Next'),
          icon: Icons.chevron_right,
          onPressed: _offset + _records.length < _total ? () => _load(_offset + _pageSize) : null,
        ),
        ScButton(label: context.tr('Close'), onPressed: () => Navigator.pop(context)),
      ],
    );
  }
}
