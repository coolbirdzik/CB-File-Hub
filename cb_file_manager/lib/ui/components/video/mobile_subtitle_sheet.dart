import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../config/translation_helper.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../services/media/local_subtitle_session.dart';
import '../../../services/media/mobile_translation_packs.dart';
import '../../../services/media/subtitle_batch/subtitle_batch_job_runner.dart';
import '../../../services/media/subtitle_batch/subtitle_batch_models.dart';
import '../../../services/media/subtitle_preferences.dart';
import '../../../services/media/subtitle_services.dart';
import 'subtitle_download_progress.dart';
import 'subtitle_srt_export.dart';
import 'mobile_translation_pack_controls.dart';

Future<void> showMobileSubtitles(
  BuildContext context, {
  LocalSubtitleSession? session,
  List<String> files = const [],
}) async {
  final services = await SubtitleServices.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        MobileSubtitleSheet(services: services, session: session, files: files),
  );
}

/// Load only when Settings expands this section.
class MobileSubtitleSettings extends StatefulWidget {
  const MobileSubtitleSettings({super.key});

  @override
  State<MobileSubtitleSettings> createState() => _MobileSubtitleSettingsState();
}

class _MobileSubtitleSettingsState extends State<MobileSubtitleSettings> {
  late Future<SubtitleServices> _services = SubtitleServices.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<SubtitleServices>(
    future: _services,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton(
          onPressed: () => setState(() => _services = SubtitleServices.load()),
          child: Text(context.tr.retry),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(),
        );
      }
      return MobileSubtitleSheet.embedded(services: snapshot.requireData);
    },
  );
}

/// Keep the player mounted while configuring it. A foreground batch owns
/// just one headless player at a time and stops when its sheet closes.
class MobileSubtitleSheet extends StatefulWidget {
  final SubtitleServices services;
  final LocalSubtitleSession? session;
  final List<String> files;
  final bool _embedded;

  const MobileSubtitleSheet({
    super.key,
    required this.services,
    this.session,
    this.files = const [],
  }) : _embedded = false;

  const MobileSubtitleSheet.embedded({super.key, required this.services})
    : _embedded = true,
      session = null,
      files = const [];

  @override
  State<MobileSubtitleSheet> createState() => _MobileSubtitleSheetState();
}

class _MobileSubtitleSheetState extends State<MobileSubtitleSheet> {
  SubtitlePreferences get prefs => widget.services.preferences;
  final _packs = MobileTranslationPacks.instance;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) _packs.refresh();
  }

  SubtitleBatchAbort? _abort;
  final _results = <String, String>{};
  double _progress = 0;
  String? _error;
  bool _saveFiles = true;

  @override
  void dispose() {
    _abort?.abort('Closed');
    super.dispose();
  }

  Future<void> _run() async {
    final l = context.tr;
    final abort = SubtitleBatchAbort();
    final runner = SubtitleBatchJobRunner();
    final settings = SubtitleBatchSettings(
      speechModel: prefs.speechModel,
      sourceLanguage: prefs.resolvedSourceLanguage,
      translationModel: prefs.translationModel,
      targetLanguage: prefs.resolvedTarget,
      bilingual: prefs.bilingual,
      outputMode: _saveFiles
          ? SubtitleFileMode.subsFolder
          : SubtitleFileMode.appOnly,
    );
    setState(() {
      _results.clear();
      _error = null;
      _progress = 0;
      _abort = abort;
    });
    try {
      for (final (index, path) in widget.files.indexed) {
        if (!mounted || abort.aborted) return;
        final now = DateTime.now();
        final job = SubtitleBatchJob(
          id: index,
          path: path,
          ruleName: '',
          settings: settings,
          status: SubtitleBatchStatus.running,
          createdAt: now,
          updatedAt: now,
        );
        final outcome = await runner.run(
          job,
          abort: abort,
          onProgress: (value) {
            if (mounted && !abort.aborted) {
              setState(() => _progress = (index + value) / widget.files.length);
            }
          },
        );
        if (!mounted || abort.aborted) return;
        setState(() {
          _progress = (index + 1) / widget.files.length;
          _results[path] = switch (outcome.kind) {
            SubtitleBatchOutcomeKind.done =>
              outcome.outputPath ?? outcome.message ?? l.aiSubtitleCacheSaved,
            SubtitleBatchOutcomeKind.skipped => l.subtitleQueueStatusSkipped,
            SubtitleBatchOutcomeKind.blocked =>
              outcome.missingModel ?? l.aiSubtitleMissing,
            _ => outcome.message ?? l.aiSubtitleFailed,
          };
        });
        if (outcome.kind == SubtitleBatchOutcomeKind.blocked) break;
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _abort = null);
    }
  }

  Future<void> _remove(String id, String name) async {
    final l = context.tr;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(name),
        content: Text(l.laRemoveModelConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.uninstallModel),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.services.models.uninstallModel(id);
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = '${l.aiModelRemoveFailed} $e');
    }
  }

  Widget _group(List<Widget> rows) {
    final colors = context.cbColors;
    return Material(
      color: colors.fillSubtle,
      borderRadius: CbRadii.lgAll,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: colors.strokeSubtle,
              ),
            row,
          ],
        ],
      ),
    );
  }

  Widget _model(String id, bool installed) {
    final l = context.tr;
    final colors = context.cbColors;
    final entry = widget.services.models.catalogEntryFor(id)!;
    final downloads = widget.services.downloads;
    final active = downloads[id];
    final size = ((entry.sizeBytes ?? 0) / 1048576).toStringAsFixed(0);
    final busy = active != null && !active.failed;
    final total = entry.sizeBytes ?? 0;
    final progress = busy
        ? active.progress ??
              (total > 0
                  ? (active.downloadedBytes / total).clamp(0.0, 1.0)
                  : null)
        : null;
    final selected =
        id == prefs.speechModel || id == prefs.selectedTranslationModel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!selected)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                entry.displayName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 8,
            children: [
              if (busy)
                SubtitleDownloadProgress(
                  key: ValueKey('model-progress-$id'),
                  fraction: progress,
                  detail: '$size MiB · ${active.speedLabel}',
                )
              else
                Text(
                  [
                    if (installed) l.localModelInstalledBadge,
                    '$size MiB',
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
              if (installed)
                IconButton(
                  tooltip: l.uninstallModel,
                  icon: Icon(
                    PhosphorIconsLight.trash,
                    size: 20,
                    color: colors.iconSubtle,
                  ),
                  onPressed: () => _remove(id, entry.displayName),
                )
              else
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: Theme.of(context).colorScheme.primary,
                  ),
                  onPressed: busy
                      ? () => downloads.cancel(id)
                      : () => downloads.start(entry),
                  icon: Icon(
                    busy
                        ? PhosphorIconsLight.x
                        : PhosphorIconsLight.downloadSimple,
                    size: 18,
                  ),
                  label: Text(
                    busy
                        ? l.cancel
                        : active == null
                        ? l.download
                        : l.retry,
                  ),
                ),
            ],
          ),
          if (busy) LinearProgressIndicator(value: progress),
          if (active?.error case final message?)
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }

  Widget _choice(
    IconData icon,
    String label,
    String current,
    Map<String, String> choices,
    ValueChanged<String> select, {
    Map<String, String> details = const {},
  }) {
    final colors = context.cbColors;
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: current,
        isExpanded: true,
        itemHeight: null,
        borderRadius: CbRadii.lgAll,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        icon: Icon(
          PhosphorIconsLight.caretDown,
          size: 18,
          color: colors.iconSubtle,
        ),
        selectedItemBuilder: (context) => [
          for (final entry in choices.entries)
            if (entry.key != current)
              const SizedBox.shrink()
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Row(
                  children: [
                    Icon(icon, size: 22, color: colors.icon),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            entry.value,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
        ],
        items: [
          for (final entry in choices.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text([entry.value, ?details[entry.key]].join(' · ')),
            ),
        ],
        onChanged: (value) {
          if (value != null) select(value);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.tr;
    final session = widget.session;
    final batch = widget.files.isNotEmpty;
    final embedded = widget._embedded;
    final services = widget.services;
    final content = ListenableBuilder(
      listenable: Listenable.merge([
        prefs,
        services.downloads,
        session,
        _packs,
      ]),
      builder: (context, _) {
        final installed = services.models
            .getManagedModels()
            .map((m) => m.catalogId)
            .toSet();
        final progress = session?.progress;
        final translator = prefs.selectedTranslationModel;
        final lightweight = translator == MobileTranslationPacks.id;
        final gguf = SubtitlePreferences.mobileGgufTranslators;
        String details(String id) {
          final model = services.models.catalogEntryFor(id)!;
          final size = ((model.sizeBytes ?? 0) / 1048576).round();
          return [
            '$size MiB',
            if (installed.contains(id)) l.localModelInstalledBadge,
          ].join(' · ');
        }

        final languages = prefs.needsTranslator && lightweight
            ? MobileTranslationPacks.requiredFor(
                progress?.sourceLanguage ?? prefs.resolvedSourceLanguage,
                prefs.resolvedTarget,
              )
            : <String>{};
        final ready =
            installed.contains(prefs.speechModel) &&
            (!prefs.needsTranslator ||
                (lightweight
                    ? _packs.installed.containsAll(languages)
                    : installed.contains(translator)));
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (!embedded)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      batch ? l.subtitleQueueTitle : l.aiSubtitles,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(PhosphorIconsLight.x, size: 20),
                    tooltip: l.close,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            if (!batch)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(l.enableAiSubtitles),
                value: prefs.enabled,
                onChanged: prefs.setEnabled,
              ),
            if (session != null && progress != null && prefs.enabled) ...[
              if (progress.phase == SubtitlePhase.failed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(progress.error ?? l.aiSubtitleFailed),
                  trailing: TextButton(
                    onPressed: session.restart,
                    child: Text(l.retry),
                  ),
                ),
              if (progress.phase == SubtitlePhase.missingModels)
                Text('${l.aiSubtitleMissing} ${progress.modelName ?? ''}'),
              if (progress.lagging) Text(l.aiSubtitleLag),
              if (progress.completed.isNotEmpty || progress.busy)
                _group([
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: progress.reachedEnd
                        ? Row(
                            children: [
                              Icon(
                                PhosphorIconsLight.checkCircle,
                                size: 20,
                                color: context.cbColors.status.success,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(l.aiSubtitleComplete)),
                            ],
                          )
                        : LinearProgressIndicator(
                            value: SubtitleBatchJobRunner.progressOf(progress),
                          ),
                  ),
                  if (progress.completed.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => exportSubtitleSrt(context, session),
                      icon: const Icon(PhosphorIconsLight.export),
                      label: Text(l.aiSubtitleExportSrt),
                    ),
                ]),
            ],
            if (_abort == null) ...[
              _group([
                _choice(
                  PhosphorIconsLight.waveform,
                  l.aiModelSpeech,
                  prefs.speechModel,
                  {
                    for (final id in SubtitlePreferences.mobileSpeechModels)
                      id: services.models.catalogEntryFor(id)!.displayName,
                  },
                  prefs.setSpeechModel,
                  details: {
                    for (final id in SubtitlePreferences.mobileSpeechModels)
                      id: details(id),
                  },
                ),
                _model(
                  prefs.speechModel,
                  installed.contains(prefs.speechModel),
                ),
                for (final id in SubtitlePreferences.mobileSpeechModels)
                  if (id != prefs.speechModel &&
                      (installed.contains(id) ||
                          services.downloads[id] != null))
                    _model(id, installed.contains(id)),
              ]),
              if (Platform.isIOS)
                _group([
                  ListTile(
                    leading: const Icon(PhosphorIconsLight.translate),
                    title: Text(l.aiModelTranslation),
                    subtitle: const Text('Whisper → English'),
                  ),
                ])
              else
                _group([
                  _choice(
                    PhosphorIconsLight.translate,
                    l.aiModelTranslation,
                    translator,
                    {
                      MobileTranslationPacks.id: MobileTranslationPacks.name,
                      for (final model in gguf.values)
                        model.id: model.displayName,
                    },
                    prefs.setTranslationModel,
                    details: {
                      MobileTranslationPacks.id: '≈30 MB / ${l.language}',
                      for (final id in gguf.keys) id: details(id),
                    },
                  ),
                  if (!lightweight)
                    _model(translator, installed.contains(translator)),
                  if (lightweight ||
                      _packs.installed.isNotEmpty ||
                      _packs.busy.isNotEmpty)
                    MobileTranslationPackControls(
                      packs: _packs,
                      languages: languages,
                      selected: lightweight,
                    ),
                  for (final id in gguf.keys)
                    if (id != translator &&
                        (installed.contains(id) ||
                            services.downloads[id] != null))
                      _model(id, installed.contains(id)),
                  if (prefs.translationModel ==
                      SubtitlePreferences.nativeTranslation)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Whisper → English'),
                    ),
                ]),
              _group([
                _choice(
                  PhosphorIconsLight.speakerHigh,
                  l.aiSubtitleSource,
                  prefs.resolvedSourceLanguage,
                  {
                    'auto': l.aiSubtitleAuto,
                    ...subtitleSourceLanguagesFor(prefs.speechModel),
                  },
                  prefs.setSource,
                ),
                _choice(
                  PhosphorIconsLight.subtitles,
                  l.aiSubtitleTarget,
                  prefs.targetLanguage,
                  {
                    SubtitlePreferences.original: l.edOriginal,
                    if (Platform.isIOS)
                      'en': 'English'
                    else
                      ...subtitleTargetLanguages,
                  },
                  prefs.setTarget,
                ),
                if (prefs.needsTranslator)
                  SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    title: Text(l.aiSubtitleBilingual),
                    value: prefs.bilingual,
                    onChanged: prefs.setBilingual,
                  ),
              ]),
              if (!batch)
                _group([
                  _choice(
                    PhosphorIconsLight.fileText,
                    l.aiSubtitleFilesSection,
                    prefs.fileMode.name,
                    {
                      SubtitleFileMode.appOnly.name: l.aiSubtitleFileAppOnly,
                      SubtitleFileMode.askWhenDone.name: l.aiSubtitleFileAsk,
                      SubtitleFileMode.subsFolder.name: l.aiSubtitleFileSubs,
                    },
                    (name) =>
                        prefs.setFileMode(SubtitleFileMode.values.byName(name)),
                  ),
                ]),
              if (batch) ...[
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.aiSubtitleFileSubs),
                  subtitle: Text(
                    _saveFiles
                        ? l.subtitleRuleSkipExisting
                        : l.aiSubtitleFileAppOnly,
                  ),
                  value: _saveFiles,
                  onChanged: (value) => setState(() => _saveFiles = value),
                ),
                FilledButton(
                  onPressed: ready ? _run : null,
                  child: Text(
                    '${l.subtitleQueueStart} · ${widget.files.length}',
                  ),
                ),
              ],
            ] else ...[
              Text(l.subtitleQueueStateRunning),
              LinearProgressIndicator(value: _progress),
              TextButton(
                onPressed: () => _abort?.abort('Cancelled'),
                child: Text(l.cancel),
              ),
            ],
            if (_error case final message?) Text(message),
            for (final entry in _results.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.basename(entry.key)),
                subtitle: Text(entry.value),
              ),
          ],
        );
      },
    );
    if (embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: content,
      );
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: content,
      ),
    );
  }
}
