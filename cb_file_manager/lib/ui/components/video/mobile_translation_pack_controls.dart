import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../config/translation_helper.dart';
import '../../../services/media/mobile_translation_packs.dart';
import '../../../services/media/subtitle_languages.dart';
import 'subtitle_download_progress.dart';

class MobileTranslationPackControls extends StatelessWidget {
  const MobileTranslationPackControls({
    super.key,
    required this.packs,
    required this.languages,
    required this.selected,
  });
  final MobileTranslationPacks packs;
  final Set<String> languages;
  final bool selected;

  Future<void> _add(BuildContext context) async {
    final options = packs.downloadable.toList()
      ..sort(
        (a, b) => subtitleLanguageEnglishName(
          a,
        ).compareTo(subtitleLanguageEnglishName(b)),
      );
    final code = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          itemCount: options.length,
          itemBuilder: (context, index) {
            final language = options[index];
            return ListTile(
              title: Text(subtitleLanguageEnglishName(language)),
              trailing: const Icon(PhosphorIconsLight.downloadSimple),
              onTap: () => Navigator.pop(context, language),
            );
          },
        ),
      ),
    );
    if (code != null) await packs.change(code, remove: false);
  }

  Future<void> _remove(BuildContext context, String code) async {
    final l = context.tr;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(subtitleLanguageEnglishName(code)),
        content: Text(l.laRemoveModelConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.uninstallModel),
          ),
        ],
      ),
    );
    if (confirmed == true) await packs.change(code, remove: true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.tr;
    final codes = {
      ...languages,
      ...packs.busy,
      ...packs.installed,
      ...packs.errors.keys,
    }..remove('en');
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      selected
                          ? '≈30 MB / ${l.language}'
                          : MobileTranslationPacks.name,
                      style: small,
                    ),
                    if (selected)
                      Image.asset(
                        Theme.of(context).brightness == Brightness.dark
                            ? 'assets/images/google-translate-white.png'
                            : 'assets/images/google-translate-color.png',
                        key: const ValueKey('google-translate-badge'),
                        height: 14,
                        semanticLabel: 'Powered by Google Translate',
                      ),
                  ],
                ),
              ),
              if (selected && packs.downloadable.isNotEmpty)
                IconButton(
                  tooltip: l.download,
                  icon: const Icon(PhosphorIconsLight.plus, size: 20),
                  onPressed: () => _add(context),
                ),
              IconButton(
                tooltip: l.about,
                icon: const Icon(PhosphorIconsLight.info, size: 20),
                onPressed: () => launchUrl(
                  Uri.parse(
                    'https://cloud.google.com/translate/attribution#disclaimer',
                  ),
                ),
              ),
            ],
          ),
          if (packs.loadError != null) ...[
            Text(
              '${MobileTranslationPacks.name} · ${l.cloudStatusUnavailable}',
              style: small,
            ),
            TextButton(onPressed: packs.refresh, child: Text(l.retry)),
          ],
          for (final code in codes) ...[
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(subtitleLanguageEnglishName(code)),
                    if (packs.installed.contains(code))
                      Text(l.localModelInstalledBadge, style: small),
                  ],
                ),
                if (packs.downloading(code))
                  SubtitleDownloadProgress(
                    key: ValueKey('pack-progress-$code'),
                    fraction: packs.progress(code),
                  )
                else if (packs.busy.contains(code))
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (packs.installed.contains(code))
                  IconButton(
                    tooltip: l.uninstallModel,
                    icon: const Icon(PhosphorIconsLight.trash, size: 20),
                    onPressed: () => _remove(context, code),
                  )
                else if (packs.available.contains(code))
                  TextButton(
                    key: ValueKey('download-pack-$code'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                    onPressed: () => packs.change(code, remove: false),
                    child: Text(
                      packs.errors.containsKey(code) ? l.retry : l.download,
                    ),
                  )
                else if (packs.available.isNotEmpty)
                  const Icon(PhosphorIconsLight.warning),
              ],
            ),
            if (packs.available.isNotEmpty && !packs.available.contains(code))
              Text(
                'Google ML Kit · ${l.cloudStatusUnavailable}\n${l.aiModelTranslation} → Hy-MT3',
                style: small,
              ),
            if (packs.errors[code] case final message?)
              Text(
                message,
                style: small?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
