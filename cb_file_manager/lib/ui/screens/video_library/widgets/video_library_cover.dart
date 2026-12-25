import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Displays a video library cover image, falling back to a tinted gradient
/// placeholder (with an optional label) when no cover is set or the image
/// file cannot be loaded.
class VideoLibraryCover extends StatelessWidget {
  final String? coverImagePath;
  final IconData placeholderIcon;
  final Color accentColor;
  final String? placeholderLabel;

  const VideoLibraryCover({
    super.key,
    required this.coverImagePath,
    required this.placeholderIcon,
    required this.accentColor,
    this.placeholderLabel,
  });

  @override
  Widget build(BuildContext context) {
    final coverPath = coverImagePath;
    if (coverPath != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // Group nearby widths so resizing a desktop window reuses decodes.
          final pixels =
              constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
          return Image.file(
            File(coverPath),
            cacheWidth: pixels.isFinite && pixels > 0
                ? (pixels / 64).ceil() * 64
                : null,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _buildPlaceholder(context),
          );
        },
      );
    }
    return _buildPlaceholder(context);
  }

  Widget _buildPlaceholder(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              accentColor.withValues(alpha: 0.28),
              cs.surfaceContainerHigh,
            ),
            Color.alphaBlend(
              accentColor.withValues(alpha: 0.10),
              cs.surfaceContainer,
            ),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              placeholderIcon,
              size: 40,
              color: accentColor.withValues(alpha: 0.8),
            ),
            if (placeholderLabel != null) ...[
              const SizedBox(height: 8),
              Text(
                placeholderLabel!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
