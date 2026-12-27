import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/local_ai/local_model_notes.dart';
import 'package:cb_file_manager/services/local_ai/subtitle_model_catalog.dart';

String? speechErrorLabel(AppLocalizations l, String modelId) {
  final row = SpeechBenchmark.originalFor(modelId);
  if (row != null) {
    return '${l.aiOriginalSpeechError} · FLEURS · ${l.aiSpeechAverage} ${row.average.toStringAsFixed(2)}%'
        '\n${l.aiSpeechJapanese} ${row.japanese.toStringAsFixed(2)}% · ${l.aiSpeechVietnamese} ${row.vietnamese.toStringAsFixed(2)}%';
  }
  final result = SpeechBenchmark.otherError(modelId);
  if (result == null) return null;
  final localized = result
      .replaceAll('JA CER', l.aiSpeechJapanese)
      .replaceAll('VI WER', l.aiSpeechVietnamese)
      .replaceAll('EN OOD', '${l.aiShortEnglish} · OOD');
  return '${l.aiOriginalSpeechError} · $localized';
}

/// Speed, quality and memory of a subtitle model, then the publisher's own
/// result when there is one. Nothing for models without a profile.
class SubtitleModelPerformance extends StatelessWidget {
  final String modelId;

  const SubtitleModelPerformance({super.key, required this.modelId});

  @override
  Widget build(BuildContext context) {
    final profile = SubtitleModelCatalog.profiles[modelId];
    if (profile == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final muted = TextStyle(fontSize: 12, color: colors.textSecondary);
    final benchmark =
        speechErrorLabel(l, modelId) ?? localModelNotes[modelId]?.benchmark;
    return Column(
      key: ValueKey('subtitle-model-performance:$modelId'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Wrap(
          spacing: CbSpacing.lg,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (SubtitleModelCatalog.rank(modelId) case final rank?)
              Text(
                '#$rank',
                style: muted.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colors.accent.text,
                ),
              ),
            _Meter(label: l.aiModelSpeed, value: profile.speed, style: muted),
            _Meter(
              label: l.aiModelQuality,
              value: profile.quality,
              style: muted,
            ),
            Text('RAM ~${formatRam(profile.ramGb)}', style: muted),
          ],
        ),
        if (benchmark != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  PhosphorIconsLight.chartBar,
                  size: 14,
                  color: colors.icon,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(benchmark, style: muted)),
            ],
          ),
      ],
    );
  }

  /// The same ratings on one line for a dropdown row, [inlineWidth] wide:
  /// icons stand in for the labels so every row's meters line up.
  static Widget inline(BuildContext context, String modelId) {
    final profile = SubtitleModelCatalog.profiles[modelId];
    if (profile == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final muted = TextStyle(
      fontSize: 12,
      color: context.cbColors.textSecondary,
    );
    return Row(
      key: ValueKey('subtitle-model-performance-inline:$modelId'),
      children: [
        _Meter(
          label: l.aiModelSpeed,
          icon: PhosphorIconsLight.lightning,
          value: profile.speed,
          style: muted,
        ),
        const SizedBox(width: CbSpacing.md),
        _Meter(
          label: l.aiModelQuality,
          icon: PhosphorIconsLight.star,
          value: profile.quality,
          style: muted,
        ),
        const SizedBox(width: CbSpacing.md),
        Expanded(
          child: Text(
            'RAM ${formatRam(profile.ramGb)}',
            style: muted,
            textAlign: TextAlign.end,
            maxLines: 1,
            softWrap: false,
          ),
        ),
      ],
    );
  }

  /// Two compact meters, their gaps and room for "RAM 1.5 GB".
  static const double inlineWidth =
      2 * _Meter.compactWidth + 2 * CbSpacing.md + 76;

  /// 0.3 → "300 MB", 1.0 → "1 GB", 1.5 → "1.5 GB".
  static String formatRam(double gb) {
    if (gb < 1) return '${(gb * 1000).round()} MB';
    final whole = gb == gb.roundToDouble();
    return '${whole ? gb.round() : gb.toStringAsFixed(1)} GB';
  }
}

/// A label and five segments, [value] of them filled. With an [icon] the
/// icon replaces the visible label and the segments shrink, for a list row.
class _Meter extends StatelessWidget {
  final String label;
  final IconData? icon;
  final int value;
  final TextStyle style;

  const _Meter({
    required this.label,
    required this.value,
    required this.style,
    this.icon,
  });

  static const int _max = 5;

  /// Icon 12, gap 4, five 8px segments with 2px gaps.
  static const double compactWidth = 12 + 4 + _max * (8 + 2);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label $value/$_max',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: style.color),
            const SizedBox(width: 4),
          ] else ...[
            Text(label, style: style),
            const SizedBox(width: 8),
            Text('$value/$_max', style: style),
            const SizedBox(width: 6),
          ],
          for (var i = 1; i <= _max; i++)
            Container(
              width: icon != null ? 8 : 14,
              height: 6,
              margin: EdgeInsetsDirectional.only(end: icon != null ? 2 : 3),
              decoration: BoxDecoration(
                color: i <= value
                    ? scheme.primary
                    : scheme.onSurface.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}
