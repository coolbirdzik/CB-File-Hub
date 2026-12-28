import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_thumbnail_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_hierarchy_manager.dart';
import 'package:cb_file_manager/ui/widgets/tag_chip.dart';
import 'package:cb_file_manager/helpers/tags/tag_color_manager.dart';
import 'package:cb_file_manager/config/languages/app_localizations.dart';

/// The compact icon + label heading of a tag group (recent, popular, browse).
class TagSectionHeading extends StatelessWidget {
  const TagSectionHeading({
    super.key,
    required this.icon,
    required this.label,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final c = context.cbColors;
    return Row(
      children: [
        Icon(icon, size: CbSizes.iconSm, color: iconColor ?? c.iconSubtle),
        const SizedBox(width: CbSpacing.xs + CbSpacing.xxs),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CbTypography.labelSm.copyWith(color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// Widget to display a list of recently used tags with animation and hover effects
class RecentTagsWidget extends StatefulWidget {
  final Function(String) onTagSelected;
  final int limit;
  final Future<List<String>> Function(int limit)? loadRecentTags;

  const RecentTagsWidget({
    super.key,
    required this.onTagSelected,
    this.limit = 20,
    this.loadRecentTags,
    this.compact = false,
    this.refreshVersion = 0,
  });

  /// Refresh at a new editing session, rather than shuffling buttons every
  /// time a tag is assigned and the parent rebuilds.
  final int refreshVersion;

  /// Small muted heading, for a host whose own section titles are smaller
  /// than the dialog-sized default.
  final bool compact;

  @override
  State<RecentTagsWidget> createState() => _RecentTagsWidgetState();
}

class _RecentTagsWidgetState extends State<RecentTagsWidget> {
  late Future<List<String>> _recentTags;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RecentTagsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.limit != widget.limit ||
        oldWidget.refreshVersion != widget.refreshVersion) {
      _load();
    }
  }

  void _load() {
    _recentTags =
        widget.loadRecentTags?.call(widget.limit) ??
        TagManager.getRecentTags(limit: widget.limit);
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return FutureBuilder<List<String>>(
      future: _recentTags,
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const SizedBox.shrink();
        }

        final recentTags = snapshot.data ?? [];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (compact)
              TagSectionHeading(
                icon: PhosphorIconsLight.clockCounterClockwise,
                label: AppLocalizations.of(context)!.recentTags,
              )
            else
              Row(
                children: [
                  Icon(
                    PhosphorIconsLight.clockCounterClockwise,
                    size: 18,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.grey[400]
                        : Colors.grey[700],
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.recentTags,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            SizedBox(height: compact ? CbSpacing.xs + CbSpacing.xxs : 12),
            AnimatedTagList(
              tags: recentTags,
              onTagSelected: widget.onTagSelected,
            ),
          ],
        );
      },
    );
  }
}

/// An animated tag list that shows tags with hover effects and animations
class AnimatedTagList extends StatelessWidget {
  final List<String> tags;
  final Map<String, int>? counts;
  final Function(String) onTagSelected;

  const AnimatedTagList({
    super.key,
    required this.tags,
    required this.onTagSelected,
    this.counts,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8.0,
      runSpacing: 8.0,
      children: tags.map((tag) {
        final count = counts != null ? counts![tag] : null;
        final displayText = count != null ? '$tag ($count)' : tag;

        return AnimatedTagChip(
          tag: tag,
          displayText: displayText,
          onTap: () => onTagSelected(tag),
        );
      }).toList(),
    );
  }
}

/// An animated tag chip with hover effects
class AnimatedTagChip extends StatefulWidget {
  final String tag;
  final String displayText;
  final VoidCallback onTap;

  const AnimatedTagChip({
    super.key,
    required this.tag,
    required this.onTap,
    required this.displayText,
  });

  @override
  State<AnimatedTagChip> createState() => _AnimatedTagChipState();
}

class _AnimatedTagChipState extends State<AnimatedTagChip>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late final TagColorManager _colorManager = TagColorManager.instance;
  late final TagThumbnailManager _thumbnailManager =
      TagThumbnailManager.instance;
  late final TagHierarchyManager _hierarchyManager =
      TagHierarchyManager.instance;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 1.05,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _colorManager.addListener(_colorChanged);
  }

  void _colorChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _colorManager.removeListener(_colorChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    // getTagColor never returns null — an unassigned tag still gets a colour
    // derived from its hash — so the tag colour always drives the chip.
    final tagColor = _colorManager.getTagColor(widget.tag);

    final Color foregroundColor = TagChipStyle.readableOn(
      TagChipStyle.background(tagColor, isDark: isDark, hovered: _isHovered),
    );
    final Color textColor = foregroundColor;
    final Color iconColor = foregroundColor.withValues(alpha: 0.92);

    final chip = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _isHovered = true);
        _controller.forward();
      },
      onExit: (_) {
        setState(() => _isHovered = false);
        _controller.reverse();
      },
      child: GestureDetector(
        onTap: () {
          _controller.forward().then((_) => _controller.reverse());
          widget.onTap();
        },
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            // Flat: hover lifts the chip by scale and a stronger tint, not
            // by an elevation shadow or an outline.
            return Transform.scale(
              scale: _scaleAnimation.value,
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  decoration: TagChipStyle.decoration(
                    tagColor,
                    isDark: isDark,
                    hovered: _isHovered,
                  ),
                  padding: TagChipStyle.padding,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: TagChipStyle.iconExtent,
                        child: Center(
                          child: _buildLeadingWidget(iconColor, tagColor),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          widget.displayText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TagChipStyle.labelStyle(
                            context,
                          ).copyWith(color: textColor),
                        ),
                      ),
                      if (_isHovered) ...[
                        const SizedBox(width: 4),
                        Icon(
                          PhosphorIconsLight.plusCircle,
                          size: 14,
                          color: iconColor,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    final parents = _hierarchyManager.getParents(widget.tag);
    return parents.isEmpty
        ? chip
        : Tooltip(
            message:
                '${widget.displayText}\n${AppLocalizations.of(context)!.parentTagLabel}: ${parents.join(', ')}',
            child: chip,
          );
  }

  /// Builds thumbnail image or tag icon as the leading widget.
  Widget _buildLeadingWidget(Color iconColor, Color tagColor) {
    final thumbnailPath = _thumbnailManager.getThumbnailSync(widget.tag);
    if (thumbnailPath != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Image.file(
          File(thumbnailPath),
          width: TagChipStyle.iconExtent,
          height: TagChipStyle.iconExtent,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(
            PhosphorIconsLight.tag,
            size: TagChipStyle.iconSize,
            color: iconColor,
          ),
        ),
      );
    }
    return Icon(
      _hierarchyManager.isParent(widget.tag)
          ? PhosphorIconsLight.treeStructure
          : PhosphorIconsLight.tag,
      size: TagChipStyle.iconSize,
      color: iconColor,
    );
  }
}
