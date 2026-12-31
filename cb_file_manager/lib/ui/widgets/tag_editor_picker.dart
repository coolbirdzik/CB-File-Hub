import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/widgets/tag_browse_section.dart';
import 'package:cb_file_manager/utils/app_logger.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum _TagPickerFilter { all, recent, popular, favorites }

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

  @override
  State<TagEditorPicker> createState() => _TagEditorPickerState();
}

class _TagEditorPickerState extends State<TagEditorPicker> {
  static const _favoritesKey = 'favorite_tag_names';
  static final _savingFavorites = ValueNotifier(false);

  final _prefs = SharedPreferences.getInstance();
  late final _recentTags = TagManager.getRecentTags(
    limit: TagEditorPicker.quickPickLimit,
  );
  Future<Iterable<String>>? _popularTags;
  _TagPickerFilter _filter = _TagPickerFilter.all;

  @override
  void didUpdateWidget(TagEditorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The docked editor provides a new recent-tags snapshot on file changes.
    if (oldWidget.recentTags != widget.recentTags) _popularTags = null;
  }

  Future<void> _toggleFavorite(SharedPreferences prefs, String tag) async {
    if (_savingFavorites.value) return;
    final favorites = (prefs.getStringList(_favoritesKey) ?? []).toSet();
    if (!favorites.add(tag)) favorites.remove(tag);

    _savingFavorites.value = true;
    try {
      if (!await prefs.setStringList(_favoritesKey, favorites.toList())) {
        throw StateError('Could not save favorite tags');
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        '[TagEditorPicker] Could not save favorite tags',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        AppToast.error(context, AppLocalizations.of(context)!.operationFailed);
      }
      await prefs.reload();
    } finally {
      _savingFavorites.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final filters = [
      (_TagPickerFilter.all, l10n.allTags),
      (_TagPickerFilter.recent, l10n.recent),
      (_TagPickerFilter.popular, l10n.popularTags),
      (_TagPickerFilter.favorites, l10n.favoritesSection),
    ];
    if (_filter == _TagPickerFilter.popular) {
      _popularTags ??= TagManager.instance
          .getPopularTags(limit: TagEditorPicker.quickPickLimit)
          .then((tags) => tags.keys);
    }
    final colors = context.cbColors;
    final results = FutureBuilder<SharedPreferences>(
      future: _prefs,
      builder: (context, preferences) => FutureBuilder<List<String>>(
        future: widget.recentTags ?? _recentTags,
        builder: (context, recent) => FutureBuilder<Iterable<String>>(
          future: _popularTags,
          builder: (context, popular) {
            final tags = _filter == _TagPickerFilter.popular ? popular : recent;
            return _buildBrowser(preferences.data, tags.data ?? const []);
          },
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CbSurface(
            color: colors.fillSubtle,
            padding: const EdgeInsets.all(CbSpacing.xxs),
            child: Wrap(
              children: [
                for (final (filter, label) in filters)
                  _buildTab(context, filter, label),
              ],
            ),
          ),
        ),
        const SizedBox(height: CbSpacing.sm),
        if (widget.fillHeight) Expanded(child: results) else results,
      ],
    );
  }

  Widget _buildBrowser(SharedPreferences? prefs, Iterable<String> tags) {
    return ValueListenableBuilder<bool>(
      valueListenable: _savingFavorites,
      builder: (context, saving, _) {
        final favorites = (prefs?.getStringList(_favoritesKey) ?? []).toSet();
        final filterTags = switch (_filter) {
          _TagPickerFilter.all => null,
          _TagPickerFilter.recent || _TagPickerFilter.popular => {
            for (final tag in tags) tag.trim().toLowerCase(),
          },
          _TagPickerFilter.favorites => favorites,
        };
        return TagBrowseSection(
          selectedTags: widget.selectedTags,
          onTagSelected: widget.onTagSelected,
          onTagDeselected: widget.onTagDeselected,
          maxHeight: widget.browseMaxHeight,
          fillHeight: widget.fillHeight,
          refreshVersion: widget.browseRevision,
          filterTags: filterTags,
          favoriteTags: favorites,
          onToggleFavorite: prefs == null || saving
              ? null
              : (tag) => _toggleFavorite(prefs, tag),
        );
      },
    );
  }

  Widget _buildTab(
    BuildContext context,
    _TagPickerFilter filter,
    String label,
  ) {
    final colors = context.cbColors;
    final selected = _filter == filter;
    return Semantics(
      selected: selected,
      child: CbSurface(
        key: ValueKey('tag-picker-tab-${filter.name}'),
        selected: selected,
        semanticLabel: label,
        color: const Color(0x00000000),
        radius: CbRadii.sm,
        padding: const EdgeInsets.symmetric(
          horizontal: CbSpacing.sm,
          vertical: CbSpacing.xs + CbSpacing.xxs,
        ),
        onPressed: () => setState(() => _filter = filter),
        child: Text(
          label,
          style: CbTypography.label.copyWith(
            fontWeight: selected ? CbTypography.semibold : CbTypography.medium,
            color: selected ? colors.textPrimary : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
