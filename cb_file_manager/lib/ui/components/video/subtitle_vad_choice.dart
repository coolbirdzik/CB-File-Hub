import 'package:material_ui/material_ui.dart';

import '../../../config/languages/app_localizations.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../services/media/subtitle_preferences.dart';
import '../../../services/local_ai/subtitle_model_catalog.dart';

class SubtitleVadChoice extends StatelessWidget {
  final String speechModel;
  final SubtitleVad value;
  final ValueChanged<SubtitleVad> onChanged;

  const SubtitleVadChoice({
    super.key,
    required this.speechModel,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final supported = SubtitleModelCatalog.usesVad(speechModel);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: CbSpacing.md),
        CbSelect<SubtitleVad>(
          key: const ValueKey('subtitle-vad'),
          label: l.aiSubtitleVad,
          enabled: supported,
          value: supported ? value : null,
          placeholder: l.aiSubtitleVadBuiltIn,
          expand: true,
          items: [
            for (final (index, detector) in SubtitleVad.available.indexed)
              CbSelectItem(
                value: detector,
                label:
                    '#${index + 1}  ${detector.label}  ·  F1 ${detector.f1.toStringAsFixed(2)}%',
              ),
          ],
          onChanged: supported ? onChanged : null,
        ),
        const SizedBox(height: CbSpacing.xs),
        Text(
          supported
              ? l.aiSubtitleVadScore(
                  value.falseAlarm.toStringAsFixed(2),
                  value.miss.toStringAsFixed(2),
                )
              : l.aiSubtitleVadBuiltInHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (supported && value == SubtitleVad.ten) ...[
          const SizedBox(height: CbSpacing.xs),
          Text(
            l.aiSubtitleTenHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
