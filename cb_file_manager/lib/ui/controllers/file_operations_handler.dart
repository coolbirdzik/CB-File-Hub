import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/design_system/cb_page_transitions.dart';
import 'package:cb_file_manager/helpers/files/archive_path_utils.dart';
import 'package:cb_file_manager/services/archive/archive_service.dart';
import 'package:cb_file_manager/core/service_locator.dart';
import 'package:cb_file_manager/helpers/core/filesystem_utils.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/image_viewer_screen.dart';
import 'package:cb_file_manager/ui/utils/video_playback_launcher.dart';
import 'package:cb_file_manager/ui/dialogs/open_with_dialog.dart';
import 'package:cb_file_manager/ui/dialogs/delete_confirmation_dialog.dart';
import 'package:cb_file_manager/helpers/files/external_app_helper.dart';
import 'package:cb_file_manager/helpers/media/video_thumbnail_helper.dart';
import 'package:cb_file_manager/ui/utils/app_busy_cursor.dart';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_bloc.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/components/common/delete_queued_toast.dart';
import 'package:cb_file_manager/ui/controllers/operation_progress_controller.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/bloc/selection/selection.dart';
import 'package:path/path.dart' as path;
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_event.dart';
import 'package:cb_file_manager/ui/utils/route.dart';
import 'package:cb_file_manager/ui/widgets/file_preview_pane.dart';
import 'package:cb_file_manager/design_system/primitives/cb_inline_rename.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../utils/torrent_open_actions.dart';

/// Handles file operations such as opening files with appropriate viewers
class FileOperationsHandler {
  static List<FileSystemEntity> _getNavigableItems(FolderListState state) {
    if (state.currentSearchTag != null || state.currentSearchQuery != null) {
      return List<FileSystemEntity>.from(state.searchResults);
    }

    final currentFilter = state.currentFilter;
    if (currentFilter != null && currentFilter.isNotEmpty) {
      return List<FileSystemEntity>.from(state.filteredFiles);
    }

    return [
      ...state.folders.whereType<FileSystemEntity>(),
      ...state.files.whereType<FileSystemEntity>(),
    ];
  }

  /// The item to focus once the focused [anchorPath] has been deleted: the
  /// nearest surviving item *before* it — to its left in a grid, above it in
  /// a list — so focus stays where the user was working. Only when nothing
  /// survives before it (the first item was deleted) does focus move forward.
  @visibleForTesting
  static String? computeNextFocusPathAfterDelete({
    required FolderListState state,
    required Set<String> pathsToDelete,
    String? anchorPath,
  }) {
    if (anchorPath == null || !pathsToDelete.contains(anchorPath)) {
      return null;
    }

    final items = _getNavigableItems(state);
    if (items.isEmpty) return null;

    final orderedPaths = items.map((e) => e.path).toList(growable: false);

    final int anchorIndex = orderedPaths.indexOf(anchorPath);
    if (anchorIndex < 0) return null;

    for (int i = anchorIndex - 1; i >= 0; i--) {
      final p = orderedPaths[i];
      if (!pathsToDelete.contains(p)) return p;
    }

    for (int i = anchorIndex + 1; i < orderedPaths.length; i++) {
      final p = orderedPaths[i];
      if (!pathsToDelete.contains(p)) return p;
    }

    return null;
  }

  static String _entityBaseName(FileSystemEntity entity) {
    final normalized = path.normalize(entity.path);
    final name = path.basename(normalized);
    return name.isEmpty ? normalized : name;
  }

  static SelectionState? _tryGetSelectionState(
    BuildContext context, {
    required SelectionBloc? selectionBloc,
  }) {
    if (selectionBloc != null) return selectionBloc.state;
    try {
      return context.read<SelectionBloc>().state;
    } catch (_) {
      return null;
    }
  }

  static void _tryRestoreSelectionAfterViewer(
    BuildContext context, {
    required SelectionState? snapshot,
    required SelectionBloc? selectionBloc,
  }) {
    if (snapshot == null) return;
    if (snapshot.allSelectedPaths.isEmpty) return;

    if (!context.mounted) return;

    final SelectionBloc bloc;
    try {
      bloc = selectionBloc ?? context.read<SelectionBloc>();
    } catch (_) {
      return;
    }

    final current = bloc.state;
    if (current.selectedFilePaths.length == snapshot.selectedFilePaths.length &&
        current.selectedFolderPaths.length ==
            snapshot.selectedFolderPaths.length &&
        current.selectedFilePaths.containsAll(snapshot.selectedFilePaths) &&
        current.selectedFolderPaths.containsAll(snapshot.selectedFolderPaths) &&
        current.lastSelectedPath == snapshot.lastSelectedPath) {
      return;
    }

    final List<String> filePaths = snapshot.selectedFilePaths.toList();
    final List<String> folderPaths = snapshot.selectedFolderPaths.toList();

    final last = snapshot.lastSelectedPath;
    if (last != null && snapshot.selectedFilePaths.contains(last)) {
      filePaths.remove(last);
      filePaths.add(last);
    } else if (last != null && snapshot.selectedFolderPaths.contains(last)) {
      folderPaths.remove(last);
      folderPaths.add(last);
    }

    bloc.add(
      SelectItemsInRect(
        folderPaths: folderPaths.toSet(),
        filePaths: filePaths.toSet(),
        isCtrlPressed: false,
        isShiftPressed: true,
      ),
    );
  }

  /// Handle delete operation - shows confirmation dialog and dispatches delete event
  static Future<void> handleDelete({
    required BuildContext context,
    required FolderListBloc folderListBloc,
    required List<String> selectedFiles,
    required List<String> selectedFolders,
    SelectionBloc? selectionBloc,
    String? focusedPath,
    required bool permanent,
    required VoidCallback onClearSelection,
    void Function(Set<String> deletedPaths, String? nextFocusPath)?
    onDeleteConfirmed,
  }) async {
    // Clone lists to avoid modifying the original lists from state
    final filesToDelete = List<String>.from(selectedFiles);
    final foldersToDelete = List<String>.from(selectedFolders);

    // If no selection, check focused item
    if (filesToDelete.isEmpty &&
        foldersToDelete.isEmpty &&
        focusedPath != null) {
      final focusedType = await FileSystemEntity.type(
        focusedPath,
        followLinks: false,
      );
      if (focusedType == FileSystemEntityType.directory) {
        foldersToDelete.add(focusedPath);
      } else {
        filesToDelete.add(focusedPath);
      }
    }

    if (filesToDelete.isEmpty && foldersToDelete.isEmpty) {
      return;
    }

    if (!context.mounted) return;
    final localizations = AppLocalizations.of(context);
    if (localizations == null) {
      return;
    }

    final stateBeforeDelete = folderListBloc.state;
    final pathsToDelete = <String>{...filesToDelete, ...foldersToDelete};
    final nextFocusPath = selectionBloc == null
        ? null
        : computeNextFocusPathAfterDelete(
            state: stateBeforeDelete,
            pathsToDelete: pathsToDelete,
            anchorPath: focusedPath,
          );

    final totalCount = filesToDelete.length + foldersToDelete.length;
    final String firstItemName = filesToDelete.isNotEmpty
        ? path.basename(filesToDelete.first)
        : path.basename(foldersToDelete.first);

    // Build preview paths: up to 4 items, files first then folders
    final previewPaths = <String>[
      ...filesToDelete.take(4),
      ...foldersToDelete.take(4),
    ].take(4).toList();

    if (permanent) {
      // Show permanent delete dialog with keyboard support
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => DeleteConfirmationDialog(
          title: localizations.permanentDeleteTitle,
          message: totalCount == 1
              ? localizations.confirmDeletePermanent(firstItemName)
              : localizations.confirmDeletePermanentMultiple(totalCount),
          confirmText: localizations.deleteTitle,
          cancelText: localizations.cancel,
          previewPaths: previewPaths,
        ),
      );

      if (confirmed == true) {
        if (!context.mounted || folderListBloc.isClosed) return;
        folderListBloc.add(
          FolderListDeleteItems(
            filePaths: filesToDelete,
            folderPaths: foldersToDelete,
            permanent: true,
          ),
        );
        DeleteQueuedToast.show(
          context,
          count: totalCount,
          permanent: true,
          controller: locator<OperationProgressController>(),
        );
        if (onDeleteConfirmed != null) {
          onDeleteConfirmed(pathsToDelete, nextFocusPath);
        } else {
          onClearSelection();
        }
      }
    } else {
      // Show trash delete dialog with keyboard support
      debugPrint('Showing trash delete dialog');
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => DeleteConfirmationDialog(
          title: localizations.deleteTitle,
          message: totalCount == 1
              ? localizations.moveToTrashConfirmMessage(firstItemName)
              : localizations.moveItemsToTrashConfirmation(
                  totalCount,
                  localizations.items,
                ),
          confirmText: localizations.deleteTitle,
          cancelText: localizations.cancel,
          previewPaths: previewPaths,
        ),
      );

      if (confirmed == true) {
        if (!context.mounted || folderListBloc.isClosed) return;
        folderListBloc.add(
          FolderListDeleteItems(
            filePaths: filesToDelete,
            folderPaths: foldersToDelete,
            permanent: false,
          ),
        );
        DeleteQueuedToast.show(
          context,
          count: totalCount,
          permanent: false,
          controller: locator<OperationProgressController>(),
        );
        if (onDeleteConfirmed != null) {
          onDeleteConfirmed(pathsToDelete, nextFocusPath);
        } else {
          onClearSelection();
        }
      }
    }
  }

  static void copyToClipboard({
    required BuildContext context,
    required FileSystemEntity entity,
    FolderListBloc? folderListBloc,
  }) {
    copyFilesToClipboard(
      context: context,
      entities: [entity],
      folderListBloc: folderListBloc,
    );
  }

  static void copyFilesToClipboard({
    required BuildContext context,
    required List<FileSystemEntity> entities,
    FolderListBloc? folderListBloc,
  }) {
    _setClipboard(
      context: context,
      entities: entities,
      isCut: false,
      folderListBloc: folderListBloc,
    );
  }

  static void cutToClipboard({
    required BuildContext context,
    required FileSystemEntity entity,
    FolderListBloc? folderListBloc,
  }) {
    cutFilesToClipboard(
      context: context,
      entities: [entity],
      folderListBloc: folderListBloc,
    );
  }

  static void cutFilesToClipboard({
    required BuildContext context,
    required List<FileSystemEntity> entities,
    FolderListBloc? folderListBloc,
  }) {
    _setClipboard(
      context: context,
      entities: entities,
      isCut: true,
      folderListBloc: folderListBloc,
    );
  }

  /// The clipboard is app-wide ([FileOperations] is a singleton), so copy and
  /// cut work from screens that have no [FolderListBloc] — the video library,
  /// albums. A bloc, when there is one, also bumps the revision that dims cut
  /// items in that view.
  static void _setClipboard({
    required BuildContext context,
    required List<FileSystemEntity> entities,
    required bool isCut,
    FolderListBloc? folderListBloc,
  }) {
    if (entities.isEmpty) return;
    final bloc = folderListBloc ?? _maybeFolderListBloc(context);
    final l10n = AppLocalizations.of(context)!;
    if (bloc != null) {
      bloc.add(isCut ? CutFiles(entities) : CopyFiles(entities));
    } else if (isCut) {
      FileOperations().cutFilesToClipboard(entities);
    } else {
      FileOperations().copyFilesToClipboard(entities);
    }
    final name = entities.length == 1
        ? _entityBaseName(entities.first)
        : l10n.itemsCount(entities.length);
    _showToastSafe(
      context,
      isCut ? l10n.cutToClipboard(name) : l10n.copiedToClipboard(name),
    );
  }

  static FolderListBloc? _maybeFolderListBloc(BuildContext context) {
    try {
      return context.read<FolderListBloc>();
    } catch (_) {
      return null;
    }
  }

  static void pasteFromClipboard({
    required BuildContext context,
    required String destinationPath,
    FolderListBloc? folderListBloc,
  }) {
    final bloc = folderListBloc ?? context.read<FolderListBloc>();
    final l10n = AppLocalizations.of(context)!;
    bloc.add(PasteFile(destinationPath));
    _showToastSafe(context, l10n.pasting);
  }

  /// Safely shows a toast, falling back to debugPrint if no overlay is available.
  static void _showToastSafe(BuildContext context, String message) {
    if (Overlay.maybeOf(context, rootOverlay: true) == null) {
      debugPrint('FileOperationsHandler: Overlay unavailable - $message');
      return;
    }
    AppToast.info(context, message);
  }

  /// Opens the inline rename popover for [entity].
  ///
  /// Used where the name cannot be edited in place — the trash bin, the
  /// cleaner, mobile. Pass [anchorRect] (see `cbAnchorRectOf`) to have the
  /// popover open against the row instead of the middle of the window.
  static Future<void> showRenameDialog({
    required BuildContext context,
    required FileSystemEntity entity,
    FolderListBloc? folderListBloc,
    Rect? anchorRect,
  }) async {
    FolderListBloc? bloc = folderListBloc;
    if (bloc == null) {
      try {
        bloc = context.read<FolderListBloc>();
      } catch (_) {
        bloc = null;
      }
    }
    if (bloc == null) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final toast = AppToast.capture(context);
    final preferences = UserPreferences.instance;
    await preferences.init();
    final allowFileExtensionRename = await preferences
        .getAllowFileExtensionRename();
    if (!context.mounted) {
      return;
    }
    final currentName = _entityBaseName(entity);
    final isFile = entity is File;
    final initialValue = isFile && allowFileExtensionRename
        ? currentName
        : path.basenameWithoutExtension(currentName);

    final extension = path.extension(currentName);
    final rawName = await showCbInlineRename(
      context: context,
      title: isFile ? l10n.renameFileTitle : l10n.renameFolderTitle,
      subtitle: currentName,
      initialValue: isFile ? initialValue : currentName,
      // The extension rides along dimmed inside the field when it is not the
      // user's to edit, so the resulting name is never a surprise.
      lockedSuffix: isFile && !allowFileExtensionRename && extension.isNotEmpty
          ? extension
          : null,
      icon: isFile ? PhosphorIconsLight.file : PhosphorIconsLight.folder,
      hintText: l10n.renameShortcutHint,
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.rename,
      anchorRect: anchorRect,
      validator: (value) => _validateEntityName(l10n, value),
    );

    if (rawName == null) {
      return;
    }

    try {
      final newName = _resolveRenameTargetName(
        rawName: rawName.trim(),
        currentName: currentName,
        isFile: isFile,
        allowFileExtensionRename: allowFileExtensionRename,
      );

      if (newName.isEmpty || newName == currentName) return;

      bloc.add(RenameFileOrFolder(entity, newName));

      try {
        toast.success(
          isFile ? l10n.renamedFileTo(newName) : l10n.renamedFolderTo(newName),
        );
      } catch (_) {}
    } finally {}
  }

  /// Rejects the names a filesystem would, before the user commits to them.
  static String? _validateEntityName(AppLocalizations l10n, String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return l10n.renameNameRequired;
    if (cbInvalidNameChars.hasMatch(trimmed)) {
      return l10n.renameInvalidCharacters;
    }
    return null;
  }

  static String _resolveRenameTargetName({
    required String rawName,
    required String currentName,
    required bool isFile,
    required bool allowFileExtensionRename,
  }) {
    if (!isFile) {
      return rawName;
    }

    if (allowFileExtensionRename) {
      return rawName;
    }

    final extension = path.extension(currentName);
    var baseName = rawName;
    if (extension.isNotEmpty &&
        rawName.toLowerCase().endsWith(extension.toLowerCase())) {
      baseName = rawName.substring(0, rawName.length - extension.length);
    }

    baseName = baseName.trim();
    if (baseName.isEmpty) {
      return '';
    }

    return '$baseName$extension';
  }

  /// Handle file tap - opens the file with the appropriate viewer based on file type
  static void onFileTap({
    required BuildContext context,
    required File file,
    required FolderListBloc folderListBloc,
    SelectionBloc? selectionBloc,
    String? currentFilter,
    String? currentSearchTag,
    void Function(String path)? onNavigateToPath,
  }) {
    // Explorer-style feedback: the pointer turns busy the moment the open
    // starts, and the launch paths below extend it while they are running.
    AppBusyCursor.pulse();

    // Stop any ongoing thumbnail processing when opening a file
    VideoThumbnailHelper.stopAllProcessing();

    if (ArchivePathUtils.isArchiveEntryPath(file.path)) {
      unawaited(
        _openArchiveEntry(
          context: context,
          virtualFilePath: file.path,
          folderListBloc: folderListBloc,
          selectionBloc: selectionBloc,
          currentFilter: currentFilter,
          currentSearchTag: currentSearchTag,
          onNavigateToPath: onNavigateToPath,
        ),
      );
      return;
    }

    if (TorrentOpenActions.tryOpen(context, file.path)) return;

    // Check file type using utility
    final isVideo = FileTypeUtils.isVideoFile(file.path);
    final isImage = FileTypeUtils.isImageFile(file.path);

    // Open file based on file type
    if (isVideo) {
      final currentSelection = _tryGetSelectionState(
        context,
        selectionBloc: selectionBloc,
      );
      final SelectionState selectionSnapshot =
          (currentSelection == null ||
              currentSelection.allSelectedPaths.isEmpty)
          ? SelectionState(
              selectedFilePaths: <String>{file.path},
              selectedFolderPaths: const <String>{},
              isSelectionMode: true,
              lastSelectedPath: file.path,
            )
          : currentSelection;
      unawaited(
        _openVideoFile(
          context: context,
          file: file,
          selectionSnapshot: selectionSnapshot,
          selectionBloc: selectionBloc,
        ),
      );
    } else if (isImage) {
      // Get all image files in the same directory for gallery navigation
      List<File> imageFiles = [];
      int initialIndex = 0;

      final bool canUseFilteredImages =
          currentFilter == 'image' &&
          folderListBloc.state.filteredFiles.isNotEmpty;
      final bool canUseFolderImages =
          currentFilter == null &&
          currentSearchTag == null &&
          folderListBloc.state.files.isNotEmpty;

      if (canUseFilteredImages || canUseFolderImages) {
        final sourceFiles = canUseFilteredImages
            ? folderListBloc.state.filteredFiles
            : folderListBloc.state.files;
        imageFiles = sourceFiles
            .whereType<File>()
            .where((f) => FileTypeUtils.isImageFile(f.path))
            .toList();

        // Find the index of the current file in the imageFiles list
        initialIndex = imageFiles.indexWhere((f) => f.path == file.path);
        if (initialIndex < 0) initialIndex = 0;
      }

      // Open image in our enhanced image viewer with gallery support
      Navigator.push(
        context,
        CbFullBleedPageRoute(
          builder: (context) => ImageViewerScreen(
            file: file,
            imageFiles: imageFiles.isNotEmpty ? imageFiles : null,
            initialIndex: initialIndex,
          ),
        ),
      );
    } else if (FileTypeUtils.isArchiveFile(file.path)) {
      _openArchiveWithSystemDefault(context, file.path);
    } else if (FileTypeUtils.isTextFile(file.path) ||
        FileTypeUtils.isPdfFile(file.path)) {
      if (context.mounted) {
        unawaited(InAppFileViewer.open(context, file));
      }
    } else {
      // Unsupported in-app: delegate to the OS default app (user can pick via Open with).
      ExternalAppHelper.openFileWithApp(file.path, 'shell_open').then((
        success,
      ) {
        if (!success && context.mounted) {
          RouteUtils.showAcrylicDialog(
            context: context,
            builder: (context) => OpenWithDialog(filePath: file.path),
          );
        }
      });
    }
  }

  /// Use the configured player, keeping any existing window playing.
  static Future<void> openVideoInNewWindow(BuildContext context, File file) =>
      _openVideoFile(context: context, file: file, separateWindow: true);

  /// Priority:
  /// 1) User-selected preferred external app for video (if set)
  /// 2) System default app when setting enabled
  /// 3) In-app player (default)
  static Future<void> _openVideoFile({
    required BuildContext context,
    required File file,
    SelectionState? selectionSnapshot,
    SelectionBloc? selectionBloc,
    bool separateWindow = false,
  }) async {
    final prefs = locator<UserPreferences>();
    // The preference reads are independent SQLite round trips; issue them
    // together so the player is not held back by three sequential queries.
    final (openedPreferred, useSystem, inNewWindow) = await (
      ExternalAppHelper.openWithPreferredVideoApp(file.path),
      prefs.getUseSystemDefaultForVideo().catchError((_) => false),
      prefs.getOpenVideoInNewWindow().catchError((_) => true),
    ).wait;
    if (openedPreferred) return;

    if (useSystem) {
      final success = await ExternalAppHelper.openWithSystemDefault(file.path);
      if (!success && context.mounted) {
        RouteUtils.showAcrylicDialog(
          context: context,
          builder: (context) => OpenWithDialog(filePath: file.path),
        );
      }
      return;
    }

    if (!context.mounted) return;
    await VideoPlaybackLauncher.open(
      context,
      file: file,
      inNewWindow: inNewWindow,
      forceNewWindow: separateWindow && inNewWindow,
      onClosed: () {
        _tryRestoreSelectionAfterViewer(
          // ignore: use_build_context_synchronously
          context,
          snapshot: selectionSnapshot,
          selectionBloc: selectionBloc,
        );
      },
    );
  }

  static void _openArchiveWithSystemDefault(
    BuildContext context,
    String filePath,
  ) {
    ExternalAppHelper.openFileWithApp(filePath, 'shell_open').then((success) {
      if (!success && context.mounted) {
        RouteUtils.showAcrylicDialog(
          context: context,
          builder: (context) => OpenWithDialog(filePath: filePath),
        );
      }
    });
  }

  static Future<void> _openArchiveEntry({
    required BuildContext context,
    required String virtualFilePath,
    required FolderListBloc folderListBloc,
    SelectionBloc? selectionBloc,
    String? currentFilter,
    String? currentSearchTag,
    void Function(String path)? onNavigateToPath,
  }) async {
    final location = ArchivePathUtils.parse(virtualFilePath);
    if (location == null || location.innerPath.isEmpty) return;

    try {
      final materialized = await AppBusyCursor.run(
        () => locator<ArchiveService>().materializeEntryFile(
          archiveFilePath: location.archiveFile,
          entryInnerPath: location.innerPath,
          cacheKey: virtualFilePath,
        ),
      );
      if (!context.mounted) return;
      onFileTap(
        context: context,
        file: materialized,
        folderListBloc: folderListBloc,
        selectionBloc: selectionBloc,
        currentFilter: currentFilter,
        currentSearchTag: currentSearchTag,
        onNavigateToPath: onNavigateToPath,
      );
    } catch (e) {
      if (!context.mounted) return;
      AppToast.error(context, e.toString());
    }
  }
}
