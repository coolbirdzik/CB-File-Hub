import 'package:cb_file_manager/models/database/database_manager.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:material_ui/material_ui.dart';

/// Manages batch operations on file tags
class BatchTagManager {
  // Singleton instance
  static BatchTagManager? _instance;

  // Database manager
  static DatabaseManager? _databaseManager;

  // Static reference to UserPreferences
  static final UserPreferences _preferences = UserPreferences.instance;

  // Private constructor
  BatchTagManager._();

  /// Initialize the batch tag manager
  static Future<void> initialize() async {
    try {
      // Initialize user preferences
      await _preferences.init();

      // Initialize database manager
      _databaseManager = DatabaseManager.getInstance();
      await _databaseManager!.initialize();

      debugPrint('BatchTagManager initialized successfully');
    } catch (e) {
      debugPrint('Error initializing BatchTagManager: $e');
    }
  }

  /// Get the singleton instance
  static BatchTagManager getInstance() {
    _instance ??= BatchTagManager._();
    return _instance!;
  }

  /// Remove a tag from multiple files - static helper method
  static Future<bool> removeTagFromFilesStatic(
    List<String> filePaths,
    String tag,
  ) async {
    bool success = true;
    for (final path in filePaths) {
      if (!await TagManager.removeTag(path, tag)) {
        success = false;
      }
    }
    return success;
  }
}
