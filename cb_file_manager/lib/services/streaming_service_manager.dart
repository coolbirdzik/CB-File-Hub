import 'dart:async';
import 'package:cb_file_manager/services/streaming/streaming_helper_base.dart';
// import 'package:cb_file_manager/services/streaming/native_smb_streaming_helper.dart';
import '../utils/app_logger.dart';

/// Manager for streaming services and helpers
class StreamingServiceManager {
  static final List<StreamingHelperBase> _helpers = [];
  static bool _initialized = false;

  /// Initialize the streaming service manager
  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Add native SMB streaming helper with highest priority
      // _helpers.add(NativeSmbStreamingHelper()); // Removed - using the shared media_kit backend

      // Sort helpers by priority (highest first)
      _helpers.sort((a, b) => (b).priority.compareTo((a).priority));

      _initialized = true;
    } catch (e) {
      AppLogger.error('Error initializing StreamingServiceManager', error: e);
      _initialized = true; // Mark as initialized even if there are errors
    }
  }
}
