import 'package:material_ui/material_ui.dart';
import 'skeleton.dart';
import 'file_loading_skeleton.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';

/// Unified helper class for skeleton loading across all platforms
/// Provides consistent skeleton UI for files, albums, videos, and thumbnails
/// Automatically adapts to mobile/desktop environments
class SkeletonHelper {
  static Widget files({
    required ViewMode viewMode,
    int gridZoomLevel = 4,
    int itemCount = 12,
    bool layoutKnown = true,
    bool singleColumn = false,
    bool drives = false,
  }) => FileLoadingSkeleton(
    viewMode: viewMode,
    gridZoomLevel: gridZoomLevel,
    itemCount: itemCount,
    layoutKnown: layoutKnown,
    singleColumn: singleColumn,
    drives: drives,
  );

  /// File rows follow the platform's List layout and stay flat.
  ///
  /// Parameters:
  /// - [itemCount]: Number of skeleton items to show (default: 12)
  /// - [wrapInCardOnDesktop]: Whether to wrap in Card on desktop (default: true)
  static Widget fileList({
    int itemCount = 12,
    bool wrapInCardOnDesktop = true,
  }) {
    return files(viewMode: ViewMode.list, itemCount: itemCount);
  }

  /// File tiles use the same zoom geometry as the loaded grid.
  ///
  /// Parameters:
  /// - [crossAxisCount]: Number of columns in grid (default: 3)
  /// - [itemCount]: Number of skeleton items to show (default: 12)
  static Widget fileGrid({int crossAxisCount = 3, int itemCount = 12}) {
    return files(
      viewMode: ViewMode.grid,
      gridZoomLevel: crossAxisCount,
      itemCount: itemCount,
    );
  }

  /// Create an album list skeleton
  /// Automatically wraps in Card on desktop for elevated appearance
  ///
  /// Parameters:
  /// - [itemCount]: Number of skeleton items to show (default: 12)
  /// - [wrapInCardOnDesktop]: Whether to wrap in Card on desktop (default: true)
  static Widget albumList({
    int itemCount = 12,
    bool wrapInCardOnDesktop = true,
  }) {
    return Skeleton(
      type: SkeletonType.albumList,
      itemCount: itemCount,
      isAlbum: true,
      wrapInCardOnDesktop: wrapInCardOnDesktop,
    );
  }

  /// Create an album grid skeleton
  /// Consistent across mobile and desktop platforms
  ///
  /// Parameters:
  /// - [crossAxisCount]: Number of columns in grid (default: 3)
  /// - [itemCount]: Number of skeleton items to show (default: 12)
  static Widget albumGrid({int crossAxisCount = 3, int itemCount = 12}) {
    return Skeleton(
      type: SkeletonType.albumGrid,
      crossAxisCount: crossAxisCount,
      itemCount: itemCount,
      isAlbum: true,
    );
  }

  /// Create a single skeleton box for thumbnails, images, etc.
  /// Perfect for loading states of individual items
  ///
  /// Parameters:
  /// - [width]: Width of the skeleton box
  /// - [height]: Height of the skeleton box
  /// - [borderRadius]: Custom border radius (default: 8px)
  static Widget box({
    double? width,
    double? height,
    BorderRadius? borderRadius,
  }) {
    return Skeleton(
      type: SkeletonType.single,
      width: width,
      height: height,
      borderRadius: borderRadius,
    );
  }

  /// Create a responsive skeleton that adapts to view mode
  /// Automatically switches between grid and list layouts
  /// Wraps in Card on desktop for list view
  ///
  /// Parameters:
  /// - [isGridView]: Whether to show grid or list skeleton
  /// - [isAlbum]: Whether this is for album content (default: false)
  /// - [crossAxisCount]: Number of columns for grid view (default: 3)
  /// - [itemCount]: Number of skeleton items to show (default: 12)
  /// - [wrapInCardOnDesktop]: Whether to wrap list items in Card on desktop (default: true)
  static Widget responsive({
    required bool isGridView,
    bool isAlbum = false,
    int? crossAxisCount,
    int itemCount = 12,
    bool wrapInCardOnDesktop = true,
  }) {
    if (isGridView) {
      return isAlbum
          ? albumGrid(crossAxisCount: crossAxisCount ?? 3, itemCount: itemCount)
          : fileGrid(crossAxisCount: crossAxisCount ?? 3, itemCount: itemCount);
    } else {
      return isAlbum
          ? albumList(
              itemCount: itemCount,
              wrapInCardOnDesktop: wrapInCardOnDesktop,
            )
          : fileList(
              itemCount: itemCount,
              wrapInCardOnDesktop: wrapInCardOnDesktop,
            );
    }
  }
}
