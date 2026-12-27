import 'package:material_ui/material_ui.dart';

import '../../../config/translation_helper.dart';

/// A spinning ring indicates that the provider has not reported bytes yet.
/// The label starts at zero and advances only on confirmed samples.
class SubtitleDownloadProgress extends StatelessWidget {
  const SubtitleDownloadProgress({
    super.key,
    required this.fraction,
    this.detail,
  });

  final double? fraction;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = '${((fraction ?? 0) * 100).floor()}%';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 4,
        children: [
          Semantics(
            label: context.tr.downloadProgress,
            value: percent,
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    backgroundColor: theme.colorScheme.primary.withValues(
                      alpha: .15,
                    ),
                    value: fraction == 0 ? null : fraction,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  percent,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (detail != null)
            Text(
              detail!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
