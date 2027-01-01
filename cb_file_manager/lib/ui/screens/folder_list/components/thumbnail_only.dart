import 'package:material_ui/material_ui.dart';
import 'dart:io'; // Import dart:io for FileSystemEntity
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/ui/widgets/thumbnail_loader.dart';
import 'package:cb_file_manager/helpers/files/file_type_registry.dart';
import 'package:cb_file_manager/helpers/files/file_icon_helper.dart';
import 'package:path/path.dart' as p;
import 'subtitle_thumbnail_badge.dart';

/// A widget that displays only the thumbnail of a file item.
/// This widget is designed to be constant and not rebuild on selection changes.
class ThumbnailOnly extends StatefulWidget {
  final FileSystemEntity file;
  final double iconSize;

  const ThumbnailOnly({super.key, required this.file, this.iconSize = 48.0});

  @override
  State<ThumbnailOnly> createState() => _ThumbnailOnlyState();
}

class _ThumbnailOnlyState extends State<ThumbnailOnly>
    with AutomaticKeepAliveClientMixin {
  late Future<Widget> _iconFuture;

  @override
  bool get wantKeepAlive {
    final extension = p.extension(widget.file.path).toLowerCase();
    // Let the sliver recycle video tiles outside its cache extent.
    return FileTypeRegistry.getCategory(extension) == FileCategory.image;
  }

  @override
  void initState() {
    super.initState();
    // Initialize the icon future for non-media files
    final extension = p.extension(widget.file.path).toLowerCase();
    final category = FileTypeRegistry.getCategory(extension);
    final isVideo = category == FileCategory.video;
    final isImage = category == FileCategory.image;

    if (!isVideo && !isImage && widget.file is File) {
      _iconFuture = FileIconHelper.getIconForFile(
        widget.file as File,
        size: widget.iconSize,
      );
    }
  }

  @override
  void didUpdateWidget(ThumbnailOnly oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.file.path != oldWidget.file.path ||
        widget.iconSize != oldWidget.iconSize) {
      final extension = p.extension(widget.file.path).toLowerCase();
      final category = FileTypeRegistry.getCategory(extension);
      final isVideo = category == FileCategory.video;
      final isImage = category == FileCategory.image;

      if (!isVideo && !isImage && widget.file is File) {
        _iconFuture = FileIconHelper.getIconForFile(
          widget.file as File,
          size: widget.iconSize,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    final extension = p.extension(widget.file.path).toLowerCase();
    final category = FileTypeRegistry.getCategory(extension);
    final isVideo = category == FileCategory.video;
    final isImage = category == FileCategory.image;
    final genericIcon = FileTypeRegistry.getIcon(extension);

    // For non-media files, show icon directly (Windows Explorer style - no background/border)
    if (!isVideo && !isImage && widget.file is File) {
      return RepaintBoundary(
        child: Center(
          child:
              FileIconHelper.getCachedIconForFile(
                widget.file as File,
                size: widget.iconSize.ceil(),
              ) ??
              FutureBuilder<Widget>(
                future: _iconFuture,
                builder: (context, snapshot) {
                  if (snapshot.hasData) {
                    return snapshot.data!;
                  }
                  // Show generic icon while loading
                  return Icon(
                    genericIcon,
                    size: widget.iconSize,
                    color: Theme.of(context).colorScheme.secondary,
                  );
                },
              ),
        ),
      );
    }

    // For media files (video/image), use ThumbnailLoader with no border radius
    return ValueListenableBuilder<FileThumbnailFitMode>(
      valueListenable: UserPreferences.instance.fileThumbnailFitMode,
      builder: (context, fitMode, _) => RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ThumbnailLoader(
              key: ValueKey('thumb-loader-${widget.file.path}'),
              filePath: widget.file.path,
              isVideo: isVideo,
              isImage: isImage,
              keepAlive: !isVideo,
              width: double.infinity,
              height: double.infinity,
              fit: fitMode == FileThumbnailFitMode.contain
                  ? BoxFit.contain
                  : BoxFit.cover,
              isPriority:
                  false, // Don't mark all as priority to reduce concurrent loads
              borderRadius: BorderRadius.circular(0),
              showLoadingIndicator: true,
            ),
            if (isVideo)
              Positioned(
                right: 4,
                bottom: 4,
                child: SubtitleThumbnailBadge(videoPath: widget.file.path),
              ),
          ],
        ),
      ),
    );
  }
}
