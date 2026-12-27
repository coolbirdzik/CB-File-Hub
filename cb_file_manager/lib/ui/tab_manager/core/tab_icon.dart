import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../helpers/files/windows_app_icon.dart';
import 'tab_data.dart';
import 'tab_paths.dart';

final _routeDelimiter = RegExp(r'[/?]');
final _drivePath = RegExp(r'^[a-zA-Z]:[\\/]');

/// Resolve the current destination, including nested routes and launch queries.
/// A tab can navigate without being recreated or changing its display name.
IconData tabIconForPath(String path) {
  if (path.isEmpty) return PhosphorIconsLight.hardDrives;
  if (path.startsWith('#')) {
    final end = path.indexOf(_routeDelimiter);
    final route = end < 0 ? path : path.substring(0, end);
    return switch (route) {
      '#home' => PhosphorIconsLight.house,
      kDrivesPath => PhosphorIconsLight.hardDrives,
      '#gallery' ||
      '#image' ||
      '#album' ||
      '#albums' => PhosphorIconsLight.image,
      '#video' || '#video-library' => PhosphorIconsLight.videoCamera,
      kSubtitleQueuePath => PhosphorIconsLight.subtitles,
      '#tags' => PhosphorIconsLight.tag,
      '#search' when path.startsWith('#search?tag=') => PhosphorIconsLight.tag,
      '#search' => PhosphorIconsLight.magnifyingGlass,
      '#network' ||
      '#smb' ||
      '#ftp' ||
      '#sftp' ||
      '#webdav' => PhosphorIconsLight.wifiHigh,
      '#ssh' => PhosphorIconsLight.terminalWindow,
      '#torrents' => PhosphorIconsLight.downloadSimple,
      kAiChatPath => PhosphorIconsLight.sparkle,
      kCbAgentCleanerPath => PhosphorIconsLight.broom,
      kBackupSyncPath => PhosphorIconsLight.cloudArrowUp,
      '#trash' => PhosphorIconsLight.trash,
      kSettingsPath || '#video-library-settings' => PhosphorIconsLight.gear,
      '#auto-rules' => PhosphorIconsLight.lightning,
      '#archive' => PhosphorIconsLight.fileZip,
      '#filebrowser' => PhosphorIconsLight.folder,
      _ => PhosphorIconsLight.squaresFour,
    };
  }

  if (path.startsWith(r'\\') || path.startsWith('//') || path.contains('://')) {
    return PhosphorIconsLight.wifiHigh;
  }
  final style = _drivePath.hasMatch(path) ? p.windows : p.posix;
  if (style.rootPrefix(path) == path) return PhosphorIconsLight.hardDrives;
  return switch (style.basename(path).toLowerCase()) {
    'desktop' => PhosphorIconsLight.desktop,
    'downloads' || 'download' => PhosphorIconsLight.downloadSimple,
    'pictures' || 'photos' || 'dcim' => PhosphorIconsLight.image,
    'videos' || 'movies' => PhosphorIconsLight.videoCamera,
    'music' || 'audio' => PhosphorIconsLight.musicNotes,
    'documents' => PhosphorIconsLight.fileText,
    'applications' => PhosphorIconsLight.squaresFour,
    _ => PhosphorIconsLight.folder,
  };
}

class TabDestinationIcon extends StatelessWidget {
  const TabDestinationIcon(this.tab, {super.key, this.size = 16, this.color});

  final TabData tab;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final path = tab.path;
    final fallback = Icon(
      tab.icon ?? tabIconForPath(path),
      size: size,
      color: color,
    );
    final icon =
        tab.icon == null && Platform.isWindows && _drivePath.hasMatch(path)
        ? _WindowsFolderIcon(
            key: ValueKey(path),
            path: path,
            fallback: fallback,
          )
        : fallback;
    if (!tab.isPinned) return icon;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 3),
        Icon(PhosphorIconsLight.pushPin, size: size * .75, color: color),
      ],
    );
  }
}

/// Keyed by path so a late result can never replace a newer destination.
class _WindowsFolderIcon extends StatefulWidget {
  const _WindowsFolderIcon({
    required super.key,
    required this.path,
    required this.fallback,
  });

  final String path;
  final Icon fallback;

  @override
  State<_WindowsFolderIcon> createState() => _WindowsFolderIconState();
}

class _WindowsFolderIconState extends State<_WindowsFolderIcon> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    WindowsAppIcon.loadFolderIcon(widget.path).then((image) {
      if (image == null) return;
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? widget.fallback
      : SizedBox.square(
          dimension: widget.fallback.size,
          child: RawImage(image: _image, fit: BoxFit.contain),
        );
}
