import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/tags/tag_color_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_hierarchy_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_thumbnail_manager.dart';
import 'package:cb_file_manager/ui/widgets/tag_browse_section.dart';
import 'package:cb_file_manager/ui/widgets/tag_input_helpers.dart';
import 'package:flutter/widgets.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

enum _TagPickerTab { recent, popular, all }

/// Tag choices shared by the modal and the docked tag editor.
class TagEditorPicker extends StatefulWidget {
  const TagEditorPicker({
    super.key,
    required this.selectedTags,
    required this.onTagSelected,
    required this.onTagDeselected,
    this.fillHeight = false,
    this.browseMaxHeight = 260,
    this.browseRevision = 0,
    this.recentTags,
    this.popularTags,
  });

  static const quickPickLimit = 16;

  final List<String> selectedTags;
  final ValueChanged<String> onTagSelected;
  final ValueChanged<String> onTagDeselected;

  /// Fills the remaining height in a bounded host such as the tag modal.
  final bool fillHeight;
  final double browseMaxHeight;
  final int browseRevision;
  final Future<List<String>>? recentTags;
  final Future<Map<String, int>>? popularTags;

  @override
  State<TagEditorPicker> createState() => _TagEditorPickerState();
}

class _TagEditorPickerState extends State<TagEditorPicker> {
  late final _recentTags = TagManager.getRecentTags(
    limit: TagEditorPicker.quickPickLimit,
  );
  late final _popularTags = TagManager.instance.getPopularTags(
    limit: TagEditorPicker.quickPickLimit,
  );
  _TagPickerTab _tab = _TagPickerTab.recent;
  bool _browseOpened = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tabs = [
      (
        _TagPickerTab.recent,
        PhosphorIconsLight.clockCounterClockwise,
        l10n.recent,
      ),
      (_TagPickerTab.popular, PhosphorIconsLight.star, l10n.popularTags),
      (_TagPickerTab.all, PhosphorIconsLight.treeView, l10n.allTags),
    ];
    final colors = context.cbColors;
    final results = Stack(
      fit: widget.fillHeight ? StackFit.expand : StackFit.passthrough,
      children: [
        if (_browseOpened)
          Visibility(
            visible: _tab == _TagPickerTab.all,
            maintainState: true,
            child: TagBrowseSection(
              selectedTags: widget.selectedTags,
              onTagSelected: widget.onTagSelected,
              onTagDeselected: widget.onTagDeselected,
              maxHeight: widget.browseMaxHeight,
              fillHeight: widget.fillHeight,
              refreshVersion: widget.browseRevision,
            ),
          ),
        if (_tab == _TagPickerTab.recent)
          FutureBuilder<List<String>>(
            future: widget.recentTags ?? _recentTags,
            builder: (context, snapshot) => _quickPicks(
              context,
              snapshot.data ?? const [],
              snapshot.connectionState == ConnectionState.done,
            ),
          ),
        if (_tab == _TagPickerTab.popular)
          FutureBuilder<Map<String, int>>(
            future: widget.popularTags ?? _popularTags,
            builder: (context, snapshot) => _quickPicks(
              context,
              snapshot.data?.keys.toList() ?? const [],
              snapshot.connectionState == ConnectionState.done,
              counts: snapshot.data,
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: CbSurface(
              color: colors.fillSubtle,
              padding: const EdgeInsets.all(CbSpacing.xxs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (tab, icon, label) in tabs)
                    _buildTab(context, tab, icon, label),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: CbSpacing.sm),
        if (widget.fillHeight) Expanded(child: results) else results,
      ],
    );
  }

  Widget _buildTab(
    BuildContext context,
    _TagPickerTab tab,
    IconData icon,
    String label,
  ) {
    final colors = context.cbColors;
    final selected = _tab == tab;
    return Semantics(
      selected: selected,
      child: CbSurface(
        key: ValueKey('tag-picker-tab-${tab.name}'),
        selected: selected,
        semanticLabel: label,
        color: const Color(0x00000000),
        radius: CbRadii.sm,
        padding: const EdgeInsets.symmetric(
          horizontal: CbSpacing.sm,
          vertical: CbSpacing.xs + CbSpacing.xxs,
        ),
        onPressed: () => setState(() {
          _tab = tab;
          if (tab == _TagPickerTab.all) _browseOpened = true;
        }),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: CbSizes.iconXs,
              color: selected ? colors.icon : colors.iconSubtle,
            ),
            const SizedBox(width: CbSpacing.xs),
            Text(
              label,
              style: CbTypography.label.copyWith(
                fontWeight: selected
                    ? CbTypography.semibold
                    : CbTypography.medium,
                color: selected ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickPicks(
    BuildContext context,
    List<String> tags,
    bool loaded, {
    Map<String, int>? counts,
  }) {
    if (tags.isNotEmpty) {
      final selectedTags = widget.selectedTags
          .map((tag) => tag.trim().toLowerCase())
          .toSet();
      final tagColors = TagColorManager.instance;
      final colors = context.cbColors;
      final list = ListenableBuilder(
        listenable: tagColors,
        builder: (context, _) => ListView.builder(
          key: ValueKey(_tab),
          padding: EdgeInsets.zero,
          primary: false,
          shrinkWrap: !widget.fillHeight,
          itemCount: tags.length,
          itemBuilder: (context, index) {
            final tag = tags[index];
            final selected = selectedTags.contains(tag.trim().toLowerCase());
            final count = counts?[tag];
            return Semantics(
              selected: selected,
              child: CbSurface(
                selected: selected,
                color: const Color(0x00000000),
                onPressed: selected ? null : () => widget.onTagSelected(tag),
                child: buildTagSuggestionItem(
                  context,
                  tag,
                  false,
                  tagColors.getTagColor(tag),
                  thumbnailManager: TagThumbnailManager.instance,
                  hierarchyManager: TagHierarchyManager.instance,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (count != null) ...[
                        Text(
                          '$count',
                          style: CbTypography.labelSm.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: CbSpacing.sm),
                      ],
                      Icon(
                        selected
                            ? PhosphorIconsLight.check
                            : PhosphorIconsLight.plus,
                        size: CbSizes.iconSm,
                        color: colors.iconSubtle,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
      return widget.fillHeight
          ? list
          : ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: CbSizes.controlMd * 4,
              ),
              child: list,
            );
    }
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: CbSpacing.xs),
        child: Text(
          loaded
              ? AppLocalizations.of(context)!.noTagsFound
              : AppLocalizations.of(context)!.loadingTags,
          style: CbTypography.bodySm.copyWith(
            color: context.cbColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
