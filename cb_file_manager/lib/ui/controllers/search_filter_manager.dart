import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/ui/tab_manager/components/index.dart'
    as tab_components;

/// Manager for search and filter operations in folder list screens
///
/// This class provides static methods for:
/// - Showing search tips to users
/// - Building search results views
/// - Building filtered file views
class SearchFilterManager {
  /// Show search tip dialog to first-time users
  ///
  /// This displays a helpful dialog explaining how to use the search feature,
  /// and marks it as shown so it won't appear again.
  static Future<void> showSearchTip(BuildContext context) async {
    final prefs = UserPreferences.instance;
    await prefs.init();
    final shown = await prefs.getSearchTipShown();
    if (!shown && context.mounted) {
      await tab_components.showSearchTipsDialog(context);
      await prefs.setSearchTipShown(true);
    }
  }
}
