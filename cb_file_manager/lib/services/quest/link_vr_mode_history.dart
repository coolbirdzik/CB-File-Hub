import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'link_vr_settings.dart';
import 'quest_platform.dart';

/// Explicit choices only. Automatic status updates must never create a lock.
/// Keep the latest choice first and avoid storing paths or signed stream URLs.
class LinkVrModeHistory {
  static const _key = 'linkVr.manualModes.v1';
  static Future<void> _pending = Future.value();

  static String _id(String source) {
    final path = p.windows.isAbsolute(source)
        ? p.windows.normalize(source).toLowerCase()
        : source;
    return sha256.convert(utf8.encode(path)).toString();
  }

  static Future<({LinkVrVideoMode? saved, LinkVrVideoMode? last})> read(
    String source,
  ) async {
    await _pending;
    LinkVrVideoMode? last;
    LinkVrVideoMode? saved;
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = _id(source);
      for (final entry in prefs.getStringList(_key) ?? const <String>[]) {
        final fields = entry.split('\t');
        if (fields.length != 6) continue;
        final mode = parseChoice(fields, fields.first, const LinkVrVideoMode());
        if (mode == null) continue;
        last ??= mode;
        if (fields.first == id) {
          saved = mode;
          break;
        }
      }
    } catch (error) {
      debugPrint('VR mode history unavailable $error');
    }
    return (saved: saved, last: last);
  }

  /// Store full mode fields after the id. A null mode restores Auto.
  static Future<void> save(String source, LinkVrVideoMode? mode) {
    // Serialize rapid stick presses so the last write wins.
    return _pending = _pending.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final id = _id(source);
        final entries = prefs.getStringList(_key) ?? <String>[];
        entries.removeWhere((e) => e.startsWith('$id\t'));
        if (mode != null) {
          entries.insert(
            0,
            [
              id,
              mode.projection.index,
              mode.stereo.index,
              mode.swapEyes ? 1 : 0,
              mode.aspect,
              mode.stereoSize.index,
            ].join('\t'),
          );
        }
        await prefs.setStringList(_key, entries.take(64).toList());
      } catch (error) {
        debugPrint('VR mode history not saved $error');
      }
    });
  }

  // Bridge choices carry the video id and two indices. On disk we also
  // remember the eye order, aspect and packing from the full remote.
  static LinkVrVideoMode? parseChoice(
    List<String> fields,
    String id,
    LinkVrVideoMode base,
  ) {
    if ((fields.length != 3 && fields.length != 6) || fields.first != id) {
      return null;
    }
    T? selection<T>(List<T> values, int field) {
      final index = int.tryParse(fields[field]) ?? -1;
      return index < 0 || index >= values.length ? null : values[index];
    }

    final projection = selection(QuestVrProjection.values, 1);
    final stereo = selection(QuestVrStereo.values, 2);
    if (projection == null || stereo == null) return null;
    final mode = base.copyWith(projection: projection, stereo: stereo);
    if (fields.length == 3) return mode;
    final size = selection(LinkVrStereoSize.values, 5);
    final aspect = double.tryParse(fields[4]);
    if (size == null ||
        aspect == null ||
        !aspect.isFinite ||
        aspect < 0 ||
        aspect > 5 ||
        !const ['0', '1'].contains(fields[3])) {
      return null;
    }
    return mode.copyWith(
      stereoSize: size,
      swapEyes: fields[3] == '1',
      aspect: aspect,
    );
  }
}
