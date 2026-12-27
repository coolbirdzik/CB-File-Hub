import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/tags/tag_hierarchy_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_color_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_thumbnail_manager.dart';
import 'package:cb_file_manager/ui/components/keyboard_shortcuts/key_caps.dart';
import 'package:cb_file_manager/ui/utils/platform_utils.dart';
import 'package:cb_file_manager/ui/widgets/chips_input.dart';
import 'package:cb_file_manager/ui/widgets/tag_input_helpers.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// The tag field shared by the Manage Tags dialogs and the properties pane:
/// assigned tags sit as chips inside the input, suggestions show thumbnails
/// and hierarchy, and ":" / "→" place the child editor inside the parent chip.
///
/// Callers own the tag list and the draft/scope state; removing a chip (its
/// "x" or Backspace) is reported per tag through [onRemoved].
class TagChipsField extends StatelessWidget {
  const TagChipsField({
    super.key,
    this.fieldKey,
    required this.tags,
    required this.suggestions,
    required this.scopeParent,
    required this.onScopeChanged,
    required this.onSuggestionSelected,
    required this.onTextChanged,
    required this.onSubmitted,
    required this.onRemoved,
    this.onChipTapped,
    this.chipLabel,
    this.chipTooltip,
    this.hintText,
  });

  /// Lets the owner call [ChipsInputState.clearDraft].
  final GlobalKey<ChipsInputState<String>>? fieldKey;
  final List<String> tags;
  final List<String> suggestions;
  final String? scopeParent;
  final ValueChanged<String?> onScopeChanged;
  final ValueChanged<String> onSuggestionSelected;
  final ValueChanged<String> onTextChanged;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onRemoved;
  final ValueChanged<String>? onChipTapped;

  /// Overrides a chip's text, e.g. "work 1/2" for a partial multi-selection.
  final String Function(String tag)? chipLabel;
  final String? Function(String tag)? chipTooltip;

  /// Hint when not scoped; a scoped field always hints at the child name.
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scope = scopeParent;
    final colors = context.cbColors;
    return ListenableBuilder(
      listenable: TagColorManager.instance,
      builder: (context, _) => Semantics(
        label: l10n.tagName,
        child: ChipsInput<String>(
          key: fieldKey,
          values: tags,
          suggestions: suggestions,
          enableColonAutocomplete: true,
          scopeParent: scope,
          onScopeChanged: onScopeChanged,
          onSuggestionSelected: onSuggestionSelected,
          suggestionBuilder: (context, suggestion, isHighlighted, tagColor) =>
              buildTagSuggestionItem(
                context,
                suggestion,
                isHighlighted,
                tagColor,
                thumbnailManager: TagThumbnailManager.instance,
                hierarchyManager: TagHierarchyManager.instance,
              ),
          decoration: InputDecoration(
            filled: CbDecorations.desktop,
            hintText: scope != null
                ? l10n.childTagHint(scope)
                : hintText ?? l10n.enterTagName,
            prefixIcon: Icon(
              PhosphorIconsLight.tag,
              size: CbSizes.iconMd,
              color: colors.icon,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: CbSizes.controlMd,
            ),
            suffixIcon: isDesktopPlatform && scope == null
                ? CbTooltip(
                    message: l10n.addTag,
                    child: CbKbd([KeyCaps.enter], height: 18),
                  )
                : null,
            suffixIconConstraints: const BoxConstraints(
              minWidth: CbSizes.controlXs,
            ),
            border: CbDecorations.desktop ? null : const UnderlineInputBorder(),
            enabledBorder: CbDecorations.desktop
                ? null
                : UnderlineInputBorder(
                    borderSide: BorderSide(color: colors.strokeSubtle),
                  ),
            focusedBorder: CbDecorations.desktop
                ? null
                : UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: colors.accent.base,
                      width: CbStrokes.emphasis,
                    ),
                  ),
          ),
          style: CbTypography.bodyLg,
          onChanged: (updated) {
            for (final tag in tags) {
              if (!updated.contains(tag)) onRemoved(tag);
            }
          },
          onTextChanged: onTextChanged,
          onSubmitted: onSubmitted,
          chipBuilder: (context, tag) => TagInputChip(
            tag: tag,
            label: chipLabel?.call(tag),
            tooltip: chipTooltip?.call(tag),
            onDeleted: onRemoved,
            onSelected: onChipTapped ?? (_) {},
          ),
        ),
      ),
    );
  }
}
