import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

/// Service for capturing tab thumbnails
class TabThumbnailService {
  /// Capture screenshot from RepaintBoundary
  static Future<Uint8List?> captureTabThumbnail(GlobalKey key) async {
    try {
      // Get the RenderRepaintBoundary
      final RenderRepaintBoundary? boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;

      if (boundary == null) {
        debugPrint('TabThumbnailService: RepaintBoundary not found');
        return null;
      }

      // Capture the image with reduced quality for smaller file size
      final ui.Image image = await boundary.toImage(pixelRatio: 0.5);

      // Convert to byte data
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData == null) {
        debugPrint('TabThumbnailService: Failed to convert image to bytes');
        return null;
      }

      final Uint8List pngBytes = byteData.buffer.asUint8List();

      debugPrint(
        'TabThumbnailService: Captured thumbnail (${pngBytes.length} bytes)',
      );
      return pngBytes;
    } catch (e) {
      debugPrint('TabThumbnailService: Error capturing thumbnail: $e');
      return null;
    }
  }
}
