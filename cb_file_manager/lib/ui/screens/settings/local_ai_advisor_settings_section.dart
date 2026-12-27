import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/files/directory_picker.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../config/languages/app_localizations.dart';
import '../../../models/local_ai/local_ai_advisor_model.dart';
import '../../../services/local_ai/local_ai_advisor_service.dart';
import '../../../services/local_ai/local_model_downloads.dart';
import '../../../services/local_ai/local_model_notes.dart';
import '../../../services/local_ai/subtitle_model_catalog.dart';
import '../../tab_manager/core/tab_main_screen.dart';
import 'package:cb_file_manager/config/translation_helper.dart';
import 'settings_navigation.dart';
import '../../../services/media/subtitle_services.dart';
import '../../components/video/subtitle_model_performance.dart';
import '../../components/video/subtitle_speech_ranking.dart';
import '../../components/video/subtitle_settings_panel.dart';
import '../../../services/media/subtitle_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Settings section for the Local AI Advisor.
///
/// Allows users to configure their Hugging Face token, browse models,
/// install/uninstall models, and select the active model for cleanup suggestions.
class LocalAiAdvisorSettingsSection extends StatefulWidget {
  /// Section card builder from the parent settings screen.
  final Widget Function({
    required String title,
    required IconData icon,
    required List<Widget> children,
  })
  buildSectionCard;

  /// Compact setting tile builder from the parent settings screen.
  final Widget Function({
    required String title,
    required String subtitle,
    required IconData icon,
    Widget? trailing,
    VoidCallback? onTap,
  })
  buildCompactSettingTile;

  final bool compact;

  /// Limits installed models, downloads and the installer to these purposes.
  /// Null shows every purpose.
  final Set<LocalModelPurpose>? purposes;

  const LocalAiAdvisorSettingsSection({
    super.key,
    required this.buildSectionCard,
    required this.buildCompactSettingTile,
    this.compact = false,
    this.purposes,
  });

  @override
  State<LocalAiAdvisorSettingsSection> createState() =>
      _LocalAiAdvisorSettingsSectionState();
}

class _LocalAiAdvisorSettingsSectionState
    extends State<LocalAiAdvisorSettingsSection> {
  late LocalAiAdvisorService _service;
  late LocalModelDownloads _downloads;
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool _isLoading = true;
  bool _serviceReady = false;
  String? _hfToken;
  List<InstalledLocalModel> _installed = [];
  InstalledLocalModel? _selectedModel;
  final _contextTokens = TextEditingController();
  int? _savedContextTokens;
  String _modelStorageDir = '';
  bool _hasCustomModelStorage = false;

  /// Drives the subtitles switch on the Settings page's subtitle card.
  SubtitlePreferences? _subtitlePrefs;

  /// The Settings page's AI subtitles card: speech and translation models
  /// only. CB Agent's chat models live in a card of their own, so the two
  /// jobs are never mixed.
  bool get _isSubtitleCard =>
      !widget.compact &&
      !_shows(LocalModelPurpose.chat) &&
      (_shows(LocalModelPurpose.speech) ||
          _shows(LocalModelPurpose.translation));

  @override
  void initState() {
    super.initState();
    _initService();
  }

  Future<void> _initService() async {
    final services = await SubtitleServices.load();
    if (!mounted) return;
    _service = services.models;
    _downloads = services.downloads;
    _downloads.addListener(_onDownloadsChanged);
    _serviceReady = true;
    _subscriptions
      ..add(_service.onInstalledModelsChanged.listen((_) => _loadState()))
      ..add(_downloads.onCompleted.listen(_onModelInstalled));
    pendingLocalModelInstaller.addListener(_openPendingInstaller);
    await _loadState();
    _openPendingInstaller();
  }

  @override
  void dispose() {
    pendingLocalModelInstaller.removeListener(_openPendingInstaller);
    if (_serviceReady) _downloads.removeListener(_onDownloadsChanged);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _contextTokens.dispose();
    super.dispose();
  }

  void _onDownloadsChanged() {
    if (mounted) setState(() {});
  }

  void _onModelInstalled(HuggingFaceModelEntry entry) {
    // The CB Agent and subtitle cards share the downloads: each announces
    // only its own models, so one download shows one message.
    if (!mounted || !_shows(entry.purpose)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.localModelReady(entry.displayName),
        ),
      ),
    );
  }

  /// Opens the installer when CB Agent's setup guide sent the user here.
  void _openPendingInstaller() {
    // The guide wants a chat model: a subtitles-only section leaves the flag
    // for the CB Agent section.
    if (!_shows(LocalModelPurpose.chat)) return;
    if (!pendingLocalModelInstaller.value || _isLoading || !mounted) return;
    pendingLocalModelInstaller.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showModelBrowser();
    });
  }

  Future<void> _loadState() async {
    await _service.refreshInstalledModels();
    final token = await _service.getHuggingFaceToken();
    final installed = _service.getManagedModels();
    final selected = _service.getSelectedModel();
    final maxTokens = _service.getMaxContextTokens();
    final storageDir = await _service.getModelStorageDirectory();
    final hasCustomStorage = _service.getCustomModelStorageDirectory() != null;
    if (_isSubtitleCard && _subtitlePrefs == null) {
      _subtitlePrefs = SubtitlePreferences.shared(
        await SharedPreferences.getInstance(),
      );
    }

    if (mounted) {
      if (_savedContextTokens != maxTokens) {
        _savedContextTokens = maxTokens;
        _contextTokens.text = maxTokens.toString();
      }
      setState(() {
        _hfToken = token;
        _installed = installed;
        _selectedModel = selected;
        _modelStorageDir = storageDir;
        _hasCustomModelStorage = hasCustomStorage;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return widget.buildSectionCard(
      title: _isSubtitleCard
          ? l.aiSubtitles
          : Platform.isAndroid || Platform.isIOS
          ? l.localAiAdvisor
          : l.aiModels,
      icon: _isSubtitleCard
          ? PhosphorIconsLight.subtitles
          : PhosphorIconsLight.brain,
      children: [
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(CbSpacing.lg),
            child: Center(child: CbLoadingText()),
          )
        else if (_isSubtitleCard)
          ..._buildSubtitleCard(context, l)
        else ...[
          _buildInstalledModelsSection(context, l),
          if (!widget.compact) ...[
            // The token and the storage folder serve every local model; they
            // live here only, so the two cards never show stale copies.
            _buildGroup(
              icon: PhosphorIconsLight.slidersHorizontal,
              title: l.advancedSettings,
              summary:
                  '${[l.huggingFaceToken, l.localAiModelStorage, if (_shows(LocalModelPurpose.chat)) l.localAiContextWindow].join(', ')}'
                  ' · ${l.sharedModelSettingsHint}',
              children: [
                _buildTokenSection(context, l),
                _buildModelStorageSection(context, l),
                if (_shows(LocalModelPurpose.chat))
                  _buildContextWindowSection(context, l),
              ],
            ),
          ] else ...[
            Divider(height: CbSpacing.xl, color: context.cbColors.strokeSubtle),
            CbExpander(
              title: Text(l.advancedSettings),
              flush: true,
              headerPadding: const EdgeInsets.symmetric(vertical: CbSpacing.sm),
              contentPadding: const EdgeInsets.only(top: CbSpacing.md),
              children: [
                _buildTokenSection(context, l),
                const SizedBox(height: CbSpacing.lg),
                _buildModelStorageSection(context, l),
                if (_shows(LocalModelPurpose.chat)) ...[
                  const SizedBox(height: CbSpacing.lg),
                  _buildContextWindowSection(context, l),
                ],
              ],
            ),
          ],
        ],
      ],
    );
  }

  /// Settings page: the text column of a group lines up with the page's
  /// other rows (16 inset + 20 icon + 16 gap).
  static const double _textInset = 52;

  Widget _buildGroup({
    required IconData icon,
    required String title,
    required String summary,
    required List<Widget> children,
    Widget? trailing,
  }) => CbExpander(
    flush: true,
    leading: Icon(icon, size: 20),
    title: Text(title),
    subtitle: Text(summary),
    trailing: trailing,
    headerPadding: const EdgeInsets.symmetric(
      horizontal: CbSpacing.lg,
      vertical: CbSpacing.md,
    ),
    contentPadding: const EdgeInsets.fromLTRB(
      _textInset - CbSpacing.lg,
      0,
      0,
      CbSpacing.sm,
    ),
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ],
  );

  /// The AI subtitles card: on/off, the speech and translation models with
  /// their languages and files, and the subtitle-only installer.
  List<Widget> _buildSubtitleCard(BuildContext context, AppLocalizations l) {
    final prefs = _subtitlePrefs;
    return [
      if (prefs != null)
        ListenableBuilder(
          listenable: prefs,
          builder: (context, _) => widget.buildCompactSettingTile(
            title: l.enableAiSubtitles,
            subtitle: l.aiSubtitlesHint,
            icon: PhosphorIconsLight.power,
            trailing: Switch.adaptive(
              key: const ValueKey('ai-subtitles-enabled'),
              value: prefs.enabled,
              onChanged: prefs.setEnabled,
            ),
            onTap: () => unawaited(prefs.setEnabled(!prefs.enabled)),
          ),
        ),
      // Models stay in view; languages and files fold into groups like the
      // rest of the page.
      SubtitleSettingsPanel(
        models: _service,
        downloads: _downloads,
        showEnabledSwitch: false,
        // The panel's fields have no padding of their own, unlike the
        // advanced fields: pad them to the text column and the card edge.
        groupBuilder:
            ({
              required IconData icon,
              required String title,
              required String summary,
              required List<Widget> children,
            }) => _buildGroup(
              icon: icon,
              title: title,
              summary: summary,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: CbSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ],
            ),
        wrapModels: (choices) => _buildSubtitleModels(context, l, choices),
      ),
    ];
  }

  /// One models block: a heading with the catalog button at the card edge,
  /// like every other row's control, then the speech and translation
  /// choices with other installed models and downloads under them.
  Widget _buildSubtitleModels(
    BuildContext context,
    AppLocalizations l,
    Widget choices,
  ) {
    final colors = context.cbColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CbSpacing.lg,
        CbSpacing.md,
        CbSpacing.lg,
        CbSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: CbSpacing.sm,
        children: [
          Row(
            children: [
              Icon(PhosphorIconsLight.package, size: 20, color: colors.icon),
              const SizedBox(width: CbSpacing.lg),
              Expanded(
                child: Text(
                  l.aiSubtitleModelsSection,
                  style: CbTypography.headingSm,
                ),
              ),
              // The selects install the chosen models; this compares them all.
              CbButton(
                key: const ValueKey('local-ai-install-model'),
                onPressed: _showModelBrowser,
                icon: PhosphorIconsLight.squaresFour,
                label: l.aiModelAll,
                variant: CbButtonVariant.secondary,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: _textInset - CbSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: CbSpacing.sm,
              children: [
                choices,
                Text(
                  l.aiModelPerformanceHint,
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
                ..._buildSubtitleExtras(context, l),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Installed subtitle models that are not selected, and their downloads:
  /// the selects already show the selected ones. Nothing when there are none.
  List<Widget> _buildSubtitleExtras(BuildContext context, AppLocalizations l) {
    final prefs = _subtitlePrefs;
    final selected = {prefs?.speechModel, prefs?.translationModel};
    final installed = _installed
        .where((m) => _shows(m.purpose) && !selected.contains(m.catalogId))
        .toList();
    final downloads = _downloads.downloads
        .where((d) => _shows(d.entry.purpose) && !selected.contains(d.entry.id))
        .toList();
    if (installed.isEmpty && downloads.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: CbSpacing.md),
        child: Text(
          l.installedModels,
          style: CbTypography.bodySm.copyWith(
            color: context.cbColors.textSecondary,
          ),
        ),
      ),
      for (final download in downloads)
        _DownloadTile(
          download: download,
          onCancel: () => _downloads.cancel(download.entry.id),
          onRetry: () => _downloads.start(download.entry),
        ),
      for (final model in installed)
        _buildInstalledModelTile(context, l, model, isActive: false),
    ];
  }

  Widget _buildTokenSection(BuildContext context, AppLocalizations l) {
    final token = _hfToken;
    return _buildConfigurationField(
      label: l.huggingFaceToken,
      hint: l.huggingFaceTokenHint,
      field: _buildFieldValue(
        context,
        token == null
            ? l.noTokenSet
            : '${token.length > 8 ? token.substring(0, 8) : ''}••••••••',
      ),
      actions: [
        if (token != null)
          CbButton.icon(
            icon: PhosphorIconsLight.x,
            tooltip: l.clearToken,
            onPressed: _clearToken,
            variant: widget.compact
                ? CbButtonVariant.secondary
                : CbButtonVariant.ghost,
            outlined: widget.compact,
          )
        else
          CbButton(
            icon: PhosphorIconsLight.clipboardText,
            label: l.pasteToken,
            tooltip: l.pasteToken,
            onPressed: _pasteToken,
          ),
      ],
    );
  }

  bool _shows(LocalModelPurpose purpose) =>
      widget.purposes?.contains(purpose) ?? true;

  Widget _buildInstalledModelsSection(
    BuildContext context,
    AppLocalizations l,
  ) {
    final colors = context.cbColors;
    final installed = _installed.where((m) => _shows(m.purpose)).toList();
    final downloads = _downloads.downloads
        .where((d) => _shows(d.entry.purpose))
        .toList();
    return Padding(
      padding: widget.compact
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(
              CbSpacing.lg,
              CbSpacing.sm,
              CbSpacing.lg,
              CbSpacing.md,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: CbSpacing.sm,
        children: [
          Row(
            spacing: CbSpacing.sm,
            children: [
              if (!widget.compact)
                Padding(
                  // With the row spacing: the same 16 gap as other rows.
                  padding: const EdgeInsetsDirectional.only(end: CbSpacing.sm),
                  child: Icon(
                    PhosphorIconsLight.package,
                    size: 20,
                    color: colors.icon,
                  ),
                ),
              Expanded(
                child: Text(l.installedModels, style: CbTypography.headingSm),
              ),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: CbButton(
                    key: const ValueKey('local-ai-install-model'),
                    onPressed: _showModelBrowser,
                    icon: PhosphorIconsLight.downloadSimple,
                    label: widget.compact
                        ? l.installLocalModel
                        : _isSubtitleCard
                        ? l.installSubtitleModels
                        : l.installAgentModels,
                    variant: widget.compact
                        ? CbButtonVariant.primary
                        : CbButtonVariant.secondary,
                  ),
                ),
              ),
            ],
          ),
          for (final item in [
            for (final download in downloads)
              _DownloadTile(
                download: download,
                onCancel: () => _downloads.cancel(download.entry.id),
                onRetry: () => _downloads.start(download.entry),
              ),
            if (installed.isEmpty && downloads.isEmpty)
              CbSurface(
                padding: const EdgeInsets.all(CbSpacing.md),
                child: Text(
                  l.noModelsInstalled,
                  style: CbTypography.body.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            for (final model in installed)
              _buildInstalledModelTile(
                context,
                l,
                model,
                isActive: _selectedModel?.catalogId == model.catalogId,
              ),
          ])
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: widget.compact ? 0 : _textInset - CbSpacing.lg,
              ),
              child: item,
            ),
        ],
      ),
    );
  }

  Widget _buildModelStorageSection(BuildContext context, AppLocalizations l) {
    final path = _displayPath(_modelStorageDir);
    return _buildConfigurationField(
      label: l.localAiModelStorage,
      hint: l.localAiModelStorageHint,
      field: CbTooltip(
        message: path,
        child: _buildFieldValue(context, path, mono: true),
      ),
      actions: [
        if (_hasCustomModelStorage)
          CbButton.icon(
            icon: PhosphorIconsLight.arrowCounterClockwise,
            tooltip: l.localAiModelStorageReset,
            onPressed: () => _setModelStorageDirectory(null),
          ),
        CbButton(
          icon: PhosphorIconsLight.folderOpen,
          label: l.browse,
          tooltip: l.browse,
          onPressed: _pickModelStorageDirectory,
        ),
      ],
    );
  }

  Future<void> _pickModelStorageDirectory() async {
    final l = AppLocalizations.of(context)!;
    final dir = await pickDirectoryPath(
      dialogTitle: l.localAiModelStorage,
      initialDirectory: Directory(_modelStorageDir).existsSync()
          ? _modelStorageDir
          : null,
    );
    if (dir == null || !mounted) return;
    await _setModelStorageDirectory(dir);
  }

  Future<void> _setModelStorageDirectory(String? path) async {
    try {
      await _service.setModelStorageDirectory(path);
    } on FileSystemException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppLocalizations.of(context)!.localAiModelStorageNotWritable}'
              ': ${e.path ?? path}',
            ),
          ),
        );
      }
      return;
    }

    final toMove = await _service.modelsOutsideStorage();
    if (toMove.isNotEmpty && mounted) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _MoveModelsProgressDialog(service: _service),
      );
    }
    await _loadState();
  }

  Widget _buildContextWindowSection(BuildContext context, AppLocalizations l) {
    void apply() {
      final parsed = int.tryParse(_contextTokens.text);
      if (parsed != null) {
        unawaited(_setMaxTokens(parsed));
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.localAiInvalidTokenCount)));
      }
    }

    return _buildConfigurationField(
      label: l.localAiContextWindow,
      hint: l.localAiContextWindowHint,
      field: Semantics(
        label: l.localAiContextWindow,
        child: CbTextField(
          controller: _contextTokens,
          keyboardType: TextInputType.number,
          placeholder:
              '${LocalAiAdvisorService.minContextTokens}–${LocalAiAdvisorService.maxContextTokens}',
          suffix: Text(
            l.localAiTokensSuffix,
            style: CbTypography.bodySm.copyWith(
              color: context.cbColors.textSecondary,
            ),
          ),
          onSubmitted: (_) => apply(),
        ),
      ),
      actions: [
        CbButton(
          icon: PhosphorIconsLight.check,
          label: l.save,
          onPressed: apply,
        ),
      ],
    );
  }

  Widget _buildConfigurationField({
    required String label,
    required String hint,
    required Widget field,
    required List<CbButton> actions,
  }) => Padding(
    padding: widget.compact
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(
            horizontal: CbSpacing.lg,
            vertical: CbSpacing.md,
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: CbSpacing.sm,
      children: [
        Text(label, style: CbTypography.headingSm),
        if (!widget.compact)
          Text(
            hint,
            style: CbTypography.bodySm.copyWith(
              color: context.cbColors.textSecondary,
            ),
          ),
        Row(
          spacing: CbSpacing.sm,
          children: [
            Expanded(child: field),
            if (widget.compact)
              SizedBox(
                width: CbSpacing.xxxl * 3,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: CbSpacing.sm,
                  children: [
                    ...actions.take(actions.length - 1),
                    if (actions.last.label != null)
                      Expanded(child: actions.last)
                    else
                      actions.last,
                  ],
                ),
              )
            else
              ...actions,
          ],
        ),
      ],
    ),
  );

  Widget _buildFieldValue(
    BuildContext context,
    String text, {
    bool mono = false,
  }) => CbSurface(
    height: CbSizes.controlMd,
    padding: const EdgeInsets.symmetric(horizontal: CbSpacing.md),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (mono ? CbTypography.mono : CbTypography.body).copyWith(
          color: context.cbColors.textSecondary,
        ),
      ),
    ),
  );

  Future<void> _setMaxTokens(int tokens) async {
    await _service.setMaxContextTokens(tokens);
    await _loadState();
    if (mounted && _savedContextTokens != null) {
      _contextTokens.text = _savedContextTokens.toString();
    }
  }

  Widget _buildInstalledModelTile(
    BuildContext context,
    AppLocalizations l,
    InstalledLocalModel model, {
    required bool isActive,
  }) {
    final colors = context.cbColors;
    final modelPath = _displayPath(model.localPath);
    final isRunnable =
        model.purpose != LocalModelPurpose.chat || model.isRunnableArtifact;
    return CbSurface(
      padding: const EdgeInsets.all(CbSpacing.md),
      selected: isActive,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: CbSpacing.sm,
        children: [
          Row(
            spacing: CbSpacing.sm,
            children: [
              if (!widget.compact)
                Icon(
                  _purposeIcon(model.purpose),
                  size: CbSizes.iconLg,
                  color: isActive ? colors.accent.text : colors.icon,
                ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      model.displayName,
                      style: isActive
                          ? CbTypography.headingSm
                          : CbTypography.label,
                    ),
                    Text(
                      '${modelPurposeLabel(l, model.purpose)} · ${_formatBytes(model.sizeBytes)}',
                      style: CbTypography.bodySm.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isActive &&
                  isRunnable &&
                  model.purpose == LocalModelPurpose.chat)
                if (widget.compact)
                  CbButton.icon(
                    icon: PhosphorIconsLight.checkCircle,
                    tooltip: l.selectActiveModel,
                    onPressed: () => _setActiveModel(model.catalogId),
                  )
                else
                  CbButton(
                    label: l.selectActiveModel,
                    variant: CbButtonVariant.ghost,
                    onPressed: () => _setActiveModel(model.catalogId),
                  ),
              CbButton.icon(
                icon: PhosphorIconsLight.folderOpen,
                tooltip: '${l.openLocation}\n$modelPath',
                onPressed: () => _openModelLocation(modelPath),
              ),
              CbButton.icon(
                icon: PhosphorIconsLight.trash,
                tooltip: l.uninstallModel,
                onPressed: () => _uninstallModel(model.catalogId),
              ),
            ],
          ),
          if (!isRunnable) _buildIncompatibleBanner(context, l, model),
        ],
      ),
    );
  }

  Widget _buildIncompatibleBanner(
    BuildContext context,
    AppLocalizations l,
    InstalledLocalModel model,
  ) {
    final colors = context.cbColors;
    return CbSurface(
      color: colors.status.dangerSurface,
      padding: const EdgeInsets.all(CbSpacing.sm),
      child: Row(
        spacing: CbSpacing.sm,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            PhosphorIconsLight.warning,
            size: CbSizes.iconMd,
            color: colors.status.danger,
          ),
          Expanded(
            child: Column(
              spacing: CbSpacing.xs,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.localAiIncompatibleArtifact,
                  style: CbTypography.bodySm.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                CbButton(
                  onPressed: () => _reinstallCompatibleModel(model),
                  icon: PhosphorIconsLight.arrowsClockwise,
                  label: l.localAiReinstallCompatible,
                  size: CbButtonSize.sm,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reinstallCompatibleModel(InstalledLocalModel model) async {
    // Remove the incompatible artifact, then install the current LiteRT-LM recommendation.
    await _service.uninstallModel(model.catalogId);
    if (!mounted) return;
    await _installModel(_service.pinnedModel);
  }

  Future<void> _pasteToken() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final token = data?.text?.trim();

    if (token == null || token.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr.laNoTokenInClipboard)),
        );
      }
      return;
    }

    await _service.setHuggingFaceToken(token);
    await _loadState();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.tokenSaved)),
      );
    }
  }

  Future<void> _clearToken() async {
    await _service.clearHuggingFaceToken();
    await _loadState();
  }

  Future<void> _setActiveModel(String catalogId) async {
    await _service.setSelectedModel(catalogId);
    await _loadState();
  }

  Future<void> _uninstallModel(String catalogId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.uninstallModel),
        content: Text(context.tr.laRemoveModelConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppLocalizations.of(context)!.uninstallModel),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _service.uninstallModel(catalogId);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.tr.aiModelRemoveFailed)),
          );
        }
        return;
      }
      await _loadState();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.modelUninstalled),
          ),
        );
      }
    }
  }

  Future<void> _showModelBrowser() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _ModelBrowserDialog(
        service: _service,
        downloads: _downloads,
        installedIds: _installed.map((m) => m.catalogId).toSet(),
        purposes: widget.purposes,
      ),
    );
  }

  /// Starts a background download; progress shows under Installed models.
  Future<void> _installModel(HuggingFaceModelEntry entry) async {
    _downloads.start(entry);
  }

  Future<void> _openModelLocation(String filePath) async {
    try {
      // Get parent directory
      final file = File(filePath);
      final directory = file.parent.path;

      // Open directory in app's tab system
      TabMainScreen.openPath(context, directory);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr.laOpenLocationFailed(e.toString())),
          ),
        );
      }
    }
  }

  String _displayPath(String path) {
    if (Platform.isWindows) {
      return path.replaceAll('/', r'\');
    }
    return path.replaceAll(r'\', Platform.pathSeparator);
  }
}

// =============================================================================
// Model browser dialog
// =============================================================================

/// Models to install. Downloads it starts keep running after it closes.
class _ModelBrowserDialog extends StatefulWidget {
  final LocalAiAdvisorService service;
  final LocalModelDownloads downloads;
  final Set<String> installedIds;
  final Set<LocalModelPurpose>? purposes;

  const _ModelBrowserDialog({
    required this.service,
    required this.downloads,
    required this.installedIds,
    this.purposes,
  });

  @override
  State<_ModelBrowserDialog> createState() => _ModelBrowserDialogState();
}

class _ModelBrowserDialogState extends State<_ModelBrowserDialog> {
  List<HuggingFaceModelEntry>? _catalog;
  late Set<String> _installedIds = widget.installedIds;
  StreamSubscription<HuggingFaceModelEntry>? _completed;
  StreamSubscription<void>? _registryChanged;

  @override
  void initState() {
    super.initState();
    widget.downloads.addListener(_refresh);
    _registryChanged = widget.service.onInstalledModelsChanged.listen((_) {
      if (mounted) {
        setState(
          () => _installedIds = widget.service
              .getManagedModels()
              .map((m) => m.catalogId)
              .toSet(),
        );
      }
    });
    _completed = widget.downloads.onCompleted.listen((entry) {
      if (mounted) setState(() => _installedIds = {..._installedIds, entry.id});
    });
    widget.service
        .fetchModelCatalog(forceRefresh: true, includeSubtitleModels: true)
        .then((catalog) {
          if (mounted) setState(() => _catalog = catalog);
        });
  }

  @override
  void dispose() {
    widget.downloads.removeListener(_refresh);
    _completed?.cancel();
    _registryChanged?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// CB Agent's chat models, or the subtitle pipeline's speech and translation
  /// models: two different jobs, so one installer never lists both.
  bool get _forAgent =>
      widget.purposes?.contains(LocalModelPurpose.chat) ?? true;

  List<LocalModelPurpose> get _jobPurposes => _forAgent
      ? const [LocalModelPurpose.chat]
      : [
          for (final purpose in const [
            LocalModelPurpose.speech,
            LocalModelPurpose.translation,
          ])
            if (widget.purposes?.contains(purpose) ?? true) purpose,
        ];

  bool _isRecommended(HuggingFaceModelEntry entry) =>
      entry.purpose == LocalModelPurpose.chat
      ? entry.id == widget.service.pinnedModel.id
      : SubtitleModelCatalog.profiles[entry.id]?.recommended ?? false;

  Widget _tile(HuggingFaceModelEntry entry, {required double width}) =>
      _ModelCatalogTile(
        entry: entry,
        isRecommended: _isRecommended(entry),
        isInstalled: _installedIds.contains(entry.id),
        download: widget.downloads[entry.id],
        // Strengths and trade-offs side by side once each column fits a line.
        notesInColumns: width - 2 * _ModelCatalogTile.padding >= 520,
        onInstall: () => widget.downloads.start(entry),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final purposes = _jobPurposes;
    final catalog = _catalog
        ?.where((e) => purposes.contains(e.purpose))
        .toList();

    // Nearly the whole window: models are compared by their notes, which
    // need room. AlertDialog pads its content by 24 on each side, and its
    // title and actions take about 150 of the height.
    const inset = CbSpacing.xl;
    final screen = MediaQuery.sizeOf(context);
    final width = (screen.width - 2 * inset - 48).clamp(280.0, 1480.0);
    final height = (screen.height - 2 * inset - 150).clamp(280.0, 1100.0);
    final twoColumns = width >= 960;

    final Widget body;
    if (catalog == null) {
      body = const Center(child: CbLoadingText());
    } else if (catalog.isEmpty) {
      body = Center(child: Text(l.noModelsFound));
    } else if (_forAgent) {
      body = _agentModels(catalog, width, twoColumns);
    } else {
      body = _subtitleModels(context, catalog, purposes, width, twoColumns);
    }

    return AlertDialog(
      insetPadding: const EdgeInsets.all(inset),
      title: Row(
        children: [
          Icon(
            _forAgent
                ? PhosphorIconsLight.chatCircleText
                : PhosphorIconsLight.subtitles,
            size: 24,
            color: colors.icon,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _forAgent ? l.installAgentModels : l.installSubtitleModels,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: width,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _scopeNote(context, l),
            const SizedBox(height: 16),
            Expanded(child: body),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.close),
        ),
      ],
    );
  }

  /// What these models are for, and what they are not for.
  Widget _scopeNote(BuildContext context, AppLocalizations l) {
    final colors = context.cbColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              PhosphorIconsLight.info,
              size: 18,
              color: colors.accent.text,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  _forAgent
                      ? l.agentModelsScopeHint
                      : l.subtitleModelsScopeHint,
                  style: TextStyle(fontSize: 14, color: colors.textPrimary),
                ),
                Text(
                  l.localModelBackgroundHint,
                  style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
                ),
                if (!_forAgent) ...[
                  Text(
                    l.aiModelPerformanceHint,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SpeechRankingButton(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One chat model per CB Agent: a single list, two cards a row when wide.
  Widget _agentModels(
    List<HuggingFaceModelEntry> catalog,
    double width,
    bool twoColumns,
  ) {
    if (!twoColumns) {
      return ListView.builder(
        itemCount: catalog.length,
        itemBuilder: (context, i) => _tile(catalog[i], width: width),
      );
    }
    const gap = 16.0;
    final column = (width - gap) / 2;
    return ListView.builder(
      itemCount: (catalog.length + 1) ~/ 2,
      itemBuilder: (context, row) {
        final left = catalog[row * 2];
        final right = row * 2 + 1 < catalog.length
            ? catalog[row * 2 + 1]
            : null;
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _tile(left, width: column)),
              const SizedBox(width: gap),
              Expanded(
                child: right == null
                    ? const SizedBox.shrink()
                    : _tile(right, width: column),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The subtitle pipeline's two steps, side by side when wide.
  Widget _subtitleModels(
    BuildContext context,
    List<HuggingFaceModelEntry> catalog,
    List<LocalModelPurpose> purposes,
    double width,
    bool twoColumns,
  ) {
    List<HuggingFaceModelEntry> of(LocalModelPurpose purpose) =>
        catalog.where((e) => e.purpose == purpose).toList()
          ..sort(SubtitleModelCatalog.compare);
    if (!twoColumns || purposes.length < 2) {
      final rows = <Object>[
        for (final purpose in purposes) ...[purpose, ...of(purpose)],
      ];
      return ListView.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final row = rows[i];
          return row is LocalModelPurpose
              ? _StepHeading(purpose: row, first: i == 0)
              : _tile(row as HuggingFaceModelEntry, width: width);
        },
      );
    }
    const gap = 32.0;
    final column = (width - gap * (purposes.length - 1)) / purposes.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, purpose) in purposes.indexed) ...[
          if (i > 0)
            VerticalDivider(
              width: gap,
              thickness: 1,
              color: context.cbColors.strokeSubtle,
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StepHeading(purpose: purpose, first: true),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final entries = of(purpose);
                      return ListView.builder(
                        itemCount: entries.length,
                        itemBuilder: (context, j) =>
                            _tile(entries[j], width: column),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

IconData _purposeIcon(LocalModelPurpose purpose) => switch (purpose) {
  LocalModelPurpose.chat => PhosphorIconsLight.chatCircleText,
  LocalModelPurpose.speech => PhosphorIconsLight.microphone,
  LocalModelPurpose.translation => PhosphorIconsLight.translate,
};

/// Heads one step of the subtitle pipeline in the subtitle installer.
class _StepHeading extends StatelessWidget {
  final LocalModelPurpose purpose;
  final bool first;

  const _StepHeading({required this.purpose, required this.first});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final (title, hint) = switch (purpose) {
      LocalModelPurpose.speech => (
        l.subtitleSpeechStep,
        l.subtitleSpeechStepHint,
      ),
      LocalModelPurpose.translation => (
        l.subtitleTranslateStep,
        l.subtitleTranslateStepHint,
      ),
      LocalModelPurpose.chat => (modelPurposeLabel(l, purpose), null),
    };
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 20, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.fill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(_purposeIcon(purpose), size: 18, color: colors.icon),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: CbTypography.headingSm.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                if (hint != null)
                  Text(
                    hint,
                    style: TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelCatalogTile extends StatelessWidget {
  final HuggingFaceModelEntry entry;
  final bool isRecommended;
  final bool isInstalled;
  final LocalModelDownload? download;
  final VoidCallback onInstall;

  /// Strengths and trade-offs in two columns instead of one under the other.
  final bool notesInColumns;

  static const double padding = 16;

  const _ModelCatalogTile({
    required this.entry,
    required this.isRecommended,
    required this.isInstalled,
    required this.download,
    required this.onInstall,
    required this.notesInColumns,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;
    final download = this.download;
    final downloading = download != null && !download.failed;

    final Widget action;
    if (isInstalled) {
      action = _badge(context, l.localModelInstalledBadge);
    } else if (downloading) {
      final progress = download.progress;
      action = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (progress == null)
            CbLoadingText(text: context.tr.laDownloading)
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    value: progress,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(progress * 100).toInt()}%',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          Text(download.speedLabel, style: theme.textTheme.bodySmall),
        ],
      );
    } else if (!entry.compatible) {
      action = OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(PhosphorIconsLight.warningCircle, size: 14),
        label: Text(context.tr.laRuntimePending),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          minimumSize: Size.zero,
        ),
      );
    } else {
      action = FilledButton.tonalIcon(
        key: ValueKey('local-ai-install-${entry.id}'),
        onPressed: onInstall,
        icon: const Icon(PhosphorIconsLight.downloadSimple, size: 14),
        label: Text(download?.failed == true ? l.retry : l.installModel),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          minimumSize: Size.zero,
        ),
      );
    }

    final colors = context.cbColors;
    final notes = localModelNotes[entry.id];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isRecommended ? colors.accent.text : colors.strokeSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.fill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _purposeIcon(entry.purpose),
                  size: 20,
                  color: colors.icon,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.displayName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (isRecommended)
                          _badge(context, l.localModelRecommended),
                        if (entry.sizeBytes != null)
                          _buildChip(context, _formatBytes(entry.sizeBytes!)),
                        if (entry.license != null)
                          _buildChip(context, entry.license!),
                        if (!entry.compatible)
                          _buildChip(context, context.tr.laRequiresGguf),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              action,
            ],
          ),
          if (entry.purpose != LocalModelPurpose.chat) ...[
            const SizedBox(height: 12),
            SubtitleModelPerformance(modelId: entry.id),
            if (SubtitleModelCatalog.projectors.containsKey(entry.id))
              Text(l.aiSpeechRuntime),
          ],
          if (entry.description != null) ...[
            const SizedBox(height: 12),
            Text(
              entry.description!,
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (notes != null) ...[
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final pros = _noteList(
                  context,
                  notes.pros,
                  PhosphorIconsLight.checkCircle,
                  colors.status.success,
                );
                final cons = _noteList(
                  context,
                  notes.cons,
                  PhosphorIconsLight.warningCircle,
                  colors.status.warning,
                );
                return notesInColumns
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: pros),
                          const SizedBox(width: 20),
                          Expanded(child: cons),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [pros, const SizedBox(height: 8), cons],
                      );
              },
            ),
          ],
          if (download != null && download.failed) ...[
            const SizedBox(height: 10),
            Text(
              '${context.tr.laInstallFailed}: ${download.error}',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  /// Strengths or trade-offs, one short line each behind a status icon.
  Widget _noteList(
    BuildContext context,
    List<String> notes,
    IconData icon,
    Color color,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      for (final note in notes)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                note,
                style: TextStyle(
                  fontSize: 13,
                  color: context.cbColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
    ],
  );

  Widget _badge(BuildContext context, String label) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildChip(BuildContext context, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// =============================================================================
// Background download row
// =============================================================================

/// A model downloading in the background, or one whose download failed.
class _DownloadTile extends StatelessWidget {
  final LocalModelDownload download;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  const _DownloadTile({
    required this.download,
    required this.onCancel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.cbColors;
    final l = AppLocalizations.of(context)!;
    final progress = download.progress;
    final failed = download.failed;

    return CbSurface(
      padding: const EdgeInsets.all(CbSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: CbSpacing.sm,
        children: [
          Row(
            spacing: CbSpacing.sm,
            children: [
              Icon(
                failed
                    ? PhosphorIconsLight.warningCircle
                    : PhosphorIconsLight.downloadSimple,
                size: CbSizes.iconLg,
                color: failed ? colors.status.danger : colors.icon,
              ),
              Expanded(
                child: Text(
                  failed
                      ? '${context.tr.laInstallFailed}: ${download.entry.displayName}'
                      : l.localModelDownloading(download.entry.displayName),
                  style: CbTypography.label,
                ),
              ),
              if (failed) CbButton(label: l.retry, onPressed: onRetry),
              CbButton.icon(
                icon: PhosphorIconsLight.x,
                tooltip: failed ? l.dismiss : l.cancel,
                onPressed: onCancel,
              ),
            ],
          ),
          if (failed)
            Text(
              download.error!,
              style: CbTypography.bodySm.copyWith(color: colors.status.danger),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            )
          else ...[
            LinearProgressIndicator(
              value: progress,
              minHeight: CbSpacing.xs,
              borderRadius: CbRadii.smAll,
            ),
            Text(
              [
                download.progressLabel,
                download.totalBytes > 0
                    ? '${_formatBytes(download.downloadedBytes)} / ${_formatBytes(download.totalBytes)}'
                    : _formatBytes(download.downloadedBytes),
              ].join(' · '),
              style: CbTypography.bodySm.copyWith(color: colors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  const gb = 1024 * 1024 * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
}

// =============================================================================
// Move models progress dialog
// =============================================================================

class _MoveModelsProgressDialog extends StatefulWidget {
  final LocalAiAdvisorService service;

  const _MoveModelsProgressDialog({required this.service});

  @override
  State<_MoveModelsProgressDialog> createState() =>
      _MoveModelsProgressDialogState();
}

class _MoveModelsProgressDialogState extends State<_MoveModelsProgressDialog> {
  ModelMoveProgress? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startMove();
  }

  Future<void> _startMove() async {
    try {
      await widget.service.moveInstalledModelsToStorage(
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.localAiModelsMoved),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  static String _formatBytes(int bytes) {
    const gb = 1024 * 1024 * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context)!;

    if (_error != null) {
      return AlertDialog(
        title: Text(l.localAiMoveModelsFailed),
        content: Text(_error!),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.close),
          ),
        ],
      );
    }

    final progress = _progress;
    final hasTotal = progress != null && progress.totalBytes > 0;
    final percent = hasTotal ? (progress.progress * 100).toInt() : 0;

    return AlertDialog(
      title: Text(l.localAiMovingModels),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (progress?.currentModelName != null)
              Text(
                progress!.currentModelName!,
                style: const TextStyle(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: hasTotal ? progress.progress : null,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  progress == null
                      ? '…'
                      : '$percent% · ${progress.movedModels + (progress.isComplete ? 0 : 1)}/${progress.totalModels}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
                if (hasTotal)
                  Text(
                    '${_formatBytes(progress.movedBytes)} / ${_formatBytes(progress.totalBytes)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Reuses the Settings model manager from a standalone video/PiP window.
/// [subtitleOnly] hides chat models, which the player never uses.
Future<void> showLocalModelManagerDialog(
  BuildContext context, {
  bool subtitleOnly = false,
}) => CbDialog.show<void>(
  context: context,
  dialog: CbDialog(
    title: context.tr.aiSubtitleManage,
    content: SizedBox(
      width: double.infinity,
      child: LocalAiAdvisorSettingsSection(
        compact: true,
        purposes: subtitleOnly
            ? const {LocalModelPurpose.speech, LocalModelPurpose.translation}
            : null,
        buildSectionCard:
            ({required title, required icon, required children}) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
        buildCompactSettingTile:
            ({
              required title,
              required subtitle,
              required icon,
              trailing,
              onTap,
            }) => ListTile(
              title: Text(title),
              subtitle: Text(subtitle),
              leading: Icon(icon),
              trailing: trailing,
              onTap: onTap,
            ),
      ),
    ),
  ),
);
