import 'dart:io';
import 'dart:math';
import 'package:cb_file_manager/bloc/selection/selection.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_bloc.dart';

/// Controller for coordinating selection operations in tabbed folder screens
class SelectionCoordinator {
  final SelectionBloc selectionBloc;
  final FolderListBloc folderListBloc;
  final Function() clearKeyboardFocus;

  SelectionCoordinator({
    required this.selectionBloc,
    required this.folderListBloc,
    required this.clearKeyboardFocus,
  });

  /// Toggle selection mode on/off
  void toggleSelectionMode({bool? forceValue}) {
    selectionBloc.add(ToggleSelectionMode(forceValue: forceValue));
  }

  /// Toggle file selection with support for shift and ctrl modifiers
  void toggleFileSelection(
    String filePath, {
    bool shiftSelect = false,
    bool ctrlSelect = false,
  }) {
    if (!shiftSelect) {
      // Simple selection, use the SelectionBloc directly
      selectionBloc.add(
        ToggleFileSelection(
          filePath,
          shiftSelect: shiftSelect,
          ctrlSelect: ctrlSelect,
        ),
      );
    } else {
      // Range selection requires knowledge of all items in current view
      // Get the current selection state
      final selectionState = selectionBloc.state;

      // If no last selected path, treat as normal selection
      if (selectionState.lastSelectedPath == null) {
        selectionBloc.add(
          ToggleFileSelection(
            filePath,
            shiftSelect: false,
            ctrlSelect: ctrlSelect,
          ),
        );
        return;
      }

      // Get lists of all paths for selection range
      final visibleItems = _visibleItems();
      final List<String> allFolderPaths = visibleItems
          .whereType<Directory>()
          .map((entity) => entity.path)
          .toList();
      final List<String> allFilePaths = visibleItems
          .whereType<File>()
          .map((entity) => entity.path)
          .toList();
      final List<String> allPaths = [...allFolderPaths, ...allFilePaths];

      // Find indices
      final int currentIndex = allPaths.indexOf(filePath);
      final int lastIndex = allPaths.indexOf(selectionState.lastSelectedPath!);

      if (currentIndex != -1 && lastIndex != -1) {
        // Calculate the range
        final Set<String> filesToSelect = {};
        final Set<String> foldersToSelect = {};

        final int startIndex = min(currentIndex, lastIndex);
        final int endIndex = max(currentIndex, lastIndex);

        // Add all items in the range to appropriate sets
        for (int i = startIndex; i <= endIndex; i++) {
          final String pathInRange = allPaths[i];
          if (allFolderPaths.contains(pathInRange)) {
            foldersToSelect.add(pathInRange);
          } else {
            filesToSelect.add(pathInRange);
          }
        }

        // Send bulk selection event
        selectionBloc.add(
          SelectItemsInRect(
            folderPaths: foldersToSelect,
            filePaths: filesToSelect,
            isCtrlPressed: ctrlSelect,
            isShiftPressed: true,
          ),
        );
      }
    }
  }

  /// Toggle folder selection with support for shift and ctrl modifiers
  void toggleFolderSelection(
    String folderPath, {
    bool shiftSelect = false,
    bool ctrlSelect = false,
  }) {
    if (!shiftSelect) {
      // Simple selection, use the SelectionBloc directly
      selectionBloc.add(
        ToggleFolderSelection(
          folderPath,
          shiftSelect: shiftSelect,
          ctrlSelect: ctrlSelect,
        ),
      );
    } else {
      // Range selection requires knowledge of all items in current view
      // Get the current selection state
      final selectionState = selectionBloc.state;

      // If no last selected path, treat as normal selection
      if (selectionState.lastSelectedPath == null) {
        selectionBloc.add(
          ToggleFolderSelection(
            folderPath,
            shiftSelect: false,
            ctrlSelect: ctrlSelect,
          ),
        );
        return;
      }

      // Get lists of all paths for selection range
      final visibleItems = _visibleItems();
      final List<String> allFolderPaths = visibleItems
          .whereType<Directory>()
          .map((entity) => entity.path)
          .toList();
      final List<String> allFilePaths = visibleItems
          .whereType<File>()
          .map((entity) => entity.path)
          .toList();
      final List<String> allPaths = [...allFolderPaths, ...allFilePaths];

      // Find indices
      final int currentIndex = allPaths.indexOf(folderPath);
      final int lastIndex = allPaths.indexOf(selectionState.lastSelectedPath!);

      if (currentIndex != -1 && lastIndex != -1) {
        // Calculate the range
        final Set<String> filesToSelect = {};
        final Set<String> foldersToSelect = {};

        final int startIndex = min(currentIndex, lastIndex);
        final int endIndex = max(currentIndex, lastIndex);

        // Add all items in the range to appropriate sets
        for (int i = startIndex; i <= endIndex; i++) {
          final String pathInRange = allPaths[i];
          if (allFolderPaths.contains(pathInRange)) {
            foldersToSelect.add(pathInRange);
          } else {
            filesToSelect.add(pathInRange);
          }
        }

        // Send bulk selection event
        selectionBloc.add(
          SelectItemsInRect(
            folderPaths: foldersToSelect,
            filePaths: filesToSelect,
            isCtrlPressed: ctrlSelect,
            isShiftPressed: true,
          ),
        );
      }
    }
  }

  /// Clear all selections
  void clearSelection() {
    selectionBloc.add(ClearSelection());
    clearKeyboardFocus();
  }

  List<FileSystemEntity> _visibleItems() {
    final state = folderListBloc.state;
    if (state.currentSearchTag != null || state.currentSearchQuery != null) {
      return List<FileSystemEntity>.from(state.searchResults);
    }

    if (state.currentFilter != null && state.currentFilter!.isNotEmpty) {
      return List<FileSystemEntity>.from(state.filteredFiles);
    }

    return <FileSystemEntity>[
      ...state.folders.whereType<FileSystemEntity>(),
      ...state.files.whereType<FileSystemEntity>(),
    ];
  }
}
