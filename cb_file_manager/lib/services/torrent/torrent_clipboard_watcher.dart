import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../windowing/windows_file_clipboard.dart';
import 'magnet_link.dart';

/// Owned by the desktop window registry, independently of the Torrent tab.
class TorrentClipboardWatcher {
  TorrentClipboardWatcher({
    required this.onMagnet,
    Future<String?> Function()? readText,
    int? Function()? sequence,
  }) : readText = readText ?? _readText,
       sequence = sequence ?? (readText == null ? _sequence : () => null);

  final Future<void> Function(MagnetLink) onMagnet;
  final Future<String?> Function() readText;
  final int? Function() sequence;
  Timer? _timer;
  bool _reading = false;
  int? _lastSequence;
  List<String>? _lastHashes;
  Future<void> _imports = Future.value();

  static int? _sequence() => const WindowsFileClipboard().sequenceNumber;
  static Future<String?> _readText() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  void start() {
    if (_timer != null) return;
    // On Windows the sequence lets us skip even reading the old clipboard.
    _lastSequence = sequence();
    _lastHashes = null;
    _timer = Timer.periodic(const Duration(milliseconds: 500), _poll);
    if (_lastSequence == null) _poll(_timer!);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _lastHashes = null;
  }

  Future<void> _poll(Timer session) async {
    if (_reading || !session.isActive) return;
    final current = sequence();
    if (current != null && current == _lastSequence) return;
    _reading = true;
    try {
      final text = await readText();
      if (!session.isActive || current != sequence()) return;
      _lastSequence = current;
      final links = _magnets(text);
      if (current == null) {
        // Other desktop hosts lack a sequence. Remember only info hashes,
        // never unrelated clipboard text, and ignore the initial snapshot.
        final previous = _lastHashes;
        _lastHashes = links.keys.toList();
        if (previous == null || listEquals(previous, _lastHashes)) return;
      }
      for (final link in links.values) {
        _imports = _imports
            .then((_) async {
              if (session.isActive) await onMagnet(link);
            })
            .catchError((Object _) {
              // Keep receiving later links even when the library is unavailable.
              debugPrint('Could not add a clipboard magnet.');
            });
      }
    } on PlatformException {
      // Another application may temporarily hold the clipboard. Retry.
    } on MissingPluginException {
      stop();
    } finally {
      _reading = false;
    }
  }

  static Map<String, MagnetLink> _magnets(String? text) {
    final links = <String, MagnetLink>{};
    if (text == null || text.length > 256 * 1024) return links;
    for (final match in RegExp(
      r'''\bmagnet:\?[^\s<>"']+''',
      caseSensitive: false,
    ).allMatches(text)) {
      try {
        final link = MagnetLink.parse(match[0]!);
        links[link.hash] = link;
      } on FormatException {
        // Skip malformed or unsupported links in a batch.
      }
    }
    return links;
  }
}
