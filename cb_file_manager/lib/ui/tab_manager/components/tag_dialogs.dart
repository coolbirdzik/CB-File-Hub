import 'package:cb_file_manager/ui/widgets/tag_input_helpers.dart';
export 'package:cb_file_manager/ui/widgets/tag_input_helpers.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_bloc.dart';
import 'package:cb_file_manager/ui/screens/folder_list/folder_list_event.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_thumbnail_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_hierarchy_manager.dart';
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/helpers/tags/batch_tag_manager.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/widgets/resizable_dialog.dart';
import 'package:cb_file_manager/ui/widgets/tag_chips_field.dart';
import 'package:cb_file_manager/ui/widgets/chips_input.dart';
import 'package:cb_file_manager/ui/widgets/tag_editor_picker.dart';
import 'package:cb_file_manager/utils/app_logger.dart';
import '../../utils/route.dart';

void showAddTagToFileDialog(BuildContext context, String filePath) {
  _showTagAssignment(context, [filePath], batch: false);
}

void showBatchAddTagDialog(BuildContext context, List<String> selectedFiles) {
  if (selectedFiles.isEmpty) return;
  _showTagAssignment(context, selectedFiles.toSet().toList(), batch: true);
}

void _showTagAssignment(
  BuildContext context,
  List<String> paths, {
  required bool batch,
}) {
  // A full-screen backdrop blur is costly while typing, scrolling and closing.
  showDialog<String>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.25),
    builder: (_) => _TagAssignmentDialog(paths: paths, batch: batch),
  ).then((result) {
    if (!context.mounted || result == null) return;
    AppToast.success(context, result);
  });
}

class _TagAssignmentDialog extends StatefulWidget {
  const _TagAssignmentDialog({required this.paths, required this.batch});
  final List<String> paths;
  final bool batch;

  @override
  State<_TagAssignmentDialog> createState() => _TagAssignmentState();
}

class _TagAssignmentState extends State<_TagAssignmentDialog> {
  final _inputKey = GlobalKey<ChipsInputState<String>>();
  List<String> _originalTags = <String>[];
  List<String> _selectedTags = <String>[];
  final _suggestions = ValueNotifier<List<String>>(const []);
  late final _catalog = TagManager.getAllUniqueTags('');
  late final _recent = TagManager.getRecentTags(
    limit: TagEditorPicker.quickPickLimit,
    catalog: _catalog,
  );
  late final _search = _catalog.then(TagSuggestionIndex.build);
  String _draftTagText = '';

  /// Parent tag whose inline chip contains the child draft.
  /// While set, the draft is only the child name and every submit composes
  /// "parent:child" — so a run of children goes in without retyping the
  /// parent once.
  String? _scopeParent;
  bool _isLoading = true;
  bool _isSaving = false;
  Timer? _debounceTimer;
  int _suggestionGeneration = 0;
  final _thumbnailManager = TagThumbnailManager.instance;
  final _hierarchyManager = TagHierarchyManager.instance;

  @override
  void initState() {
    super.initState();
    _loadTags();
    _initManagers();
  }

  Future<void> _initManagers() async {
    await Future.wait([
      _thumbnailManager.initialize(),
      _hierarchyManager.initialize(),
    ]);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _suggestionGeneration++;
    _debounceTimer?.cancel();
    _suggestions.dispose();
    super.dispose();
  }

  Future<void> _loadTags() async {
    final tags = await TagManager.commonTags(widget.paths);
    if (!mounted) return;
    setState(() {
      _originalTags = tags;
      _selectedTags = List.of(tags);
      _isLoading = false;
    });
  }

  /// The text the suggestion engine and the hierarchy parser see. Inside a
  /// scope the pill supplies the parent, so the draft carries only the child.
  String _scopedQuery(String text) {
    final draft = text.trim();
    final scope = _scopeParent;
    return scope == null ? draft : '$scope:$draft';
  }

  void _onScopeChanged(String? parent) {
    setState(() {
      _scopeParent = parent;
      _draftTagText = '';
      _suggestions.value = const [];
    });
    // Entering a scope leaves an empty draft, which still resolves to
    // "parent:" and therefore lists that parent's existing children.
    _updateTagSuggestions('');
  }

  void _updateTagSuggestions(String text) {
    _debounceTimer?.cancel();
    final generation = ++_suggestionGeneration;
    final query = _scopedQuery(text);
    // Keep the popup mounted while refining a query. Clearing or changing
    // scope resets it immediately so the next draft starts clean.
    if (query.isEmpty || _isSaving) {
      _suggestions.value = const [];
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 100), () async {
      final index = query.contains(':') ? null : await _search;
      if (!mounted || generation != _suggestionGeneration) return;
      final selected = _selectedTags.map((t) => t.trim().toLowerCase()).toSet();
      final suggestions = await computeTagSuggestions(
        query,
        index: index,
        hierarchyManager: _hierarchyManager,
        isSelected: (tag) => selected.contains(tag.trim().toLowerCase()),
      );
      if (!mounted || generation != _suggestionGeneration) return;
      _suggestions.value = suggestions;
    });
  }

  bool _containsTag(String tag) {
    final normalizedTag = tag.trim().toLowerCase();
    return _selectedTags.any((selectedTag) {
      return selectedTag.trim().toLowerCase() == normalizedTag;
    });
  }

  /// Handles picking a suggestion from the autocomplete overlay.
  ///
  /// When the user is typing in "parent:child" context (the draft already has a
  /// colon), the suggestion is the child tag — reconstruct the full
  /// "parent:child" input so the hierarchy relationship is created. Otherwise
  /// add the suggestion as-is.
  void _onSuggestionSelected(String suggestion) {
    final scope = _scopeParent;
    if (scope != null) {
      _addTag('$scope:$suggestion');
      return;
    }
    _addTag(resolvePickedSuggestion(_draftTagText, suggestion));
  }

  void _addTag(String rawTag) {
    final tag = rawTag.trim();
    _inputKey.currentState?.clearDraft();
    if (tag.isEmpty) {
      _draftTagText = '';
      return;
    }

    // Handle parent:child format
    if (tag.contains(':')) {
      _addHierarchyTags(tag);
      return;
    }

    if (_containsTag(tag)) {
      _draftTagText = '';
      return;
    }

    setState(() {
      _selectedTags = <String>[..._selectedTags, tag];
      _draftTagText = '';
      _suggestions.value = const [];
    });
  }

  /// Parse and add tags in parent:child format.
  /// Creates hierarchy relationships and adds all tags to the selection.
  void _addHierarchyTags(String input) {
    final parsed = parseHierarchyInput(input);
    if (parsed == null || !parsed.isValid) return;

    final parentName = parsed.parentName;
    final childNames = parsed.childNames;

    // Only add child tags to the file's tag list.
    // The parent tag is created/ensured in the tag store via
    // createHierarchyRelationships but is NOT automatically assigned to the
    // file — the user typed "parent:child" to create a child under a parent,
    // not to assign the parent itself.
    final tagsToAdd = childNames
        .where((child) => !_containsTag(child))
        .toList(growable: false);

    if (tagsToAdd.isEmpty) {
      _draftTagText = '';
      return;
    }

    setState(() {
      _selectedTags = <String>[..._selectedTags, ...tagsToAdd];
      _draftTagText = '';
      _suggestions.value = const [];
    });

    // Create hierarchy relationships asynchronously (fire and forget)
    createHierarchyRelationships(_hierarchyManager, parentName, childNames);
  }

  void _removeTag(String tag) {
    final normalized = tag.trim().toLowerCase();
    setState(() {
      _selectedTags = _selectedTags
          .where((value) => value.trim().toLowerCase() != normalized)
          .toList();
    });
  }

  /// Submits the typed draft, composing "parent:child" when the field is
  /// scoped to a parent.
  void _submitDraft(String value) {
    if (value.trim().isEmpty) {
      return;
    }
    _addTag(_scopedQuery(value));
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final l10n = AppLocalizations.of(context)!;
    _submitDraft(_draftTagText);
    _debounceTimer?.cancel();
    _suggestionGeneration++;
    _suggestions.value = const [];
    setState(() => _isSaving = true);
    try {
      final result = await TagManager.saveTagSelection(
        widget.paths,
        _originalTags,
        _selectedTags,
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(context).pop(
        widget.batch
            ? l10n.tagsUpdated(
                widget.paths.length,
                result.added,
                result.removed,
              )
            : l10n.tagsSavedSuccessfully,
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        '[ManageTags] Save failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppToast.error(
        context,
        widget.batch
            ? l10n.batchTagProcessingError(error.toString())
            : l10n.errorSavingTags(error.toString()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ResizableDialog(
      prefsKeyPrefix: widget.batch ? 'batch_tags_dialog' : 'manage_tags_dialog',
      minSize: const Size(360, 320),
      titlePadding: const EdgeInsets.fromLTRB(
        CbSpacing.lg,
        CbSpacing.md,
        CbSpacing.sm,
        0,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        CbSpacing.lg,
        CbSpacing.sm,
        CbSpacing.lg,
        CbSpacing.xs,
      ),
      title: Text(
        widget.batch ? l10n.batchAddTags(widget.paths.length) : l10n.manageTags,
        style: CbTypography.headingMd.copyWith(
          color: context.cbColors.textPrimary,
        ),
      ),
      contentBuilder: (context, _) {
        if (_isLoading) {
          return const Center(child: CbLoadingText());
        }
        return IgnorePointer(
          ignoring: _isSaving,
          child: _TagDialogBody(
            input: ValueListenableBuilder<List<String>>(
              valueListenable: _suggestions,
              builder: (context, suggestions, _) => TagChipsField(
                fieldKey: _inputKey,
                tags: _selectedTags,
                suggestions: suggestions,
                scopeParent: _scopeParent,
                onScopeChanged: _onScopeChanged,
                onSuggestionSelected: _onSuggestionSelected,
                hintText: l10n.propertiesTagHint,
                onTextChanged: (value) {
                  _draftTagText = value;
                  _updateTagSuggestions(value);
                },
                onSubmitted: _submitDraft,
                onRemoved: _removeTag,
              ),
            ),
            picker: TagEditorPicker(
              recentTags: _recent,
              selectedTags: _selectedTags,
              onTagSelected: _addTag,
              onTagDeselected: _removeTag,
              fillHeight: true,
            ),
          ),
        );
      },
      actions: [
        if (!widget.batch)
          Expanded(
            child: CbTooltip(
              message: widget.paths.first,
              child: Text(
                p.basename(widget.paths.first),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CbTypography.labelSm.copyWith(
                  color: context.cbColors.textSecondary,
                ),
              ),
            ),
          ),
        const SizedBox(width: CbSpacing.sm),
        TextFieldTapRegion(
          child: CbButton(
            label: widget.batch ? l10n.cancel : l10n.close,
            variant: CbButtonVariant.ghost,
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          ),
        ),
        const SizedBox(width: CbSpacing.xs),
        TextFieldTapRegion(
          child: CbButton(
            label: l10n.save,
            variant: CbButtonVariant.primary,
            loading: _isSaving,
            onPressed: _isLoading || _isSaving ? null : _save,
          ),
        ),
      ],
    );
  }
}

class _TagDialogBody extends StatelessWidget {
  const _TagDialogBody({required this.input, required this.picker});

  final Widget input;
  final Widget picker;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // In a short window or above an on-screen keyboard, let the body
        // scroll so the browser toolbar and results still have usable space.
        final height = math.max(240.0, constraints.maxHeight);
        return SingleChildScrollView(
          child: SizedBox(
            height: height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: height / 3),
                  child: SingleChildScrollView(primary: false, child: input),
                ),
                const SizedBox(height: CbSpacing.sm),
                Expanded(child: picker),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Dialog for deleting a tag from a file
void showDeleteTagDialog(
  BuildContext context,
  String filePath,
  List<String> tags,
) {
  String? selectedTag = tags.isNotEmpty ? tags.first : null;

  RouteUtils.showAcrylicDialog(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(AppLocalizations.of(context)!.removeTag),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            content: Container(
              width: double.maxFinite,
              constraints: const BoxConstraints(
                maxWidth: 450,
                minWidth: 350,
                minHeight: 100,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(AppLocalizations.of(context)!.selectTagToRemove),
                  const SizedBox(height: 16),
                  CbSelect<String>(
                    expand: true,
                    value: selectedTag,
                    placeholder: AppLocalizations.of(
                      context,
                    )!.selectTagToRemove,
                    items: [
                      for (final tag in tags)
                        CbSelectItem<String>(value: tag, label: tag),
                    ],
                    onChanged: (value) {
                      setState(() {
                        selectedTag = value;
                      });
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  RouteUtils.safePopDialog(context);
                },
                child: Text(AppLocalizations.of(context)!.cancel.toUpperCase()),
              ),
              TextButton(
                onPressed: () async {
                  if (selectedTag != null) {
                    // Pre-extract all context-dependent values before async gap
                    final l10n = AppLocalizations.of(context)!;
                    final bloc = BlocProvider.of<FolderListBloc>(
                      context,
                      listen: false,
                    );
                    final toast = AppToast.capture(context);
                    final navigator = Navigator.of(context);

                    try {
                      await TagManager.removeTag(filePath, selectedTag!);
                      TagManager.clearCache();

                      try {
                        bloc.add(RemoveTagFromFile(filePath, selectedTag!));
                      } catch (_) {}

                      TagManager.instance.notifyTagChanged(
                        "tag_only:$filePath",
                      );

                      try {
                        toast.success(l10n.tagDeleted(selectedTag!));
                        navigator.pop();
                      } catch (_) {}
                    } catch (e) {
                      try {
                        toast.error(l10n.errorDeletingTag(e.toString()));
                      } catch (_) {}
                    }
                  } else {
                    try {
                      Navigator.of(context).pop();
                    } catch (_) {}
                  }
                },
                child: Text(
                  AppLocalizations.of(context)!.removeTag.toUpperCase(),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Dialog for managing all tags
void showManageTagsDialog(
  BuildContext context,
  List<String> allTags,
  String currentPath, {
  List<String>? selectedFiles,
}) {
  if (selectedFiles != null && selectedFiles.isNotEmpty) {
    showRemoveTagsDialog(context, selectedFiles);
    return;
  }

  final l10n = AppLocalizations.of(context)!;
  AppToast.warning(context, l10n.selectFilesToRemoveTags);
}

/// Shows dialog to remove tags from multiple files
void showRemoveTagsDialog(BuildContext context, List<String> filePaths) {
  void refreshParentUIRemoveTags() {
    TagManager.clearCache();

    try {
      if (filePaths.isNotEmpty) {
        for (final file in filePaths) {
          TagManager.instance.notifyTagChanged("preserve_scroll:$file");
        }
      }
    } catch (_) {}
  }

  RouteUtils.showAcrylicDialog(
    context: context,
    builder: (context) => RemoveTagsChipDialog(
      filePaths: filePaths,
      onTagsRemoved: () {
        refreshParentUIRemoveTags();
      },
    ),
  );
}

/// A stateful dialog for removing tags from multiple files at once
class RemoveTagsChipDialog extends StatefulWidget {
  final List<String> filePaths;
  final VoidCallback onTagsRemoved;

  const RemoveTagsChipDialog({
    super.key,
    required this.filePaths,
    required this.onTagsRemoved,
  });

  @override
  State<RemoveTagsChipDialog> createState() => _RemoveTagsChipDialogState();
}

class _RemoveTagsChipDialogState extends State<RemoveTagsChipDialog> {
  final Map<String, Set<String>> _fileTagMap = {};
  final Set<String> _commonTags = {};
  final Set<String> _selectedTagsToRemove = {};
  bool _isLoading = true;
  bool _isRemoving = false;

  @override
  void initState() {
    super.initState();
    _loadTagsForFiles();
  }

  Future<void> _loadTagsForFiles() async {
    setState(() => _isLoading = true);

    try {
      for (final filePath in widget.filePaths) {
        final tags = await TagManager.getTags(filePath);
        _fileTagMap[filePath] = tags.toSet();

        if (_fileTagMap.keys.length == 1) {
          _commonTags.addAll(tags);
        } else {
          _commonTags.retainAll(tags.toSet());
        }
      }

      setState(() => _isLoading = false);
    } catch (e) {
      AppLogger.warning('Error loading tags for multiple files: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _toggleTagSelection(String tag) {
    setState(() {
      if (_selectedTagsToRemove.contains(tag)) {
        _selectedTagsToRemove.remove(tag);
      } else {
        _selectedTagsToRemove.add(tag);
      }
    });
  }

  Future<void> _removeSelectedTags() async {
    if (_selectedTagsToRemove.isEmpty) {
      RouteUtils.safePopDialog(context);
      return;
    }

    setState(() => _isRemoving = true);

    // Pre-extract all context-dependent values before async gap
    final bloc = BlocProvider.of<FolderListBloc>(context, listen: false);
    final toast = AppToast.capture(context);
    final navigator = Navigator.of(context);
    final l10n = AppLocalizations.of(context)!;

    try {
      try {
        toast.info(AppLocalizations.of(context)!.applyingChanges);
      } catch (_) {}

      for (final tagToRemove in _selectedTagsToRemove) {
        await BatchTagManager.removeTagFromFilesStatic(
          widget.filePaths,
          tagToRemove,
        );

        try {
          for (final filePath in widget.filePaths) {
            bloc.add(RemoveTagFromFile(filePath, tagToRemove));
          }
        } catch (_) {}
      }

      try {
        navigator.pop();

        toast.success(
          l10n.removeTagsSuccess(
            _selectedTagsToRemove.length,
            widget.filePaths.length,
          ),
        );

        TagManager.clearCache();

        for (final file in widget.filePaths) {
          TagManager.instance.notifyTagChanged("preserve_scroll:$file");
        }

        widget.onTagsRemoved();
      } catch (_) {}
    } catch (e) {
      AppLogger.warning('Error removing tags: $e');
      try {
        toast.error(l10n.removeTagsError(e.toString()));
      } catch (_) {}
    } finally {
      if (mounted) {
        setState(() => _isRemoving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.of(context).size;
    final double dialogWidth = screenSize.width * 0.5;
    final double dialogHeight = screenSize.height * 0.6;

    return AlertDialog(
      title: Text(
        AppLocalizations.of(
          context,
        )!.removeTagsFromFilesTitle(widget.filePaths.length),
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      content: Container(
        width: double.maxFinite,
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: dialogHeight,
          minHeight: dialogHeight * 0.7,
        ),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CbLoadingText(
                        text: AppLocalizations.of(context)!.loadingTags,
                      ),
                    ],
                  ),
                ),
              )
            else if (_commonTags.isEmpty && !_isLoading)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        PhosphorIconsLight.info,
                        size: 48,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        AppLocalizations.of(
                          context,
                        )!.noCommonTagsAcrossSelectedFiles,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: Colors.grey.shade600),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_selectedTagsToRemove.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16.0),
                        child: Text(
                          AppLocalizations.of(
                            context,
                          )!.tagsSelected(_selectedTagsToRemove.length),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    Text(
                      AppLocalizations.of(context)!.selectCommonTagsToRemove,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: Container(
                        decoration: CbDecorations.card(context, radius: 16),
                        child: ListView(
                          padding: const EdgeInsets.all(8),
                          children: _commonTags.map((tag) {
                            final isSelected = _selectedTagsToRemove.contains(
                              tag,
                            );
                            return CheckboxListTile(
                              title: Text(tag),
                              value: isSelected,
                              onChanged: (_) => _toggleTagSelection(tag),
                              activeColor: Theme.of(context).colorScheme.error,
                              checkColor: Colors.white,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isRemoving
              ? null
              : () => RouteUtils.safePopDialog(context),
          style: TextButton.styleFrom(
            textStyle: const TextStyle(fontSize: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          child: Text(AppLocalizations.of(context)!.cancel.toUpperCase()),
        ),
        ElevatedButton(
          onPressed:
              _selectedTagsToRemove.isEmpty ||
                  _isRemoving ||
                  _commonTags.isEmpty
              ? null
              : _removeSelectedTags,
          style: ElevatedButton.styleFrom(
            textStyle: const TextStyle(fontSize: 16),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Colors.white,
          ),
          child: _isRemoving
              ? CbLoadingText(
                  text: AppLocalizations.of(context)!.removeTag.toUpperCase(),
                  highlightColor: Colors.white,
                )
              : Text(AppLocalizations.of(context)!.removeTag.toUpperCase()),
        ),
      ],
    );
  }
}
