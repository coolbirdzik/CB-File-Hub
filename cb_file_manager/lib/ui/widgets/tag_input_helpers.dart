import 'dart:io';
import 'dart:isolate';
import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/core/text_utils.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_hierarchy_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_thumbnail_manager.dart';
import 'package:cb_file_manager/utils/app_logger.dart';

// ─────────────────────────────────────────────────────────────────────────
// Shared tag-hierarchy helpers (parent:child syntax + autocomplete)
//
// Used by the assignment modal and the properties pane.

/// Result of parsing a "parent:child1,child2" style input.
class ParsedHierarchyInput {
  const ParsedHierarchyInput(this.parentName, this.childNames);
  final String parentName;
  final List<String> childNames;

  bool get isValid => parentName.isNotEmpty && childNames.isNotEmpty;
}

/// Parses "parent:child1, child2" input into a parent name and its children.
/// Returns null when there is no colon (not a hierarchy input).
ParsedHierarchyInput? parseHierarchyInput(String input) {
  final colonIndex = input.indexOf(':');
  if (colonIndex < 0) return null;

  final parentName = input.substring(0, colonIndex).trim();
  final childrenPart = input.substring(colonIndex + 1).trim();

  final childNames = childrenPart
      .split(',')
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .toList(growable: false);

  return ParsedHierarchyInput(parentName, childNames);
}

/// Reuse folded keys for the lifetime of one modal, including when users
/// repeatedly refine a query. Keep the original spelling for display.
class TagSuggestionIndex {
  TagSuggestionIndex._(Set<String> tags)
    : _keys = {for (final tag in tags) tag: TextUtils.searchKey(tag)};

  static Future<TagSuggestionIndex> build(Set<String> tags) async {
    if (tags.length < 1000) return TagSuggestionIndex._(tags);
    return Isolate.run(() => TagSuggestionIndex._(tags));
  }

  final Map<String, String> _keys;

  Iterable<String> matches(String query) {
    final words = TextUtils.searchWords(query);
    return _keys.entries
        .where((e) => words.every(e.value.contains))
        .map((e) => e.key);
  }
}

/// Computes autocomplete suggestions for a tag input, honoring the
/// "parent:child" hierarchy syntax.
///
/// - When the query contains ":", suggests existing children of the typed
///   parent (filtered by the partial child being typed, comma-aware).
/// - Otherwise runs a regular tag search ordered by [rankTagSuggestions].
///
/// [isSelected] excludes tags already chosen. Results are capped at 10.
Future<List<String>> computeTagSuggestions(
  String query, {
  required TagHierarchyManager hierarchyManager,
  required bool Function(String tag) isSelected,
  TagSuggestionIndex? index,
}) async {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return const <String>[];

  // parent:child context — suggest existing children of the parent.
  final colonIndex = trimmed.indexOf(':');
  if (colonIndex >= 0) {
    final parentPart = trimmed.substring(0, colonIndex).trim();
    final childPart = trimmed.substring(colonIndex + 1).trim();

    if (parentPart.isNotEmpty) {
      final children = hierarchyManager.getChildren(parentPart);

      if (childPart.isEmpty) {
        return children
            .where((c) => !isSelected(c))
            .take(10)
            .toList(growable: false);
      }

      // Comma-separated: only match the partial entry being typed now.
      final existingChildren = childPart
          .split(',')
          .take(childPart.split(',').length - 1)
          .map((c) => c.trim().toLowerCase())
          .where((c) => c.isNotEmpty)
          .toSet();
      final currentPart = childPart.split(',').last.trim().toLowerCase();

      return children
          .where((c) {
            final normalized = c.toLowerCase();
            return !existingChildren.contains(normalized) &&
                !isSelected(c) &&
                (currentPart.isEmpty || normalized.contains(currentPart));
          })
          .take(10)
          .toList(growable: false);
    }
  }

  final suggestions =
      index?.matches(trimmed) ?? await TagManager.instance.searchTags(trimmed);
  return rankTagSuggestions(
    suggestions.where((tag) => !isSelected(tag)),
    trimmed,
    isParent: hierarchyManager.isParent,
    limit: 10,
  );
}

final _wordSeparators = RegExp(r'[\s_\-.:/()\[\]{}]+');

/// Orders matches by how well they fit [query]: exact, exact ignoring accents,
/// prefix, prefix ignoring accents, word start, then anywhere. Within a tier,
/// parents come first, then shorter names, then A-Z.
///
/// Search ignores accents, so "ro" matches "rõ" — but a plain A-Z sort puts
/// "rõ" after "robot" and even "bro"; ranking keeps the closest tag on top.
List<String> rankTagSuggestions(
  Iterable<String> tags,
  String query, {
  bool Function(String tag)? isParent,
  int? limit,
}) {
  final lower = query.trim().toLowerCase();
  final folded = TextUtils.normalizeForSearch(lower);
  int tier(String tag) {
    final tagLower = tag.toLowerCase();
    final tagFolded = TextUtils.normalizeForSearch(tagLower);
    if (tagLower == lower) return 0;
    if (tagFolded == folded) return 1;
    if (tagLower.startsWith(lower)) return 2;
    if (tagFolded.startsWith(folded)) return 3;
    if (tagFolded.split(_wordSeparators).any((w) => w.startsWith(folded))) {
      return 4;
    }
    return 5;
  }

  final tiers = {for (final tag in tags) tag: tier(tag)};
  final parents = {
    for (final tag in tiers.keys) tag: isParent?.call(tag) ?? false,
  };
  int compare(String a, String b) {
    final byTier = tiers[a]!.compareTo(tiers[b]!);
    if (byTier != 0) return byTier;
    if (parents[a] != parents[b]) return parents[a]! ? -1 : 1;
    final byLength = a.length.compareTo(b.length);
    if (byLength != 0) return byLength;
    return TextUtils.compareAlphabetically(a, b);
  }

  if (limit == null || tiers.length <= limit) {
    return tiers.keys.toList()..sort(compare);
  }
  // Only the first ten matches are displayed. Avoid sorting the full catalog
  // (and folding names repeatedly) for a broad one-letter query.
  if (limit <= 0) return [];
  final best = <String>[];
  for (final tag in tiers.keys) {
    if (best.length == limit && compare(tag, best.last) >= 0) continue;
    var i = best.length;
    while (i > 0 && compare(tag, best[i - 1]) < 0) {
      i--;
    }
    best.insert(i, tag);
    if (best.length > limit) best.removeLast();
  }
  return best;
}

/// Given the current draft text and a picked suggestion, reconstructs the full
/// text that should be added.
///
/// In "parent:child" context the suggestion is the child tag, so the parent
/// prefix (and any earlier comma-separated children) are preserved. Otherwise
/// the suggestion is returned as-is.
String resolvePickedSuggestion(String draftText, String suggestion) {
  final colonIndex = draftText.indexOf(':');
  if (colonIndex >= 0) {
    final parentPart = draftText.substring(0, colonIndex).trim();
    final childrenPart = draftText.substring(colonIndex + 1);
    if (parentPart.isNotEmpty) {
      final commaIndex = childrenPart.lastIndexOf(',');
      final prefix = commaIndex >= 0
          ? childrenPart.substring(0, commaIndex + 1)
          : '';
      return '$parentPart:$prefix${suggestion.trim()}';
    }
  }
  return suggestion;
}

/// Persists a parent:child hierarchy: ensures both tags exist and links them.
/// Fire-and-forget friendly (awaited internally but errors are logged).
Future<void> createHierarchyRelationships(
  TagHierarchyManager hierarchyManager,
  String parentName,
  List<String> childNames, {
  bool throwOnFailure = false,
}) async {
  final parentSaved = await TagManager.addStandaloneTag(parentName);
  if (!parentSaved && throwOnFailure) {
    throw StateError('Could not save tag $parentName');
  }
  for (final childName in childNames) {
    final childSaved = await TagManager.addStandaloneTag(childName);
    if (!childSaved && throwOnFailure) {
      throw StateError('Could not save tag $childName');
    }
    final ok = await hierarchyManager.addChild(parentName, childName);
    if (!ok) {
      AppLogger.warning(
        '[ManageTags] Failed to create hierarchy',
        error: 'parent=$parentName child=$childName',
      );
      if (throwOnFailure) {
        throw StateError('Could not link $parentName:$childName');
      }
    }
  }
}

/// Tag result content shared by autocomplete and the editor's quick picks.
Widget buildTagSuggestionItem(
  BuildContext context,
  String suggestion,
  bool isHighlighted,
  Color tagColor, {
  required TagThumbnailManager thumbnailManager,
  required TagHierarchyManager hierarchyManager,
  Widget? trailing,
}) {
  final l10n = AppLocalizations.of(context)!;
  final colors = context.cbColors;
  final thumbnailPath = thumbnailManager.getThumbnailSync(suggestion);
  final parents = hierarchyManager.getParents(suggestion);
  final children = hierarchyManager.getChildren(suggestion);
  final hierarchy = [
    if (parents.isNotEmpty) '${l10n.parentTagLabel}: ${parents.join(', ')}',
    if (children.isNotEmpty)
      '${l10n.childTagCount(children.length)}: ${children.take(3).join(', ')}${children.length > 3 ? '…' : ''}',
  ].join(' · ');
  final icon = Icon(
    hierarchyManager.isParent(suggestion)
        ? PhosphorIconsLight.treeStructure
        : PhosphorIconsLight.tag,
    size: CbSizes.iconSm,
    color: tagColor,
  );

  return Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: CbSpacing.sm,
      vertical: CbSpacing.xs,
    ),
    child: Row(
      children: [
        CbSurface(
          width: CbSizes.controlXs,
          height: CbSizes.controlXs,
          radius: CbRadii.sm,
          color: colors.fill,
          clip: true,
          child: thumbnailPath == null
              ? icon
              : Image.file(
                  File(thumbnailPath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => icon,
                ),
        ),
        const SizedBox(width: CbSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                suggestion,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CbTypography.body.copyWith(
                  fontWeight: isHighlighted
                      ? CbTypography.semibold
                      : CbTypography.regular,
                  color: colors.textPrimary,
                ),
              ),
              if (hierarchy.isNotEmpty)
                Text(
                  hierarchy,
                  style: CbTypography.bodySm.copyWith(
                    color: colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: CbSpacing.sm),
          trailing,
        ] else if (isHighlighted) ...[
          const SizedBox(width: CbSpacing.sm),
          Icon(
            PhosphorIconsLight.arrowBendDownLeft,
            size: CbSizes.iconSm,
            color: colors.iconSubtle,
          ),
        ],
      ],
    ),
  );
}
