import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/main.dart' show goHome;

class RouteUtils {
  /// Shows a dialog with an acrylic (frosted glass) backdrop effect.
  ///
  /// Drop-in replacement for [showDialog]. Wraps [builder] output with a
  /// [BackdropFilter] blur and uses a lighter barrier so the blur is visible.
  static Future<T?> showAcrylicDialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    Color? barrierColor,
    String? barrierLabel,
    bool useSafeArea = true,
    bool useRootNavigator = true,
    RouteSettings? routeSettings,
  }) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.25),
      barrierLabel: barrierLabel,
      useSafeArea: useSafeArea,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      builder: (ctx) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: builder(ctx),
      ),
    );
  }

  // Remove redundant methods and keep only the most robust navigation method

  /// Safe pop for dialogs and modals - this is the main replacement for Navigator.pop(context)
  /// Use this instead of Navigator.pop(context) throughout the app
  static void safePopDialog(BuildContext context) {
    try {
      // Check if context is still mounted
      if (!context.mounted) {
        debugPrint('Context not mounted, cannot pop dialog');
        return;
      }

      // For dialogs, we can usually pop safely, but let's still check
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        // If we can't pop, this might be a root dialog, try to go home
        debugPrint('Cannot pop dialog, attempting to go home');
        goHome(context);
      }
    } catch (e) {
      debugPrint('Error in safe pop dialog: $e');
      // Last resort: try to go home
      try {
        if (context.mounted) {
          goHome(context);
        }
      } catch (homeError) {
        debugPrint('Failed to go home from dialog: $homeError');
      }
    }
  }
}
