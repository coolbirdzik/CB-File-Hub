import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/e2e/cb_e2e_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

class PermissionStateService {
  PermissionStateService._();

  static final PermissionStateService instance = PermissionStateService._();

  static const MethodChannel _macosWindowChannel = MethodChannel(
    'cb_file_manager/macos_window',
  );

  Future<bool> hasStorageOrPhotosPermission() async {
    // An E2E run reinstalls the app for every pass, so the runtime permissions
    // are always missing and every folder listing would fail. The run only
    // browses directories the app owns, which need no permission anyway.
    if (kCbE2E) return true;

    if (Platform.isAndroid) {
      try {
        final videos = await Permission.videos.isGranted;
        final photos = await Permission.photos.isGranted;
        final audio = await Permission.audio.isGranted;
        final storage = await Permission.storage.isGranted;
        final manage = await Permission.manageExternalStorage.isGranted;
        return videos || photos || audio || storage || manage;
      } catch (e) {
        debugPrint('Error checking Android storage/media permissions: $e');
        return false;
      }
    }

    if (Platform.isIOS) {
      try {
        final photos = await Permission.photos.status;
        return photos.isGranted || photos.isLimited;
      } catch (e) {
        debugPrint('Error checking iOS photos permission: $e');
        return false;
      }
    }

    // Desktop/web default allow
    return true;
  }

  /// The one permission browsing depends on: all-files access on Android,
  /// Photos on iOS and Full Disk Access on macOS.
  Future<bool> hasFileAccess() async {
    if (kCbE2E) return true;
    if (Platform.isMacOS) return _hasMacosFullDiskAccess();
    if (Platform.isAndroid) {
      try {
        final allFiles = await Permission.manageExternalStorage.status;
        // Android 10 and older have no all-files access; storage covers it.
        if (allFiles.isRestricted) return await Permission.storage.isGranted;
        return allFiles.isGranted;
      } catch (e) {
        debugPrint('Error checking Android all-files access: $e');
        return false;
      }
    }
    return hasStorageOrPhotosPermission();
  }

  /// macOS has no API to query Full Disk Access, so probe the system TCC
  /// database, which only apps with full access can open. Stat still works
  /// without it. The per-user database moved in macOS 27, and files such as
  /// Safari's can be shared on their own since 27.3, so neither proves it.
  bool _hasMacosFullDiskAccess() {
    final probe = File('/Library/Application Support/com.apple.TCC/TCC.db');
    // Nothing to probe: do not block the user on a check we cannot make.
    if (!probe.existsSync()) return true;
    try {
      probe.openSync().closeSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<bool> hasNotificationsPermission() async {
    try {
      final status = await Permission.notification.isGranted;
      return status;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestStorageOrPhotos() async {
    if (Platform.isAndroid) {
      try {
        // On Android 13+ use granular media permissions. Try all relevant ones.
        final videos = await Permission.videos.request();
        if (videos.isGranted || videos.isLimited) return true;

        final photos = await Permission.photos.request();
        if (photos.isGranted || photos.isLimited) return true;

        final audio = await Permission.audio.request();
        if (audio.isGranted || audio.isLimited) return true;

        // For older Android versions (<=12) or OEM behaviors, also request legacy storage.
        final storage = await Permission.storage.request();
        if (storage.isGranted) return true;

        // As a last resort, request manage external storage (All files access) when applicable.
        final manage = await Permission.manageExternalStorage.request();
        if (manage.isGranted) return true;

        // If nothing is granted, guide user to App Settings for All files access toggle.
        await openAppSettings();
        return false;
      } catch (e) {
        debugPrint('Error requesting Android media/storage permissions: $e');
        return false;
      }
    }
    if (Platform.isIOS) {
      try {
        final status = await Permission.photos.request();
        return status.isGranted || status.isLimited;
      } catch (e) {
        debugPrint('Error requesting iOS photos permission: $e');
        return false;
      }
    }
    return true;
  }

  /// Asks for what [hasFileAccess] checks. Returns whether it was granted on
  /// the spot; access given in a settings app shows up in the next check.
  Future<bool> requestFileAccess(AppLocalizations l10n) async {
    if (Platform.isMacOS) {
      if (_hasMacosFullDiskAccess()) return true;
      await _guideMacosFullDiskAccess(l10n);
      return false;
    }
    try {
      final bool granted;
      if (Platform.isAndroid) {
        final allFiles = await Permission.manageExternalStorage.status;
        final permission = allFiles.isRestricted
            ? Permission.storage
            : Permission.manageExternalStorage;
        granted = await permission.request().isGranted;
      } else {
        granted = await requestStorageOrPhotos();
      }
      if (!granted) await openAppSettings();
      return granted;
    } catch (e) {
      debugPrint('Error requesting file access: $e');
      await openAppSettings();
      return false;
    }
  }

  /// No app may add itself to Full Disk Access, so open System Settings and
  /// float a guide beside it (macos/Runner/MainFlutterWindow.swift). From
  /// macOS 27.3 this link stops at Privacy & Security and the list no longer
  /// takes a dropped app; the guide picks the steps that fit the system.
  Future<void> _guideMacosFullDiskAccess(AppLocalizations l10n) async {
    try {
      await launchUrl(
        Uri.parse(
          'x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles',
        ),
      );
      await _macosWindowChannel
          .invokeMethod<void>('showFullDiskAccessHelper', <String, Object>{
            'dragTitle': l10n.fullDiskAccessHelperTitle,
            'dragMessage': l10n.fullDiskAccessHelperMessage,
            'guideTitle': l10n.fullDiskAccessGuideTitle,
            'guideSteps': l10n.fullDiskAccessGuideSteps,
          });
    } catch (e) {
      debugPrint('Error opening macOS Full Disk Access settings: $e');
    }
  }

  Future<bool> requestNotifications() async {
    try {
      final status = await Permission.notification.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }
}
