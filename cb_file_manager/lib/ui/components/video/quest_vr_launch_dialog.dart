import 'package:cb_file_manager/config/translation_helper.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/media/vr_video_shader.dart';
import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/utils/route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Picks the layout for a video and opens it in the immersive Quest player.
/// See docs/features/13-meta-quest.md.
class QuestVrLaunchDialog {
  const QuestVrLaunchDialog._();

  static String layoutLabel(BuildContext context, VrProjectionMode mode) =>
      switch (mode) {
        VrProjectionMode.off => context.tr.questVrFlat2d,
        VrProjectionMode.sbsMono => context.tr.questVrFlatSbs,
        VrProjectionMode.ouMono => context.tr.questVrFlatTb,
        VrProjectionMode.vr180Sbs => 'VR 180° Side-by-Side (SBS)',
        VrProjectionMode.vr180Ou => 'VR 180° Over-Under (OU)',
        VrProjectionMode.vr360Mono => 'VR 360° Mono',
        VrProjectionMode.vr360Sbs => 'VR 360° Side-by-Side (SBS)',
        VrProjectionMode.vr360Ou => 'VR 360° Over-Under (OU)',
      };

  /// [initialMode] defaults to the layout guessed from [fileName].
  /// [beforeLaunch] runs right before the switch, e.g. to pause a player.
  static Future<void> show(
    BuildContext context, {
    required QuestVrSource? source,
    required String fileName,
    VrProjectionMode? initialMode,
    Duration position = Duration.zero,
    VoidCallback? beforeLaunch,
  }) async {
    if (source == null) {
      AppToast.error(context, context.tr.questVrUnsupportedSource);
      return;
    }
    final mode = await _pickMode(
      context,
      initialMode ?? VrVideoShader.detectHintFromFileName(fileName),
      context.tr.questVrControlsHint,
    );
    if (mode == null || !context.mounted) return;
    beforeLaunch?.call();
    final started = await QuestPlatform.launchVrVideo(
      source,
      QuestVrLayout.fromProjectionMode(mode),
      position: position,
    );
    if (!started && context.mounted) {
      AppToast.error(context, context.tr.questVrLaunchFailed);
    }
  }

  /// Windows: plays [source] (a file path or URL) in a PC VR headset through
  /// Quest Link / Air Link, in the app's VR mode. Problems found later, such
  /// as a headset that never connects, are reported on [context].
  static Future<void> showForLink(
    BuildContext context, {
    required String source,
    required String fileName,
    VrProjectionMode? initialMode,
    Duration position = Duration.zero,
    VoidCallback? beforeLaunch,
  }) async {
    final mode = await _pickMode(
      context,
      initialMode ?? VrVideoShader.detectHintFromFileName(fileName),
      context.tr.linkVrHint,
    );
    if (mode == null || !context.mounted) return;
    beforeLaunch?.call();
    final tr = context.tr;
    // The app is already in the headset: play there, in the same session.
    if (LinkVrPanel.instance.play(
      source: source,
      layout: QuestVrLayout.fromProjectionMode(mode),
      position: position,
      title: fileName,
    )) {
      return;
    }
    LinkVrResult? result;
    try {
      result = await LinkVrPlayer.play(
        source: source,
        layout: QuestVrLayout.fromProjectionMode(mode),
        position: position,
        title: fileName,
        waitingText: tr.linkVrWaiting,
        playingText: tr.linkVrPlaying,
      );
    } catch (e) {
      debugPrint('VR mode failed to start: $e');
      result = LinkVrResult.error;
    }
    final message = switch (result) {
      null || LinkVrResult.ok => null,
      LinkVrResult.noRuntime => tr.linkVrNoRuntime,
      LinkVrResult.noHeadset => tr.linkVrNoHeadset,
      LinkVrResult.videoFailed => tr.linkVrVideoFailed,
      _ => tr.linkVrStartFailed,
    };
    if (message != null && context.mounted) AppToast.error(context, message);
  }

  /// The layout picker; null when cancelled.
  static Future<VrProjectionMode?> _pickMode(
    BuildContext context,
    VrProjectionMode initialMode,
    String hint,
  ) async {
    var mode = initialMode;
    final launch = await RouteUtils.showAcrylicDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(dialogContext.tr.questPlayInVr),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CbSelect<VrProjectionMode>(
                  label: dialogContext.tr.questVrLayout,
                  value: mode,
                  expand: true,
                  items: [
                    for (final value in VrProjectionMode.values)
                      CbSelectItem(
                        value: value,
                        label: layoutLabel(dialogContext, value),
                      ),
                  ],
                  onChanged: (value) => setDialogState(() => mode = value),
                ),
                const SizedBox(height: 12),
                Text(hint, style: Theme.of(dialogContext).textTheme.bodySmall),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.tr.cancel),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              icon: const Icon(PhosphorIconsLight.goggles, size: 18),
              label: Text(dialogContext.tr.questOpenInHeadset),
            ),
          ],
        ),
      ),
    );
    return launch == true ? mode : null;
  }
}
