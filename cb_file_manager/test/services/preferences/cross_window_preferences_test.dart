import 'dart:convert';

import 'package:cb_file_manager/helpers/tags/tag_color_manager.dart';
import 'package:cb_file_manager/models/ai/ai_message.dart';
import 'package:cb_file_manager/services/ai/ai_chat_history_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Every app window is its own engine with its own SharedPreferences cache.
/// Replacing the mock store's values after a window has loaded stands in for
/// another window saving: this window's cache still holds the old values.
/// Another window writes to the shared settings file; this window keeps its
/// cached [SharedPreferences] instance (unlike `setMockInitialValues`).
void otherWindowSaves(Map<String, Object> values) {
  SharedPreferencesStorePlatform.instance =
      InMemorySharedPreferencesStore.withData({
        for (final entry in values.entries) 'flutter.${entry.key}': entry.value,
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a tag colour saved here keeps colours another window saved', () async {
    final colors = TagColorManager.instance;
    await colors.initialize();
    await colors.setTagColor('mine', const Color(0xFF000001));

    final onDisk =
        jsonDecode(
              (await SharedPreferences.getInstance()).getString('tag_colors')!,
            )
            as Map<String, dynamic>;
    otherWindowSaves({
      'tag_colors': jsonEncode({...onDisk, 'theirs': 0xFF000002}),
    });

    await colors.setTagColor('mine', const Color(0xFF000003));
    final saved =
        jsonDecode(
              (await SharedPreferences.getInstance()).getString('tag_colors')!,
            )
            as Map<String, dynamic>;
    expect(saved, {'mine': 0xFF000003, 'theirs': 0xFF000002});
    expect(colors.getTagColor('theirs'), const Color(0xFF000002));
  });

  test('saving a chat here keeps chats another window saved', () async {
    final history = AiChatHistoryService();
    AiMessage message(String text) => AiMessage(
      id: text,
      role: AiMessageRole.user,
      content: text,
      timestamp: DateTime(2026),
    );
    await history.saveConversation('mine', 'Mine', [message('a')]);
    // This window has the index cached; another window adds its chat.
    final prefs = await SharedPreferences.getInstance();
    final index = jsonDecode(prefs.getString('ai_conv_index')!) as List;
    // Swap only the backing store: this window keeps its cached instance.
    otherWindowSaves({
      for (final key in prefs.getKeys()) key: prefs.get(key)!,
      'ai_conv_index': jsonEncode([
        {
          ...(index.single as Map<String, dynamic>),
          'id': 'theirs',
          'title': 'Theirs',
        },
        ...index,
      ]),
      'ai_conv_theirs': jsonEncode([message('b').toJson()]),
    });

    expect(
      (await history.loadAllSummaries()).map((s) => s.id),
      containsAll(['mine', 'theirs']),
    );
    await history.saveConversation('mine', 'Mine', [message('c')]);
    expect(
      (await history.loadAllSummaries()).map((s) => s.id),
      containsAll(['mine', 'theirs']),
    );
    expect(await history.loadConversation('theirs'), hasLength(1));
  });
}
