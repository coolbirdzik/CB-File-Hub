import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' as mk;

import '../media/local_subtitle_session.dart';
import '../media/media_kit_playback.dart';
import '../media/subtitle_services.dart';
import 'link_vr_mode_history.dart';
import 'link_vr_settings.dart';

/// Only the playback clock crosses the process boundary. The ordinary
/// subtitle session still owns inference, translation, cache and export.
class LinkVrSubtitleClock extends mk.PlatformPlayer {
  LinkVrSubtitleClock() : super(configuration: const mk.PlayerConfiguration());

  int ordinal = 0;
  int delay = 0;

  bool update(List<String> fields, String id) {
    if (fields.length != 7 || fields[0] != 'caption-clock' || fields[1] != id) {
      return false;
    }
    final position = int.tryParse(fields[2]);
    final duration = int.tryParse(fields[3]);
    final audio = int.tryParse(fields[4]);
    final speed = int.tryParse(fields[5]);
    final offset = int.tryParse(fields[6]);
    if (position == null ||
        position < 0 ||
        duration == null ||
        duration <= 0 ||
        audio == null ||
        audio < 0 ||
        speed == null ||
        speed <= 0 ||
        offset == null) {
      return false;
    }
    final changed = state.track.audio.id != '$audio';
    ordinal = audio;
    delay = offset;
    state = state.copyWith(
      position: Duration(milliseconds: position),
      duration: Duration(milliseconds: duration),
      rate: speed / 100,
      track: changed
          ? state.track.copyWith(audio: mk.AudioTrack('$audio', null, null))
          : state.track,
    );
    if (changed) trackController.add(state.track);
    positionController.add(state.position);
    return true;
  }
}

/// A state adapter for LocalSubtitleSession. No second decoder or audio device.
class _VrPlayback extends PlaybackPlayer {
  _VrPlayback(this.source, this.clock)
    : super(player: mk.Player(platformPlayer: clock));
  final String source;
  final LinkVrSubtitleClock clock;

  @override
  String get subtitleSource => source;
  @override
  Future<int> subtitleAudioTrackOrdinal() async => clock.ordinal;
}

class LinkVrSubtitles {
  LinkVrSubtitles(this.source, this.id, this.send, {this.onReturn});
  final ValueChanged<Duration>? onReturn;
  final String source;
  final String id;
  final void Function(String) send;
  final session = ValueNotifier<LocalSubtitleSession?>(null);
  final _clock = LinkVrSubtitleClock();
  _VrPlayback? _playback;
  String? _last;
  int? _lastOffset;
  bool _closed = false;

  // A paused desktop player normally continues inference. Suspend its
  // worker while the headset owns this source.
  static final activeSource = ValueNotifier<String?>(null);

  void receive(List<String> fields) {
    if (_closed) return;
    if (fields.length == 3 &&
        fields[0] == 'caption-enable' &&
        fields[1] == id) {
      final preferences = session.value?.preferences;
      if (preferences != null && (fields[2] == '0' || fields[2] == '1')) {
        unawaited(preferences.setEnabled(fields[2] == '1'));
      }
      return;
    }
    if (!_clock.update(fields, id)) return;
    if (_playback == null) {
      activeSource.value = source;
      final playback = _playback = _VrPlayback(source, _clock);
      unawaited(_start(playback));
    }
    if (_lastOffset != _clock.delay && session.value != null) {
      _lastOffset = _clock.delay;
      session.value!.displayDelayMs.value = _clock.delay;
    }
  }

  Future<void> _start(_VrPlayback playback) async {
    try {
      final services = await SubtitleServices.load();
      if (_closed) return;
      final current = LocalSubtitleSession(
        player: playback,
        preferences: services.preferences,
        models: services.models,
        cache: services.cache,
      );
      _lastOffset = _clock.delay;
      current.displayDelayMs.value = _clock.delay;
      current.addListener(_publish);
      session.value = current;
      _publish();
    } catch (error) {
      debugPrint('VR subtitles unavailable $error');
    }
  }

  static String line(String id, String phase, String text) {
    final lines = text.replaceAll('\t', ' ').split(RegExp(r'\r\n?|\n'));
    return ['caption', id, phase, ...lines].join('\t');
  }

  void _publish() {
    final current = session.value;
    if (_closed || current == null) return;
    final text =
        current.preferences.bilingual && current.original != current.text
        ? [current.original, current.text].join('\n').trim()
        : current.text;
    final message = line(id, current.phase.name, text);
    if (message == _last) return;
    _last = message;
    send(message);
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    final current = session.value;
    session.value = null;
    current?.removeListener(_publish);
    current?.dispose();
    session.dispose();
    final playback = _playback;
    if (playback == null) {
      unawaited(_clock.dispose());
    } else {
      final position = _clock.state.position;
      unawaited(playback.dispose());
      if (activeSource.value == source) activeSource.value = null;
      onReturn?.call(position);
    }
  }
}

/// Standalone playback has no file-browser bridge. Use the same loopback
/// handshake for its clock and caption messages.
class LinkVrCaptionServer {
  LinkVrCaptionServer._(this._server, this.source, this._onReturn, this._mode) {
    _server.listen(_accept);
  }
  final ValueChanged<Duration>? _onReturn;
  final LinkVrVideoMode? _mode;
  final ServerSocket _server;
  final String source;
  final String token = _token();
  final _sockets = <Socket>{};
  LinkVrSubtitles? _feed;
  bool _closed = false;
  int get port => _server.port;

  static String _token() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Future<LinkVrCaptionServer> start(
    String source, {
    ValueChanged<Duration>? onReturn,
    LinkVrVideoMode? initialMode,
  }) async => LinkVrCaptionServer._(
    await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    source,
    onReturn,
    initialMode,
  );

  void _accept(Socket socket) {
    if (_closed) {
      socket.destroy();
      return;
    }
    _sockets.add(socket);
    var authenticated = false;
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (!authenticated) {
              if (_feed != null || line != 'hello\t$token') {
                socket.destroy();
                return;
              }
              authenticated = true;
              final mode = _mode;
              if (mode != null &&
                  (mode.swapEyes ||
                      mode.aspect != 0 ||
                      mode.stereoSize != LinkVrStereoSize.auto)) {
                socket.writeln(mode.line());
              }
              _feed = LinkVrSubtitles(
                source,
                '0',
                (message) => socket.writeln(message),
                onReturn: _onReturn,
              );
              return;
            }
            final fields = line.split('\t');
            if (fields.first == 'mode-chosen' && fields.length == 4) {
              final choice = LinkVrModeHistory.parseChoice(
                fields.sublist(1),
                '0',
                _mode ?? const LinkVrVideoMode(),
              );
              if (choice != null) {
                unawaited(LinkVrModeHistory.save(source, choice));
              }
            } else {
              _feed?.receive(fields);
            }
          },
          onDone: () {
            _sockets.remove(socket);
            if (authenticated) _feed?.dispose();
            socket.destroy();
          },
          onError: (Object _) => socket.destroy(),
        );
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _feed?.dispose();
    for (final socket in _sockets.toList()) {
      socket.destroy();
    }
    unawaited(_server.close());
  }
}
