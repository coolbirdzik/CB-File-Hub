import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../utils/app_logger.dart';

class FeaturedAlbumsService {
  static const String _configFileName = 'featured_albums_config.json';
  static FeaturedAlbumsService? _instance;

  static FeaturedAlbumsService get instance {
    _instance ??= FeaturedAlbumsService._();
    return _instance!;
  }

  FeaturedAlbumsService._();

  /// Get the config file path
  Future<String> _getConfigFilePath() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    return '${appDocDir.path}/$_configFileName';
  }

  /// Load featured albums configuration
  Future<FeaturedAlbumsConfig> loadConfig() async {
    try {
      final configPath = await _getConfigFilePath();
      final file = File(configPath);

      if (!await file.exists()) {
        // Return default config if file doesn't exist
        return FeaturedAlbumsConfig.defaultConfig();
      }

      final content = await file.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;
      return FeaturedAlbumsConfig.fromJson(json);
    } catch (e) {
      AppLogger.error('Error loading featured albums config', error: e);
      return FeaturedAlbumsConfig.defaultConfig();
    }
  }

  /// Save featured albums configuration
  Future<bool> saveConfig(FeaturedAlbumsConfig config) async {
    try {
      final configPath = await _getConfigFilePath();
      final file = File(configPath);

      final json = config.toJson();
      await file.writeAsString(jsonEncode(json));
      return true;
    } catch (e) {
      AppLogger.error('Error saving featured albums config', error: e);
      return false;
    }
  }

  /// Add an album to featured list
  Future<bool> addToFeatured(int albumId) async {
    try {
      final config = await loadConfig();
      if (!config.featuredAlbumIds.contains(albumId)) {
        config.featuredAlbumIds.add(albumId);
        return await saveConfig(config);
      }
      return true;
    } catch (e) {
      AppLogger.error('Error adding album to featured', error: e);
      return false;
    }
  }
}

class FeaturedAlbumsConfig {
  List<int> featuredAlbumIds;
  int maxFeaturedAlbums;
  bool autoSelectRecent;
  bool showInGalleryHub;

  FeaturedAlbumsConfig({
    required this.featuredAlbumIds,
    this.maxFeaturedAlbums = 4,
    this.autoSelectRecent = true,
    this.showInGalleryHub = true,
  });

  factory FeaturedAlbumsConfig.defaultConfig() {
    return FeaturedAlbumsConfig(
      featuredAlbumIds: [],
      maxFeaturedAlbums: 4,
      autoSelectRecent: true,
      showInGalleryHub: true,
    );
  }

  factory FeaturedAlbumsConfig.fromJson(Map<String, dynamic> json) {
    return FeaturedAlbumsConfig(
      featuredAlbumIds: List<int>.from(json['featuredAlbumIds'] ?? []),
      maxFeaturedAlbums: json['maxFeaturedAlbums'] ?? 4,
      autoSelectRecent: json['autoSelectRecent'] ?? true,
      showInGalleryHub: json['showInGalleryHub'] ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'featuredAlbumIds': featuredAlbumIds,
      'maxFeaturedAlbums': maxFeaturedAlbums,
      'autoSelectRecent': autoSelectRecent,
      'showInGalleryHub': showInGalleryHub,
    };
  }
}
