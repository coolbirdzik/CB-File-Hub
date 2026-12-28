import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as pathlib;

/// Shared utilities for video player: duration formatting, path, and BoxFit.
class VideoPlayerUtils {
  VideoPlayerUtils._();

  /// Format duration as H:MM:SS when hours > 0, otherwise MM:SS.
  /// Used by video player controls and PiP overlay.
  static String formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${twoDigits(minutes)}:${twoDigits(seconds)}';
    }
    return '${twoDigits(minutes)}:${twoDigits(seconds)}';
  }

  /// Get file extension from path (e.g. ".mp4").
  static String extensionFromPath(String path) {
    final name = pathlib.basename(path);
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex == -1) return '';
    return name.substring(dotIndex).toLowerCase();
  }

  /// Map scale mode string to [BoxFit].
  static BoxFit getBoxFitFromString(String scaleMode) {
    switch (scaleMode) {
      case 'cover':
        return BoxFit.cover;
      case 'contain':
        return BoxFit.contain;
      case 'fill':
        return BoxFit.fill;
      case 'fitWidth':
        return BoxFit.fitWidth;
      case 'fitHeight':
        return BoxFit.fitHeight;
      case 'none':
        return BoxFit.none;
      case 'scaleDown':
        return BoxFit.scaleDown;
      default:
        return BoxFit.contain;
    }
  }
}
