import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/l10n.dart';
import '../../core/transport/api_client.dart';
import '../../core/transport/connection.dart';
import '../../theme/tokens.dart';
import '../../widgets/ui/ui.dart';
import 'datagen_api.dart';

/// The dataset catalog (`GET /api/datagen/catalog`) as cards: datasets people
/// wrote, installed with one tap as an `import` job. A bundled entry installs
/// from the daemon binary with no network; a Hugging Face preset downloads
/// its pinned split. An entry whose terms need a decision (share-alike,
/// evaluation only) shows its notice and installs only after the person
/// agrees — the daemon refuses it without `acceptLicense`. Same cards as the
/// web page's "Source datasets" tab.
class DatagenCatalog extends ConsumerWidget {
  const DatagenCatalog({
    super.key,
    required this.entries,
    required this.jobs,
    required this.onView,
    required this.onUseAsSeeds,
    required this.onUseAsProblems,
  });

  final List<DatagenCatalogEntry> entries;
  final List<DatagenJob> jobs;
  final void Function(String dataset) onView;
  final void Function(String dataset) onUseAsSeeds;
  final void Function(String dataset) onUseAsProblems;

  Future<void> _install(BuildContext context, WidgetRef ref, DatagenCatalogEntry e) async {
    if (e.needsConsent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.trArgs('Install {title}?', {'title': e.title})),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${e.license} · ${e.attribution}', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (e.notice != null) ...[const SizedBox(height: AppTokens.s8), Text(e.notice!)],
              ],
            ),
          ),
          actions: [
            ScButton(label: ctx.tr('Cancel'), onPressed: () => Navigator.pop(ctx, false)),
            ScButton(
                label: ctx.tr('I agree, install'),
                variant: ScButtonVariant.primary,
                onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await ref
          .read(apiClientProvider)
          .post(
            '/api/datagen/jobs',
            body: {
              'pipeline': 'import',
              'source': {'catalog': e.id},
              if (e.needsConsent) 'acceptLicense': true,
            },
          );
      ref.invalidate(datagenOverviewProvider);
    } catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err is ApiException ? err.message : '$err')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty) {
      return ScEmpty(message: context.tr('The catalog is empty'));
    }
    return LayoutBuilder(
      builder: (context, box) {
        // Four cards a row on a wide window, down to one on a narrow one.
        final cols = box.maxWidth >= 1100 ? 4 : (box.maxWidth >= 800 ? 3 : (box.maxWidth >= 520 ? 2 : 1));
        final width = (box.maxWidth - (cols - 1) * AppTokens.s12) / cols;
        return Wrap(
          spacing: AppTokens.s12,
          runSpacing: AppTokens.s12,
          children: [
            for (final e in entries)
              SizedBox(
                width: width,
                child: _CatalogCard(
                  entry: e,
                  // The name until the job has read its source and said where it came from.
                  running: jobs
                      .where((j) => j.running && j.pipeline == 'import' && (j.catalogId ?? j.name) == e.id)
                      .firstOrNull,
                  onInstall: () => _install(context, ref, e),
                  onView: onView,
                  onUseAsSeeds: onUseAsSeeds,
                  onUseAsProblems: onUseAsProblems,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.entry,
    required this.running,
    required this.onInstall,
    required this.onView,
    required this.onUseAsSeeds,
    required this.onUseAsProblems,
  });

  final DatagenCatalogEntry entry;
  final DatagenJob? running;
  final VoidCallback onInstall;
  final void Function(String) onView;
  final void Function(String) onUseAsSeeds;
  final void Function(String) onUseAsProblems;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = entry;
    final small = TextStyle(fontSize: 12, color: c.textMuted);
    final installed = running == null && e.installed && e.dataset != null;
    return ScCard(
      padding: const EdgeInsets.all(AppTokens.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.textPrimary)),
              ),
              if (installed)
                ScPill(context.tr('Installed'), tone: ScTone.ok)
              else if (running == null)
                ScButton(
                  size: ScButtonSize.sm,
                  onPressed: onInstall,
                  icon: e.bundled ? Icons.bolt : Icons.cloud_download_outlined,
                  label: e.bundled ? context.tr('Install now') : context.tr('Download'),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          Wrap(
            spacing: AppTokens.s4,
            runSpacing: AppTokens.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ScPill(context.tr(e.kind)),
              ScPill(e.lang),
              ScPill(context.trArgs('{n} rows', {'n': e.rows}), mono: true),
              ScPill(e.bundled ? context.tr('Bundled') : (e.fromUrl ? 'URL' : 'Hugging Face'),
                  tone: e.bundled ? ScTone.ok : ScTone.accent),
              if (e.kit != null) ScPill('Kit · ${e.kit}', tone: ScTone.purple),
              if (e.flags.contains('shareAlike')) const ScPill('BY-SA', tone: ScTone.warning),
              if (e.flags.contains('noTraining')) ScPill(context.tr('Eval only'), tone: ScTone.warning),
              if (e.flags.contains('nonCommercial')) const ScPill('NC', tone: ScTone.danger),
              if (e.flags.contains('researchOnly')) ScPill(context.tr('Research only'), tone: ScTone.danger),
            ],
          ),
          const SizedBox(height: AppTokens.s8),
          Text(e.description, style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
          const SizedBox(height: AppTokens.s6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppTokens.s8,
            children: [
              Text('${e.license} · ${e.attribution}', style: small),
              if (e.homepage != null)
                InkWell(
                  onTap: () => launchUrl(Uri.parse(e.homepage!), mode: LaunchMode.externalApplication),
                  child: Text(context.tr('Source'), style: TextStyle(fontSize: 12, color: c.accent)),
                ),
            ],
          ),
          if (e.notice != null)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.s4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 14, color: c.warning),
                  const SizedBox(width: AppTokens.s4),
                  Expanded(
                    child: Text(e.notice!, style: TextStyle(fontSize: 12, color: c.warning)),
                  ),
                ],
              ),
            ),
          if (running != null)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.s8),
              child: ScProgress(
                  value: running!.progress, trailing: context.trArgs('{n} rows', {'n': running!.accepted})),
            )
          else if (installed)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.s8),
              child: Wrap(
                spacing: AppTokens.s6,
                runSpacing: AppTokens.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ScButton.icon(
                    tooltip: context.tr('View records'),
                    size: ScButtonSize.sm,
                    icon: Icons.visibility_outlined,
                    onPressed: () => onView(e.dataset!),
                  ),
                  if (e.kind == 'labeled_text')
                    ScButton(
                        size: ScButtonSize.sm,
                        onPressed: () => onUseAsSeeds(e.dataset!),
                        label: context.tr('Use as seeds')),
                  if (e.kind == 'problem_answer')
                    ScButton(
                        size: ScButtonSize.sm,
                        onPressed: () => onUseAsProblems(e.dataset!),
                        label: context.tr('Use as problems')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
