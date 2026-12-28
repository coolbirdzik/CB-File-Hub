import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:uuid/uuid.dart';
import 'package:cb_file_manager/ui/utils/file_type_utils.dart';

/// Service for managing cached files from network sources
class NetworkFileCacheService {
  static final NetworkFileCacheService _instance =
      NetworkFileCacheService._internal();
  factory NetworkFileCacheService() => _instance;
  NetworkFileCacheService._internal();

  // Custom cache manager instance
  final _cacheManager = DefaultCacheManager();

  /// Check if a file is a video based on extension
  bool isVideoFile(String path) {
    return FileTypeUtils.isVideoFile(path);
  }

  /// Check if a file is an image based on extension
  bool isImageFile(String path) {
    return FileTypeUtils.isImageFile(path);
  }

  /// Get cache key for a file path
  String _getCacheKey(String path) {
    // Create a deterministic but unique key
    return 'network-${const Uuid().v5(Namespace.url.value, path)}';
  }

  /// Creates a stream that buffers data as it goes and forwards it to a controller
  /// This allows for progressive loading/streaming of content
  /// Returns a StreamSubscription that should be canceled when done
  StreamSubscription<List<int>> bufferStreamAndForward(
    String path,
    Stream<List<int>> sourceStream,
    StreamController<List<int>> targetController,
  ) {
    final cacheKey = _getCacheKey(path);
    final buffer = <int>[];
    int totalBytes = 0;
    // 4MB initial threshold for video streaming
    int nextCachingThreshold = 4096 * 1024;

    // Listen to the source stream
    final subscription = sourceStream.listen(
      (data) {
        // Add data to buffer
        buffer.addAll(data);
        totalBytes += data.length;

        // Forward to target controller
        if (!targetController.isClosed) {
          targetController.add(data);
        }

        // Periodically save buffer to cache
        if (totalBytes >= nextCachingThreshold) {
          _cacheBufferData(cacheKey, buffer);
          nextCachingThreshold =
              totalBytes + 4096 * 1024; // Cache every 4MB for video streaming
        }
      },
      onError: (error) {
        debugPrint('Error in network stream: $error');
        if (!targetController.isClosed) {
          targetController.addError(error);
          targetController.close();
        }
      },
      onDone: () async {
        // Save the complete buffer to cache
        await _cacheBufferData(cacheKey, buffer);

        // Close the target controller
        if (!targetController.isClosed) {
          targetController.close();
        }
      },
      cancelOnError: false,
    );

    // Clean up when target controller is closed
    targetController.onCancel = () {
      subscription.cancel();
    };

    return subscription;
  }

  // Helper to save buffer data to cache
  Future<void> _cacheBufferData(String key, List<int> buffer) async {
    try {
      if (buffer.isEmpty) return;

      final fileBytes = Uint8List.fromList(buffer);
      await _cacheManager.putFile(
        key,
        fileBytes,
        key: key,
        maxAge: const Duration(days: 7),
      );
    } catch (e) {
      debugPrint('Error caching buffer data: $e');
    }
  }

  /// Get cached file if available
  Future<File?> getCachedFile(String path) async {
    final cacheKey = _getCacheKey(path);
    final fileInfo = await _cacheManager.getFileFromCache(cacheKey);
    return fileInfo?.file;
  }
}
