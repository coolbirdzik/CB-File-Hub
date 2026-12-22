import 'package:cb_file_manager/config/translation_helper.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/media/vr_video_shader.dart';
import 'package:cb_file_manager/services/quest/link_vr_detection.dart';
import 'package:cb_file_manager/services/quest/link_vr_mode_history.dart';
import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/components/common/link_vr_controls.dart';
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
      mode.layout,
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
    LinkVrPlayback? playback,
    ValueChanged<Duration>? onReturn,
    VrProjectionMode? initialMode,
    Duration position = Duration.zero,
    VoidCallback? beforeLaunch,
  }) async {
    final history = await LinkVrModeHistory.read(source);
    final detected = await LinkVrDetection.detect(source, fileName);
    if (!context.mounted) return;
    final mode = await _pickMode(
      context,
      initialMode,
      context.tr.linkVrHint,
      detected: detected,
      saved: history.saved,
      last: history.last,
    );
    if (mode == null || !context.mounted) return;
    if (mode != detected || history.saved != null) {
      await LinkVrModeHistory.save(source, mode == detected ? null : mode.mode);
      if (!context.mounted) return;
    }
    beforeLaunch?.call();
    final tr = context.tr;
    // The app is already in the headset: play there, in the same session.
    if (LinkVrPanel.instance.play(
      source: source,
      playback: playback,
      onReturn: onReturn,
      layout: mode.layout,
      detection: mode,
      position: position,
      title: fileName,
    )) {
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final panel = LinkVrPanel.instance;
    panel.setMenuLabels(linkVrMenuLabels(context));
    final direct = LinkVrDirectVideo(
      source: source,
      title: fileName,
      position: position,
      layout: mode.layout,
      detection: mode,
      playback: playback,
      onReturn: onReturn,
      waitingText: tr.linkVrWaiting,
      playingText: tr.linkVrPlaying,
      showRemote: () => LinkVrRemoteScreen.show(navigator),
    );
    LinkVrResult? result;
    try {
      if (panel.isActive) return; // still waiting for the headset
      result = await panel.start(video: direct);
      // Keep video, native transport and subtitles available on machines
      // where Windows Graphics Capture cannot open this window.
      if (result == LinkVrResult.graphics && navigator.mounted) {
        result = await LinkVrPlayer.play(
          source: source,
          playback: playback,
          onReturn: onReturn,
          layout: direct.layout,
          detectStereo: mode.sample,
          initialMode: mode.mode,
          position: position,
          title: fileName,
          waitingText: direct.waitingText,
          playingText: direct.playingText,
        );
      }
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
  static Future<LinkVrDetection?> _pickMode(
    BuildContext context,
    VrProjectionMode? initialMode,
    String hint, {
    LinkVrDetection? detected,
    LinkVrVideoMode? saved,
    LinkVrVideoMode? last,
  }) async {
    final choices = [
      for (final value in VrProjectionMode.values)
        (
          label: layoutLabel(context, value),
          detection: LinkVrDetection(
            LinkVrVideoMode.of(QuestVrLayout.fromProjectionMode(value)),
          ),
        ),
      if (detected != null)
        (
          label: 'VR 180° Mono',
          detection: const LinkVrDetection(
            LinkVrVideoMode(projection: QuestVrProjection.sphere180),
          ),
        ),
    ];
    int? restored;
    if (detected != null) {
      String labelFor(QuestVrLayout layout) => choices
          .firstWhere((choice) => choice.detection.layout == layout)
          .label;
      final previous = saved ?? last;
      if (previous != null) {
        final choice = LinkVrDetection(previous);
        if (saved != null) restored = choices.length;
        choices.add((
          label: '${context.tr.previous} · ${labelFor(choice.layout)}',
          detection: choice,
        ));
      }
      choices.add((
        label: detected.sample && detected.layout == QuestVrLayout.flat2d
            ? context.tr.linkVrAuto
            : '${context.tr.linkVrAuto} · ${labelFor(detected.layout)}',
        detection: detected,
      ));
    }
    var mode = restored ?? initialMode?.index ?? choices.length - 1;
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
                CbSelect<int>(
                  label: dialogContext.tr.questVrLayout,
                  value: mode,
                  expand: true,
                  items: [
                    for (var value = 0; value < choices.length; value++)
                      CbSelectItem(value: value, label: choices[value].label),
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
    return launch == true ? choices[mode].detection : null;
  }
}
