import 'package:cb_file_manager/services/media/subtitle_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SubtitlePreferences> load([
    Map<String, Object> values = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SubtitlePreferences.shared(await SharedPreferences.getInstance());
  }

  test('new installs default to Whisper Large v3 Turbo Q5', () async {
    final prefs = await load();
    expect(prefs.speechModel, 'whisper/large-v3-turbo-q5_0');
    await prefs.keepLegacySpeechDefault(const []);
    expect(prefs.speechModel, 'whisper/large-v3-turbo-q5_0');
  });

  test(
    'keeps an installed old default when no model was ever chosen',
    () async {
      final prefs = await load();
      await prefs.keepLegacySpeechDefault(const ['whisper/small']);
      expect(prefs.speechModel, 'whisper/small');
    },
  );

  test(
    'uses Turbo Q5 when it is installed alongside the old default',
    () async {
      final prefs = await load();
      await prefs.keepLegacySpeechDefault(const [
        'whisper/small',
        'whisper/large-v3-turbo-q5_0',
      ]);
      expect(prefs.speechModel, 'whisper/large-v3-turbo-q5_0');
    },
  );

  test('never overrides an explicit choice', () async {
    final prefs = await load({'ai_subtitles_speech': 'whisper/base'});
    await prefs.keepLegacySpeechDefault(const ['whisper/small']);
    expect(prefs.speechModel, 'whisper/base');
  });

  test('new installs translate with Hy-MT3 1.8B', () async {
    final prefs = await load();
    await prefs.keepLegacyDefaults(const []);
    expect(prefs.translationModel, 'tencent/Hy-MT3-1.8B-GGUF');
  });

  test(
    'keeps an installed Hy-MT2 1.8B when no translator was chosen',
    () async {
      final prefs = await load();
      await prefs.keepLegacyDefaults(const [
        'whisper/small',
        'tencent/Hy-MT2-1.8B-GGUF',
      ]);
      expect(prefs.speechModel, 'whisper/small');
      expect(prefs.translationModel, 'tencent/Hy-MT2-1.8B-GGUF');
    },
  );

  test('uses Hy-MT3 when it is installed alongside Hy-MT2', () async {
    final prefs = await load();
    await prefs.keepLegacyDefaults(const [
      'tencent/Hy-MT2-1.8B-GGUF',
      'tencent/Hy-MT3-1.8B-GGUF',
    ]);
    expect(prefs.translationModel, 'tencent/Hy-MT3-1.8B-GGUF');
  });

  test('never overrides an explicit translator', () async {
    final prefs = await load({
      'ai_subtitles_translation': 'IndexTeam/Index-Translate-2B-GGUF',
    });
    await prefs.keepLegacyDefaults(const ['tencent/Hy-MT2-1.8B-GGUF']);
    expect(prefs.translationModel, 'IndexTeam/Index-Translate-2B-GGUF');
  });
}
