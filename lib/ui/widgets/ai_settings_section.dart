import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../ai/ai_service.dart';
import '../../ai/model_manager.dart';
import '../../ai/model_spec.dart';
import '../../l10n/app_localizations.dart';
import '../services.dart';
import '../theme.dart';

/// The download size of [spec] as shown to the user: decimal megabytes,
/// rounded up to the next ten.
int modelSizeMegabytes(ModelSpec spec) {
  final bytes = spec.files.fold(0, (sum, file) => sum + file.size);
  return (bytes / 10000000).ceil() * 10;
}

/// Settings → Smart search and tags: the switch, the status of the model and
/// the index, and the way to the personal tags.
class AiSettingsSection extends ConsumerStatefulWidget {
  const AiSettingsSection({super.key});

  @override
  ConsumerState<AiSettingsSection> createState() => _AiSettingsSectionState();
}

class _AiSettingsSectionState extends ConsumerState<AiSettingsSection> {
  AiService get _ai => ref.read(aiServiceProvider);

  /// Explains the feature, then turns it on if the user agrees.
  Future<void> _turnOn() async {
    final ai = _ai;
    final size = modelSizeMegabytes(
      ref.read(appServicesProvider).modelManager.spec,
    );
    final wifiOnly = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ExplanationSheet(size: size, wifiOnly: ai.wifiOnly),
    );
    if (wifiOnly == null || !mounted) return;
    // Not awaited: it lasts as long as the download; the status follows it.
    unawaited(ai.enable(wifiOnly: wifiOnly));
  }

  Future<void> _deleteModel() async {
    final ai = _ai;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l.deleteModelTitle),
          content: Text(l.deleteModelBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.delete),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    await ai.disable(deleteModel: true);
    // The files are gone only now: hide the button.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final status = ref.watch(aiStatusProvider).value ?? _ai.current;
    final on = status.phase != AiPhase.off;
    // Turned off, the model may still take up space.
    final canDelete =
        on || ref.read(appServicesProvider).modelManager.modelDir.existsSync();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('smart-search-switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.smartSearch),
          subtitle: Text(l.smartSearchSubtitle),
          value: on,
          onChanged: (v) =>
              v ? _turnOn() : unawaited(_ai.disable(deleteModel: false)),
        ),
        if (on) _Status(status: status, onDownload: _turnOn),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.label_outline),
          title: Text(l.myTags),
          subtitle: Text(l.myTagsSubtitle),
          onTap: () => context.push('/settings/tags'),
        ),
        if (canDelete)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline),
            title: Text(l.deleteModel),
            onTap: _deleteModel,
          ),
      ],
    );
  }
}

/// One line saying what smart search is doing, with its action if any.
class _Status extends ConsumerWidget {
  const _Status({required this.status, required this.onDownload});

  final AiStatus status;
  final VoidCallback onDownload;

  String _text(AppLocalizations l) {
    final AiStatus(:phase, :indexed, :total, :downloadProgress) = status;
    return switch (phase) {
      AiPhase.off => '',
      AiPhase.needsDownload => l.aiNeedsDownload,
      AiPhase.downloading =>
        downloadProgress == null
            ? l.aiVerifying
            : l.aiDownloading((downloadProgress * 100).floor()),
      AiPhase.indexing =>
        total == 0 ? l.aiStarting : l.aiIndexing(indexed, total),
      AiPhase.paused => total == 0 ? l.aiPaused : l.aiPausedAt(indexed, total),
      AiPhase.ready => l.aiReady,
      AiPhase.error => switch (status.errorKind) {
        ModelError.noWifi => l.aiErrorNoWifi,
        ModelError.network => l.aiErrorNetwork,
        ModelError.corrupt => l.aiErrorCorrupt,
        ModelError.storage => l.aiErrorStorage,
        AiError.model => l.aiErrorModel,
        _ => l.errorGeneric,
      },
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ai = ref.read(aiServiceProvider);
    final (String, VoidCallback)? action = switch (status.phase) {
      AiPhase.needsDownload => (l.aiDownload, onDownload),
      AiPhase.indexing => (l.aiPause, ai.pauseIndexing),
      AiPhase.paused => (l.aiResume, ai.resumeIndexing),
      AiPhase.error => (l.retry, () => unawaited(ai.retry())),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _text(l),
          key: const ValueKey('ai-status'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: status.phase == AiPhase.error
                ? theme.colorScheme.error
                : NikkiColors.textDim,
          ),
        ),
        if (status.phase == AiPhase.downloading) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: status.downloadProgress,
            semanticsLabel: _text(l),
          ),
        ],
        if (action != null) ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: action.$2, child: Text(action.$1)),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

/// What smart search does and costs. Pops the Wi-Fi-only choice, or null.
class _ExplanationSheet extends StatefulWidget {
  const _ExplanationSheet({required this.size, required this.wifiOnly});

  final int size;
  final bool wifiOnly;

  @override
  State<_ExplanationSheet> createState() => _ExplanationSheetState();
}

class _ExplanationSheetState extends State<_ExplanationSheet> {
  late bool _wifiOnly = widget.wifiOnly;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.sectionSmartSearch,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(l.smartSearchExplanation),
            const SizedBox(height: 8),
            Text(l.smartSearchDownloadSize(widget.size)),
            const SizedBox(height: 8),
            Text(l.smartSearchPrivacy),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.downloadWifiOnly),
              value: _wifiOnly,
              onChanged: (v) => setState(() => _wifiOnly = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_wifiOnly),
              child: Text(l.turnOn),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l.cancel),
            ),
          ],
        ),
      ),
    );
  }
}
