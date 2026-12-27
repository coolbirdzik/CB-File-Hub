import 'dart:ffi' show Abi;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/language_controller.dart';
import '../local_ai/subtitle_model_catalog.dart';
import 'subtitle_languages.dart';
import 'subtitle_srt.dart';

export 'subtitle_languages.dart';
export 'subtitle_srt.dart' show SubtitleFileMode;

enum SubtitleVad {
  silero('Silero VAD', 95.95, 9.41, 3.95),
  fireRed('FireRedVAD', 97.57, 2.69, 3.62),
  ten('TEN VAD', 95.19, 15.47, 2.95);

  // FireRedTeam/FireRedVAD, FLEURS-VAD-102. Publisher settings differ
  // from our postprocessing. These numbers measure detection, not timing.
  const SubtitleVad(this.label, this.f1, this.falseAlarm, this.miss);
  final String label;
  final double f1, falseAlarm, miss;

  static bool get tenSupported => Abi.current() == Abi.windowsX64;
  static final List<SubtitleVad> available = List.unmodifiable(
    values.where((v) => v != ten || tenSupported).toList()
      ..sort((a, b) => b.f1.compareTo(a.f1)),
  );
  static SubtitleVad parse(Object? raw) =>
      available.where((v) => v.name == raw).firstOrNull ?? silero;

  SubtitleVad forModel(String model) =>
      SubtitleModelCatalog.usesVad(model) ? this : silero;
}

/// Shared by Settings and every desktop player, including a separate video window.
class SubtitlePreferences extends ChangeNotifier {
  static SubtitlePreferences? _shared;
  static SubtitlePreferences shared(SharedPreferences prefs) {
    if (_shared == null || !identical(_shared!.prefs, prefs)) {
      _shared?.dispose();
      _shared = SubtitlePreferences(prefs);
    }
    return _shared!;
  }

  final SharedPreferences prefs;
  late String _snapshot = _signature;
  SubtitlePreferences(this.prefs) {
    LanguageController().languageNotifier.addListener(_localeChanged);
  }
  static const followApp = 'app';
  static const defaultSpeechModel = 'whisper/large-v3-turbo-q5_0';

  /// The default before [defaultSpeechModel]; installing a model never
  /// stores a choice, so users who only ever used it have no saved value.
  static const legacyDefaultSpeechModel = 'whisper/small';
  static const _speechKey = 'ai_subtitles_speech';

  bool get enabled => prefs.getBool('ai_subtitles_enabled') ?? false;
  String get speechModel => prefs.getString(_speechKey) ?? defaultSpeechModel;
  SubtitleVad get vad => SubtitleVad.parse(prefs.getString('ai_subtitles_vad'));
  Future<void> setVad(SubtitleVad value) => _set('vad', value.name);

  /// Keeps users on the old default when they installed it but never chose a
  /// model, instead of switching them to an uninstalled [defaultSpeechModel].
  Future<void> keepLegacySpeechDefault(Iterable<String> installedIds) async {
    if (prefs.containsKey(_speechKey)) return;
    final installed = installedIds.toSet();
    if (!installed.contains(legacyDefaultSpeechModel) ||
        installed.contains(defaultSpeechModel)) {
      return;
    }
    await setSpeechModel(legacyDefaultSpeechModel);
  }

  static const defaultTranslationModel = 'tencent/Hy-MT3-1.8B-GGUF';

  /// The default before [defaultTranslationModel], kept the same way as
  /// [legacyDefaultSpeechModel].
  static const legacyDefaultTranslationModel = 'tencent/Hy-MT2-1.8B-GGUF';
  static const _translationKey = 'ai_subtitles_translation';

  /// Keeps users on an installed old default of either step: see
  /// [keepLegacySpeechDefault] and [keepLegacyTranslationDefault].
  Future<void> keepLegacyDefaults(Iterable<String> installedIds) async {
    final installed = installedIds.toSet();
    await keepLegacySpeechDefault(installed);
    await keepLegacyTranslationDefault(installed);
  }

  /// Like [keepLegacySpeechDefault], for [legacyDefaultTranslationModel].
  Future<void> keepLegacyTranslationDefault(
    Iterable<String> installedIds,
  ) async {
    if (prefs.containsKey(_translationKey)) return;
    final installed = installedIds.toSet();
    if (!installed.contains(legacyDefaultTranslationModel) ||
        installed.contains(defaultTranslationModel)) {
      return;
    }
    await setTranslationModel(legacyDefaultTranslationModel);
  }

  String get translationModel =>
      prefs.getString(_translationKey) ?? defaultTranslationModel;
  String get sourceLanguage => prefs.getString('ai_subtitles_source') ?? 'auto';
  String get resolvedSourceLanguage {
    final supported = subtitleSourceLanguagesFor(speechModel);
    if (supported.containsKey(sourceLanguage)) return sourceLanguage;
    // A single-language model has no Auto option; use its only language.
    return subtitleModelDetectsLanguage(speechModel)
        ? 'auto'
        : supported.keys.single;
  }

  String get targetLanguage =>
      prefs.getString('ai_subtitles_target') ?? followApp;
  String get resolvedTarget => targetLanguage == followApp
      ? (prefs.getString('selected_language') ??
            LanguageController().currentLocale.languageCode)
      : targetLanguage;

  /// Not part of a session's settings signature: changing it never discards
  /// generated subtitles, it only changes what happens once they are done.
  SubtitleFileMode get fileMode {
    final mode = SubtitleFileMode.values
        .where((m) => m.name == prefs.getString('ai_subtitles_file_mode'))
        .firstOrNull;
    return mode != null && SubtitleFileMode.available.contains(mode)
        ? mode
        : SubtitleFileMode.appOnly;
  }

  Future<void> setFileMode(SubtitleFileMode value) =>
      _set('file_mode', value.name);

  String get _signature =>
      '$enabled|$speechModel|$vad|$translationModel|$sourceLanguage|$targetLanguage|$bilingual|$resolvedTarget|${fileMode.name}';

  /// Other desktop windows have their own preference cache.
  Future<void> refresh() async {
    final old = _snapshot;
    await prefs.reload();
    _snapshot = _signature;
    if (old != _snapshot) notifyListeners();
  }

  @override
  void notifyListeners() {
    _snapshot = _signature;
    super.notifyListeners();
  }

  bool get bilingual => prefs.getBool('ai_subtitles_bilingual') ?? false;
  Future<void> setEnabled(bool value) async {
    await prefs.setBool('ai_subtitles_enabled', value);
    notifyListeners();
  }

  Future<void> setSpeechModel(String value) => _set('speech', value);
  Future<void> setTranslationModel(String value) => _set('translation', value);
  Future<void> setSource(String value) => _set('source', value);
  Future<void> setTarget(String value) => _set('target', value);
  Future<void> setBilingual(bool value) async {
    await prefs.setBool('ai_subtitles_bilingual', value);
    notifyListeners();
  }

  Future<void> _set(String key, String value) async {
    await prefs.setString('ai_subtitles_$key', value);
    notifyListeners();
  }

  void _localeChanged() {
    if (targetLanguage == followApp) notifyListeners();
  }

  @override
  void dispose() {
    LanguageController().languageNotifier.removeListener(_localeChanged);
    super.dispose();
  }
}
