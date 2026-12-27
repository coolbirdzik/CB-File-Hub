import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../config/languages/app_localizations.dart';
import 'package:cb_file_manager/config/translation_helper.dart';
import '../../../../design_system/cb_design_system.dart';
import '../../../../models/local_ai/local_ai_advisor_model.dart';
import '../../../../services/local_ai/local_ai_advisor_service.dart';
import '../../../../services/local_ai/local_model_downloads.dart';
import '../../../../services/local_ai/subtitle_model_catalog.dart';
import '../../../../services/media/subtitle_preferences.dart';
import '../../../../services/media/subtitle_cache.dart';
import 'subtitle_cache_controls.dart';
import 'subtitle_model_performance.dart';
import 'subtitle_speech_ranking.dart';
import 'subtitle_vad_choice.dart';

String modelPurposeLabel(AppLocalizations l, LocalModelPurpose purpose) =>
    switch (purpose) {
      LocalModelPurpose.chat => l.aiModelChat,
      LocalModelPurpose.speech => l.aiModelSpeech,
      LocalModelPurpose.translation => l.aiModelTranslation,
    };

class SubtitleSettingsDialog extends StatelessWidget {
  final LocalAiAdvisorService models;
  final LocalModelDownloads downloads;
  final SubtitlePreferences preferences;
  final ValueChanged<BuildContext> onManageModels;
  final SubtitleCache? cache;

  const SubtitleSettingsDialog({
    super.key,
    required this.models,
    required this.downloads,
    required this.preferences,
    required this.onManageModels,
    this.cache,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return CbDialog(
      title: l.aiSubtitles,
      showCloseButton: false,
      headerTrailing: ListenableBuilder(
        listenable: preferences,
        builder: (context, _) => Semantics(
          label: l.aiSubtitles,
          child: Switch.adaptive(
            key: const ValueKey('ai-subtitles-enabled'),
            value: preferences.enabled,
            onChanged: preferences.setEnabled,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
      content: SizedBox(
        width: double.infinity,
        child: SubtitleSettingsPanel(
          models: models,
          downloads: downloads,
          cache: cache,
          compact: true,
          showEnabledSwitch: false,
        ),
      ),
      actions: [
        // Models install, switch and uninstall inline above; the manager only
        // holds storage and token settings, so it stays a secondary icon.
        CbButton.icon(
          key: const ValueKey('ai-subtitles-manage-models'),
          onPressed: () => onManageModels(context),
          icon: PhosphorIconsLight.slidersHorizontal,
          tooltip: l.aiSubtitleManage,
          variant: CbButtonVariant.secondary,
          outlined: true,
        ),
        CbButton(
          onPressed: () => Navigator.of(context).pop(),
          label: l.close,
          outlined: true,
        ),
      ],
    );
  }
}

/// Builds one collapsible group of the Settings page: [summary] says what is
/// set while the group is closed.
typedef SubtitleSettingsGroupBuilder =
    Widget Function({
      required IconData icon,
      required String title,
      required String summary,
      required List<Widget> children,
    });

class SubtitleSettingsPanel extends StatefulWidget {
  final LocalAiAdvisorService models;
  final LocalModelDownloads downloads;
  final VoidCallback? onManageModels;
  final SubtitleCache? cache;
  final bool compact;
  final bool showEnabledSwitch;

  /// Settings page layout: the models stay in view, placed by [wrapModels],
  /// while languages and files fold into groups from this builder.
  final SubtitleSettingsGroupBuilder? groupBuilder;

  /// With [groupBuilder]: places the speech and translation choices, such
  /// as under a heading of the caller's.
  final Widget Function(Widget models)? wrapModels;

  const SubtitleSettingsPanel({
    super.key,
    required this.models,
    required this.downloads,
    this.onManageModels,
    this.cache,
    this.compact = false,
    this.showEnabledSwitch = true,
    this.groupBuilder,
    this.wrapModels,
  });
  @override
  State<SubtitleSettingsPanel> createState() => _SubtitleSettingsPanelState();
}

class _SubtitleSettingsPanelState extends State<SubtitleSettingsPanel> {
  SubtitlePreferences? _prefs;
  StreamSubscription<void>? _installed;
  @override
  void initState() {
    super.initState();
    _installed = widget.models.onInstalledModelsChanged.listen((_) {
      if (mounted) setState(() {});
    });
    widget.downloads.addListener(_changed);
    unawaited(_load());
  }

  Future<void> _load() async {
    final shared = await SharedPreferences.getInstance();
    if (!mounted) return;
    final prefs = SubtitlePreferences.shared(shared);
    await prefs.keepLegacyDefaults(
      widget.models.getManagedModels().map((m) => m.catalogId),
    );
    if (!mounted) return;
    _prefs = prefs..addListener(_changed);
    setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _installed?.cancel();
    widget.downloads.removeListener(_changed);
    _prefs?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final prefs = _prefs;
    if (prefs == null) return const LinearProgressIndicator();
    final compact = widget.compact;
    final source =
        _languageChoice(l.aiSubtitleSource, prefs.resolvedSourceLanguage, {
          if (subtitleModelDetectsLanguage(prefs.speechModel))
            'auto': l.aiSubtitleAuto,
          ...subtitleSourceLanguagesFor(prefs.speechModel),
        }, prefs.setSource);
    final target = _languageChoice(l.aiSubtitleTarget, prefs.targetLanguage, {
      SubtitlePreferences.followApp: l.aiSubtitleFollowApp,
      ...subtitleTargetLanguages,
    }, prefs.setTarget);
    final fileSettings = [
      _fileModeChoice(l, prefs),
      if (compact) const SizedBox(height: CbSpacing.md),
      SubtitleCacheControls(cache: widget.cache),
    ];
    final groupBuilder = widget.groupBuilder;
    if (groupBuilder != null) {
      return _grouped(l, prefs, groupBuilder, source, target);
    }
    return Padding(
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showEnabledSwitch)
            SwitchListTile.adaptive(
              key: const ValueKey('ai-subtitles-enabled'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                l.aiSubtitles,
                style: compact ? Theme.of(context).textTheme.titleLarge : null,
              ),
              subtitle: compact ? null : Text(l.aiSubtitlesHint),
              value: prefs.enabled,
              onChanged: prefs.setEnabled,
            ),
          _sectionHeader(
            l.aiSubtitleModelsSection,
            top: widget.showEnabledSwitch ? CbSpacing.lg : 0,
          ),
          _speechControls(l, prefs),
          const SizedBox(height: CbSpacing.md),
          _modelChoice(
            l,
            LocalModelPurpose.translation,
            prefs.translationModel,
            prefs.setTranslationModel,
          ),
          if (widget.onManageModels != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CbButton(
                key: const ValueKey('ai-subtitles-manage-models'),
                onPressed: widget.onManageModels,
                icon: PhosphorIconsLight.slidersHorizontal,
                label: l.aiSubtitleManage,
                outlined: true,
              ),
            ),
          _sectionHeader(l.aiSubtitleLanguagesSection),
          LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth >= (compact ? 440 : 560)
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: source),
                      const SizedBox(width: CbSpacing.lg),
                      Expanded(child: target),
                    ],
                  )
                : Column(
                    children: [
                      source,
                      const SizedBox(height: CbSpacing.md),
                      target,
                    ],
                  ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l.aiSubtitleBilingual),
            value: prefs.bilingual,
            onChanged: prefs.setBilingual,
          ),
          if (compact) ...[
            const Divider(height: 1),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.symmetric(
                vertical: CbSpacing.sm,
              ),
              shape: const Border(),
              collapsedShape: const Border(),
              maintainState: true,
              title: Text(l.aiSubtitleFilesSection),
              children: fileSettings,
            ),
            const SizedBox(height: CbSpacing.sm),
          ] else ...[
            _sectionHeader(l.aiSubtitleFilesSection),
            ...fileSettings,
          ],
        ],
      ),
    );
  }

  Widget _speechControls(AppLocalizations l, SubtitlePreferences prefs) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _modelChoice(
            l,
            LocalModelPurpose.speech,
            prefs.speechModel,
            prefs.setSpeechModel,
          ),
          SubtitleVadChoice(
            speechModel: prefs.speechModel,
            value: prefs.vad,
            onChanged: prefs.setVad,
          ),
          const SizedBox(height: CbSpacing.sm),
          const SpeechRankingButton(),
        ],
      );

  /// The Settings page: models in view, languages and files folded away.
  Widget _grouped(
    AppLocalizations l,
    SubtitlePreferences prefs,
    SubtitleSettingsGroupBuilder group,
    CbSelect<String> source,
    CbSelect<String> target,
  ) {
    final models = _sideBySide(
      _speechControls(l, prefs),
      _modelChoice(
        l,
        LocalModelPurpose.translation,
        prefs.translationModel,
        prefs.setTranslationModel,
      ),
      gap: CbSpacing.lg,
    );
    String label(CbSelect<String> select) => select.items
        .firstWhere(
          (item) => item.value == select.value,
          orElse: () => select.items.first,
        )
        .label;
    final languages = [label(source), label(target)].join(' → ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.wrapModels?.call(models) ?? models,
        group(
          icon: PhosphorIconsLight.globe,
          title: l.aiSubtitleLanguagesSection,
          summary: prefs.bilingual
              ? '$languages, ${l.aiSubtitleBilingual}'
              : languages,
          children: [
            _sideBySide(source, target, gap: CbSpacing.md),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(l.aiSubtitleBilingual),
              value: prefs.bilingual,
              onChanged: prefs.setBilingual,
            ),
          ],
        ),
        group(
          icon: PhosphorIconsLight.fileText,
          title: l.aiSubtitleFilesSection,
          summary: _fileModeText(l, prefs.fileMode).$1,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final fileMode = _fileModeChoice(l, prefs);
                if (constraints.maxWidth < _sideBySideWidth) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      fileMode,
                      const SizedBox(height: CbSpacing.md),
                      SubtitleCacheControls(cache: widget.cache),
                    ],
                  );
                }
                return _row(
                  fileMode,
                  SubtitleCacheControls(cache: widget.cache, divider: false),
                );
              },
            ),
            const SizedBox(height: CbSpacing.sm),
          ],
        ),
      ],
    );
  }

  /// Settings spans the window: wide enough, paired settings share a row
  /// instead of leaving half the card empty.
  static const double _sideBySideWidth = 720;

  static Widget _row(Widget start, Widget end) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: start),
      const SizedBox(width: CbSpacing.xl),
      Expanded(child: end),
    ],
  );

  static Widget _sideBySide(Widget start, Widget end, {required double gap}) =>
      LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= _sideBySideWidth
            ? _row(start, end)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  start,
                  SizedBox(height: gap),
                  end,
                ],
              ),
      );

  static (String, String) _fileModeText(
    AppLocalizations l,
    SubtitleFileMode mode,
  ) => switch (mode) {
    SubtitleFileMode.appOnly => (
      l.aiSubtitleFileAppOnly,
      l.aiSubtitleFileAppOnlyHint,
    ),
    SubtitleFileMode.askWhenDone => (
      l.aiSubtitleFileAsk,
      l.aiSubtitleFileAskHint,
    ),
    SubtitleFileMode.subsFolder => (
      l.aiSubtitleFileSubs,
      l.aiSubtitleFileSubsHint,
    ),
    SubtitleFileMode.besideHidden => (
      l.aiSubtitleFileHidden,
      l.aiSubtitleFileHiddenHint,
    ),
  };

  Widget _fileModeChoice(AppLocalizations l, SubtitlePreferences prefs) {
    final theme = Theme.of(context);
    final selected = prefs.fileMode;
    (String, String) text(SubtitleFileMode mode) => _fileModeText(l, mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CbSelect<SubtitleFileMode>(
          key: ValueKey('ai-subtitle-file-mode:${selected.name}'),
          value: selected,
          expand: true,
          items: [
            for (final mode in SubtitleFileMode.available)
              CbSelectItem(value: mode, label: text(mode).$1),
          ],
          onChanged: (mode) => unawaited(prefs.setFileMode(mode)),
        ),
        const SizedBox(height: 6),
        Text(
          text(selected).$2,
          key: const ValueKey('ai-subtitle-file-mode-hint'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, {double top = CbSpacing.lg}) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: CbSpacing.sm),
      child: Text(
        title,
        style: CbTypography.headingSm.copyWith(
          color: context.cbColors.textPrimary,
        ),
      ),
    );
  }

  CbSelect<String> _languageChoice(
    String label,
    String selected,
    Map<String, String> options,
    Future<void> Function(String) changed,
  ) {
    final l = AppLocalizations.of(context)!;
    return CbSelect<String>(
      key: ValueKey('$label:$selected'),
      label: label,
      value: options.containsKey(selected) ? selected : options.keys.first,
      expand: true,
      searchable: options.length > 8,
      searchPlaceholder: l.search,
      items: [
        for (final e in options.entries)
          // The code is matched by the filter but never shown.
          CbSelectItem(value: e.key, label: e.value, keywords: e.key),
      ],
      onChanged: (value) => unawaited(changed(value)),
    );
  }

  /// Decimal units, matching the publisher listing and the docs table.
  static String _size(HuggingFaceModelEntry entry) {
    final bytes = entry.sizeBytes;
    if (bytes == null) return '';
    return bytes >= 1000000000
        ? '${(bytes / 1000000000).toStringAsFixed(2)} GB'
        : '${(bytes / 1000000).round()} MB';
  }

  Widget _modelChoice(
    AppLocalizations l,
    LocalModelPurpose purpose,
    String selected,
    Future<void> Function(String) changed,
  ) {
    final theme = Theme.of(context);
    final entries = SubtitleModelCatalog.forPurpose(purpose);
    final selectedEntry = entries.where((e) => e.id == selected).firstOrNull;
    final installedIds = {
      for (final m in widget.models.getManagedModels())
        if (m.purpose == purpose) m.catalogId,
    };
    final installed = installedIds.contains(selected);
    final download = widget.downloads[selected];
    final profile = SubtitleModelCatalog.profiles[selected];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final select = CbSelect<String>(
      key: ValueKey('subtitle-model:${purpose.name}:$selected'),
      label: modelPurposeLabel(l, purpose),
      value: selectedEntry?.id,
      expand: true,
      items: [
        for (final e in entries)
          CbSelectItem(
            value: e.id,
            label:
                '#${SubtitleModelCatalog.rank(e.id)}  ${e.displayName} · ${_size(e)}',
            triggerLabel:
                '#${SubtitleModelCatalog.rank(e.id)}  ${e.displayName}',
            icon: installedIds.contains(e.id)
                ? PhosphorIconsLight.checkCircle
                : null,
            trailing: SubtitleModelCatalog.profiles.containsKey(e.id)
                ? SubtitleModelPerformance.inline(context, e.id)
                : null,
            trailingWidth: SubtitleModelPerformance.inlineWidth,
          ),
      ],
      onChanged: (value) => unawaited(changed(value)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (installed && selectedEntry != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: CbSpacing.sm,
            children: [
              Expanded(child: select),
              CbButton.icon(
                key: ValueKey('subtitle-model-uninstall:$selected'),
                icon: PhosphorIconsLight.trash,
                tooltip: '${l.uninstallModel} · ${_size(selectedEntry)}',
                onPressed: () => unawaited(_uninstall(selectedEntry)),
              ),
            ],
          )
        else
          select,
        if (widget.compact && selectedEntry != null)
          if (speechErrorLabel(l, selected) case final error?)
            Padding(
              padding: const EdgeInsets.only(top: CbSpacing.xs),
              child: Text(error, style: muted),
            ),
        if (selectedEntry != null && !widget.compact) ...[
          const SizedBox(height: CbSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (profile?.recommended == true)
                _tag(l.localModelRecommended, highlight: true),
              if (selectedEntry.sizeBytes != null) _tag(_size(selectedEntry)),
              if (selectedEntry.license != null) _tag(selectedEntry.license!),
              if (installed)
                _tag(
                  l.localModelInstalledBadge,
                  highlight: true,
                  icon: Icons.check,
                ),
            ],
          ),
          const SizedBox(height: CbSpacing.sm),
          SubtitleModelPerformance(modelId: selectedEntry.id),
          if (selectedEntry.description != null) ...[
            const SizedBox(height: 6),
            Text(selectedEntry.description!, style: muted),
          ],
        ],
        if (SubtitleModelCatalog.projectors.containsKey(selected) &&
            !installed) ...[
          const SizedBox(height: CbSpacing.xs),
          Text(l.aiSpeechRuntime, style: muted),
        ],
        if (selectedEntry != null && !installed) ...[
          const SizedBox(height: 8),
          if (download != null && !download.failed)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(value: download.progress),
                      const SizedBox(height: CbSpacing.xs),
                      Text(download.progressLabel, style: muted),
                    ],
                  ),
                ),
                const SizedBox(width: CbSpacing.sm),
                CbButton(
                  onPressed: () => widget.downloads.cancel(selected),
                  label: l.cancel,
                  outlined: true,
                ),
              ],
            )
          else
            CbButton(
              key: ValueKey('subtitle-model-install:$selected'),
              onPressed: () => widget.downloads.start(selectedEntry),
              icon: PhosphorIconsLight.downloadSimple,
              label:
                  '${download?.failed == true ? l.retry : l.installModel} · ${_size(selectedEntry)}',
              outlined: true,
            ),
          if (download?.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                download!.error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _uninstall(HuggingFaceModelEntry entry) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => CbDialog(
        title: '${l.uninstallModel}: ${entry.displayName}',
        content: Text(context.tr.laRemoveModelConfirm),
        actions: [
          CbButton(
            key: const ValueKey('subtitle-model-uninstall-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            label: l.cancel,
            outlined: true,
          ),
          CbButton(
            key: const ValueKey('subtitle-model-uninstall-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: PhosphorIconsLight.trash,
            label: l.uninstallModel,
            variant: CbButtonVariant.danger,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.models.uninstallModel(entry.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(context.tr.aiModelRemoveFailed)),
        );
      }
    }
  }

  Widget _tag(String label, {bool highlight = false, IconData? icon}) {
    final scheme = Theme.of(context).colorScheme;
    final color = highlight ? scheme.primary : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight
            ? scheme.primary.withValues(alpha: 0.12)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: highlight ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
