import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../../core/service_locator.dart';
import '../../helpers/core/user_preferences.dart';
import '../../services/quest/link_vr_detection.dart';
import '../../services/quest/link_vr_panel.dart';
import '../../services/windowing/video_window_service.dart';
import '../screens/media_gallery/video_player_full_screen.dart';
import 'app_busy_cursor.dart';

/// Opens the built-in video player, honouring the desktop
/// "open the player in a new window" preference.
class VideoPlaybackLauncher {
  VideoPlaybackLauncher._();

  /// [onClosed] runs when the player is dismissed (in-window mode) or right
  /// after the separate window was launched (new-window mode).
  ///
  /// [inNewWindow] skips the preference read when the caller already has it.
  static Future<void> open(
    BuildContext context, {
    File? file,
    String? contentUri,
    VoidCallback? onClosed,
    bool forceNewWindow = false,
    bool? inNewWindow,
  }) async {
    assert(file != null || (contentUri != null && contentUri.isNotEmpty));

    // VR mode shows this window in a headset: play the video there, where
    // the user is looking, instead of in a window they cannot see.
    if (file != null && LinkVrPanel.instance.isActive) {
      final name = p.basename(file.path);
      final detected = await LinkVrDetection.forPlayback(file.path, name);
      if (!context.mounted) return;
      if (LinkVrPanel.instance.play(
        source: file.path,
        layout: detected.layout,
        detection: detected,
        title: name,
      )) {
        onClosed?.call();
        return;
      }
    }

    if (file != null && VideoWindowService.isSupported) {
      // Independent lookups: issue them together rather than one round trip
      // after another before the player can be reused or spawned.
      final (useNewWindow, parentIsMaximized, parentWindowId) = await (
        inNewWindow != null
            ? Future<bool>.value(inNewWindow)
            : locator<UserPreferences>().getOpenVideoInNewWindow().catchError(
                (_) => true,
              ),
        windowManager.isMaximized().catchError((_) => false),
        windowManager.getId().then<int?>((id) => id).catchError((_) => null),
      ).wait;

      if (useNewWindow || forceNewWindow) {
        final launched = await AppBusyCursor.run(
          () => VideoWindowService.openVideoWindow(
            file.path,
            reuseExisting: !forceNewWindow,
            initiallyMaximized: parentIsMaximized,
            parentWindowId: parentWindowId,
          ),
        );
        if (launched) {
          onClosed?.call();
          return;
        }
        // Falls through to the in-window player when spawning failed.
      }
    }

    if (!context.mounted) return;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            VideoPlayerFullScreen(file: file, contentUri: contentUri),
      ),
    );
    onClosed?.call();
  }
}
