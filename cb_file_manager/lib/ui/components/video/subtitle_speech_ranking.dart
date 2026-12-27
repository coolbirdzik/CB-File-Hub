import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../config/languages/app_localizations.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../services/local_ai/subtitle_model_catalog.dart';

import '../../../models/local_ai/local_ai_advisor_model.dart';
import 'subtitle_model_performance.dart';

class SpeechRankingButton extends StatelessWidget {
  const SpeechRankingButton({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return CbButton(
      key: const ValueKey('subtitle-speech-ranking'),
      icon: PhosphorIconsLight.chartBar,
      size: CbButtonSize.sm,
      variant: CbButtonVariant.subtle,
      label: l.aiSpeechRanking,
      onPressed: () => CbDialog.show<void>(
        context: context,
        dialog: CbDialog(
          title: l.aiSpeechRanking,
          width: 580,
          content: const _SpeechRanking(),
        ),
      ),
    );
  }
}

class _SpeechRanking extends StatefulWidget {
  const _SpeechRanking();

  @override
  State<_SpeechRanking> createState() => _SpeechRankingState();
}

class _SpeechRankingState extends State<_SpeechRanking> {
  LocalModelPurpose? purpose = LocalModelPurpose.speech;
  SpeechMetric metric = SpeechMetric.average;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final muted = TextStyle(fontSize: 12, color: colors.textSecondary);
    final ranked = SpeechBenchmark.ranked(metric);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: CbSpacing.xs,
          runSpacing: CbSpacing.xs,
          children: [
            for (final tab in [
              LocalModelPurpose.speech,
              LocalModelPurpose.translation,
              null,
            ])
              CbButton(
                key: ValueKey('rank-group:${tab?.name ?? "fleurs"}'),
                size: CbButtonSize.sm,
                variant: purpose == tab
                    ? CbButtonVariant.primary
                    : CbButtonVariant.secondary,
                label: switch (tab) {
                  LocalModelPurpose.speech => l.aiModelSpeech,
                  LocalModelPurpose.translation => l.aiModelTranslation,
                  _ => 'FLEURS',
                },
                onPressed: () => setState(() => purpose = tab),
              ),
          ],
        ),
        const SizedBox(height: CbSpacing.md),
        if (purpose != null) ...[
          Text(l.aiModelPerformanceHint, style: muted),
          if (purpose == LocalModelPurpose.speech) ...[
            const SizedBox(height: CbSpacing.xs),
            Text(l.aiSpeechComparisonHint, style: muted),
          ],
          const SizedBox(height: CbSpacing.sm),
          for (final entry in SubtitleModelCatalog.forPurpose(purpose!))
            _RankedModel(entry),
        ] else ...[
          Text(l.aiSpeechErrorHint),
          const SizedBox(height: CbSpacing.md),
          Wrap(
            spacing: CbSpacing.xs,
            runSpacing: CbSpacing.xs,
            children: [
              for (final option in SpeechMetric.values)
                Semantics(
                  selected: option == metric,
                  child: CbButton(
                    key: ValueKey('speech-rank:${option.name}'),
                    variant: option == metric
                        ? CbButtonVariant.primary
                        : CbButtonVariant.secondary,
                    size: CbButtonSize.sm,
                    onPressed: () => setState(() => metric = option),
                    label: switch (option) {
                      SpeechMetric.average => l.aiSpeechAverage,
                      SpeechMetric.japanese => l.aiSpeechJapanese,
                      SpeechMetric.vietnamese => l.aiSpeechVietnamese,
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: CbSpacing.sm),
          for (final (index, model) in ranked.indexed) ...[
            Padding(
              key: ValueKey('speech-row:${model.name}'),
              padding: const EdgeInsets.symmetric(vertical: CbSpacing.sm),
              child: Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      '#${index + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: index == 0
                            ? colors.accent.text
                            : colors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          model.name,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        Text(
                          model.catalogId != null &&
                                  SubtitleModelCatalog.rank(model.catalogId!) !=
                                      null
                              ? l.aiSpeechCandidate
                              : l.aiSpeechReference,
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: CbSpacing.sm),
                  Text(
                    '${model.error(metric).toStringAsFixed(2)}%',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (index < ranked.length - 1) const Divider(height: 1),
          ],
          const SizedBox(height: CbSpacing.sm),
          Text(l.aiSpeechAvailability, style: muted),
        ],
      ],
    );
  }
}

class _RankedModel extends StatelessWidget {
  final HuggingFaceModelEntry entry;
  const _RankedModel(this.entry);
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final profile = SubtitleModelCatalog.profiles[entry.id]!;
    final rank = SubtitleModelCatalog.rank(entry.id);
    final bytes = entry.sizeBytes!;
    final size = bytes >= 1000000000
        ? '${(bytes / 1e9).toStringAsFixed(2)} GB'
        : '${(bytes / 1e6).round()} MB';
    return Container(
      key: ValueKey('rank-model:${entry.id}'),
      padding: const EdgeInsets.symmetric(vertical: CbSpacing.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.strokeSubtle)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '#$rank',
              style: TextStyle(
                color: rank == 1 ? colors.accent.text : colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                if (speechErrorLabel(l, entry.id) case final error?)
                  Text(
                    error,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                Text(
                  '${l.aiModelQuality} ${profile.quality}/5 · ${l.aiModelSpeed} ${profile.speed}/5',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: CbSpacing.sm),
          Text(size),
        ],
      ),
    );
  }
}
