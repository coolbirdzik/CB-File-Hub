import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../../helpers/core/user_preferences.dart';
import 'link_vr_player.dart';
import 'link_vr_detection.dart';
import 'link_vr_mode_history.dart';
import 'link_vr_settings.dart';
import 'link_vr_subtitles.dart';
import 'quest_platform.dart';

/// What the headset shows while [LinkVrPanel] is on.
enum LinkVrPanelState { off, waiting, panel, video }

/// A single-video session uses the same captured controls and pointer bridge
/// as the browser. The native process starts in video and exits on Stop.
class LinkVrDirectVideo {
  const LinkVrDirectVideo({
    required this.source,
    required this.layout,
    required this.title,
    required this.position,
    required this.waitingText,
    required this.playingText,
    required this.showRemote,
    this.detection,
    this.playback,
    this.onReturn,
  });

  final String source, title, waitingText, playingText;
  final QuestVrLayout layout;
  final LinkVrDetection? detection;
  final Duration position;
  final LinkVrPlayback? playback;
  final ValueChanged<Duration>? onReturn;
  final VoidCallback showRemote;

  List<String> arguments(LinkVrEnvironment environment) => [
    '--environment',
    environment.index.toString(),
    ...LinkVrPlayer.arguments(
      source: source,
      layout: layout,
      title: title,
      position: position,
      playback: playback,
      waitingText: waitingText,
      playingText: playingText,
      detectStereo: detection?.sample ?? false,
    ),
  ];
}

/// VR mode for the whole app on Windows: a second copy of the exe
/// (`--vr --window`) shows this window on a panel in the headset through
/// Quest Link / Air Link, and the controllers point and click on it. The VR
/// process sends pointer events back over a loopback socket and they are fed
/// to Flutter as a mouse; "Play in VR" sends the video to the same process.
/// Protocol: windows/vr_mode/bridge.h. See docs/features/13-meta-quest.md.
class LinkVrPanel extends ChangeNotifier {
  LinkVrPanel._();

  static final LinkVrPanel instance = LinkVrPanel._();

  /// Mouse device id for the injected events, apart from the real mouse.
  static const int deviceId = 0x56520001;

  /// Argument the runner passes when Meta Horizon Link's app list started
  /// the app (windows/runner/main.cpp).
  static const enterVrArgument = '--enter-vr';

  LinkVrPanelState _state = LinkVrPanelState.off;
  ServerSocket? _server;
  Socket? _socket;
  Process? _process;
  final _pointer = LinkVrPointerTranslator(deviceId: deviceId);

  bool _enterRequested = false;
  LinkVrSettings _settings = const LinkVrSettings();
  bool _settingsLoaded = false;
  Timer? _saveTimer;
  LinkVrVideoMode _mode = const LinkVrVideoMode();

  /// Until then, status lines keep the layout [setMode] chose: one already
  /// on its way still carries the old layout.
  DateTime _modeSetAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _controlsShown = false;
  int _mediaId = 0;
  LinkVrDirectVideo? _direct;
  bool get isDirect => _direct != null;
  LinkVrSubtitles? _subtitles;
  LinkVrSubtitles? get subtitles => _subtitles;

  /// Playback state of the video in the headset; null when none plays.
  final ValueNotifier<LinkVrVideoStatus?> videoStatus = ValueNotifier(null);

  LinkVrPanelState get state => _state;
  bool get isActive => _state != LinkVrPanelState.off;

  /// Surroundings and screen sizes, kept between sessions.
  LinkVrSettings get settings => _settings;

  /// Shape and 3D layout of the playing video.
  LinkVrVideoMode get mode => _mode;

  /// Whether the app window shows under the video as a remote.
  bool get controlsShown => _controlsShown;

  /// Asks the window's VR mode button to start VR mode, which it does with
  /// the same checks and messages as a click. Used when the app was started,
  /// or started again, from Meta Horizon Link's app list.
  void requestEnter() {
    _enterRequested = true;
    notifyListeners();
  }

  /// Whether VR mode was requested since the last call.
  bool takeEnterRequest() {
    final requested = _enterRequested;
    _enterRequested = false;
    return requested;
  }

  bool _surroundingsRequested = false;

  /// Whether the controller's stick click asked to open or close the
  /// surroundings picker since the last call (`surroundings` bridge line).
  bool takeSurroundingsRequest() {
    final requested = _surroundingsRequested;
    _surroundingsRequested = false;
    return requested;
  }

  bool _passthroughAvailable = true;

  /// Whether the headset can show the real room
  /// ([LinkVrEnvironment.passthrough]); true until the VR process says not
  /// (`passthrough` bridge line).
  bool get passthroughAvailable => _passthroughAvailable;

  bool _settingsRequested = false;
  bool _backRequested = false;

  /// One controller press may reach several tab bars and the video remote.
  bool takeBackRequest() {
    final requested = _backRequested;
    _backRequested = false;
    return requested;
  }

  /// Whether the headset's floating menu asked for the VR settings dialog
  /// since the last call (`settings` bridge line).
  bool takeSettingsRequest() {
    final requested = _settingsRequested;
    _settingsRequested = false;
    return requested;
  }

  List<String> _menuLabels = const [];

  /// Localized texts of the floating menu the VR process draws in the
  /// headset, in [menuLabelsLine] order. Sent when the headset shows the app,
  /// and at once when they change while it does.
  void setMenuLabels(List<String> labels) {
    if (listEquals(labels, _menuLabels)) return;
    _menuLabels = List.unmodifiable(labels);
    if (_state == LinkVrPanelState.panel || _state == LinkVrPanelState.video) {
      _send(menuLabelsLine(_menuLabels));
    }
  }

  /// Opens or closes the floating menu in the headset.
  void setHeadsetMenuOpen(bool open) => _send('menu\t${open ? 1 : 0}');

  /// The `labels` bridge line: title, surroundings, recenter, size, distance,
  /// curved, VR settings, back to files, leave, hint, then the surroundings'
  /// names in [LinkVrEnvironment] order (windows/vr_mode/xr_menu.h).
  @visibleForTesting
  static String menuLabelsLine(List<String> labels) => [
    'labels',
    for (final label in labels) label.replaceAll(RegExp(r'[\t\r\n]'), ' '),
  ].join('\t');

  /// Shows the app in the headset. Completes when VR mode ends, with how it
  /// ended; throws if it cannot start.
  Future<LinkVrResult> start({LinkVrDirectVideo? video}) async {
    if (isActive) return LinkVrResult.ok;
    await _loadSettings();
    final windowId = await windowManager.getId();
    final token = _newToken();
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    if (isActive) {
      await server.close();
      return LinkVrResult.error;
    }
    _direct = video;
    _server = server;
    _passthroughAvailable = true;
    _setState(LinkVrPanelState.waiting);
    server.listen((socket) => _accept(socket, token));
    final Process process;
    try {
      process = await Process.start(Platform.resolvedExecutable, [
        '--vr',
        '--window',
        '$windowId',
        '--bridge',
        '${server.port}',
        '--token',
        token,
        if (video != null) ...video.arguments(_settings.environment),
        '--log',
        p.join(Directory.systemTemp.path, 'cb_file_hub_vr.log'),
      ], environment: LinkVrPlayer.startedByAppEnvironment);
    } catch (_) {
      _shutDown();
      rethrow;
    }
    _process = process;
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final code = await process.exitCode;
    if (identical(_process, process)) _shutDown();
    return LinkVrResult.fromExitCode(code);
  }

  /// Ends VR mode.
  void stop() {
    _process?.kill();
    _shutDown();
  }

  /// Plays [source] in the headset instead of the panel; false when VR mode
  /// is not showing yet (still waiting for the headset), so the caller opens
  /// it the usual way.
  bool play({
    required String source,
    required QuestVrLayout layout,
    LinkVrDetection? detection,
    Duration position = Duration.zero,
    String? title,
    LinkVrPlayback? playback,
    ValueChanged<Duration>? onReturn,
  }) {
    final socket = _socket;
    if (socket == null ||
        (_state != LinkVrPanelState.panel &&
            _state != LinkVrPanelState.video)) {
      return false;
    }
    _subtitles?.dispose();
    _mediaId++;
    _subtitles = LinkVrSubtitles(
      source,
      '$_mediaId',
      _send,
      onReturn: onReturn,
    );
    final line = playLine(
      source: source,
      layout: layout,
      position: position,
      title: title,
    );
    socket.writeln(
      '$line\t$_mediaId\t${playback?.encode() ?? ''}\t${detection?.sample == true ? 1 : 0}',
    );
    // The VR process starts every video with the layout from the play line.
    _mode = LinkVrVideoMode.of(layout);
    _applyDetectedOptions(detection);
    notifyListeners();
    return true;
  }

  void _applyDetectedOptions(LinkVrDetection? detection) {
    if (detection == null || detection.mode == _mode) return;
    _mode = detection.mode;
    _send(_mode.line());
  }

  /// Puts the headset in other surroundings.
  void setEnvironment(LinkVrEnvironment environment) {
    if (environment == _settings.environment) return;
    _updateSettings(_settings.copyWith(environment: environment));
    _send(_settings.environmentLine());
  }

  /// Moves or resizes the app window's screen or the video screen.
  void setScreen(LinkVrScreenKind kind, LinkVrScreen screen) {
    final clamped = screen.clamped();
    if (clamped == _settings.screen(kind)) return;
    _updateSettings(_settings.withScreen(kind, clamped));
    _send(clamped.line(kind));
  }

  /// Changes how the playing video is shown.
  void setMode(LinkVrVideoMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    _modeSetAt = DateTime.now();
    notifyListeners();
    _send(mode.line());
    final feed = _subtitles;
    if (feed != null) unawaited(LinkVrModeHistory.save(feed.source, mode));
  }

  void setPaused(bool paused) => _send('pause\t${paused ? 1 : 0}');

  void seek(Duration position) =>
      _send('seek\t${max(0, position.inMilliseconds)}');

  /// Ends the video and shows the app window again.
  void stopVideo() => _send('stop');

  /// Puts the screens and the surroundings in front of where the headset
  /// faces now (as the controller's menu button does).
  void recenter() => _send('recenter');

  /// Shows or hides the app window under the video.
  void setControlsShown(bool shown) {
    if (shown == _controlsShown) return;
    _controlsShown = shown;
    notifyListeners();
    _send('controls\t${shown ? 1 : 0}');
  }

  void setFollowCaptions(bool follow) {
    if (_settings.followCaptions == follow) return;
    _updateSettings(_settings.copyWith(followCaptions: follow));
    _send(_settings.captionFollowLine());
  }

  void _send(String line) {
    _socket?.write('$line\n');
  }

  Future<void> _loadSettings() async {
    if (_settingsLoaded) return;
    _settingsLoaded = true;
    _settings = await LinkVrSettings.load();
  }

  /// Sends the saved surroundings and screens. The VR process reads lines
  /// only once the headset is found, so this runs on `state panel`.
  void _sendSettings() {
    for (final line in [
      if (_menuLabels.isNotEmpty) menuLabelsLine(_menuLabels),
      _settings.environmentLine(),
      _settings.captionFollowLine(),
      _settings.panel.line(LinkVrScreenKind.panel),
      _settings.video.line(LinkVrScreenKind.video),
    ]) {
      _send(line);
    }
  }

  void _updateSettings(LinkVrSettings settings) {
    _settings = settings;
    notifyListeners();
    // Sliders and the controller stick change these many times a second.
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(
        UserPreferences.instance
            .setLinkVrSettingsJson(_settings.encode())
            .catchError((Object e) {
              debugPrint('LinkVrPanel: settings not saved: $e');
              return false;
            }),
      );
    });
  }

  @visibleForTesting
  static String playLine({
    required String source,
    required QuestVrLayout layout,
    Duration position = Duration.zero,
    String? title,
  }) {
    String clean(String? text) =>
        (text ?? '').replaceAll(RegExp(r'[\t\r\n]'), ' ');
    final ms = max(0, position.inMilliseconds);
    return [
      'play',
      '${layout.projection.index}',
      '${layout.stereo.index}',
      '$ms',
      clean(title),
      clean(source),
    ].join('\t');
  }

  void _accept(Socket socket, String token) {
    if (_socket != null) {
      socket.destroy();
      return;
    }
    var greeted = false;
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (!greeted) {
              greeted = line == 'hello\t$token';
              if (greeted) {
                _socket = socket;
              } else {
                socket.destroy();
              }
              return;
            }
            if (identical(_socket, socket)) _handle(line);
          },
          onDone: () {
            if (identical(_socket, socket)) _socket = null;
          },
          onError: (_) {},
          cancelOnError: true,
        );
  }

  /// While true, `open` lines (a quick second trigger pull, sent as a
  /// double-click on the first click's spot) are dropped: set while a menu
  /// opened by that first click is showing, which the double-click would
  /// otherwise close again.
  bool suppressOpen = false;

  /// Handles one line from the VR process as if it came over the bridge.
  @visibleForTesting
  void debugHandleLine(String line) => _handle(line);

  void _handle(String line) {
    final fields = line.split('\t');
    switch (fields.first) {
      case 'state':
        if (fields.length > 1) {
          final direct = _direct;
          final starting =
              direct != null &&
              fields[1] == 'video' &&
              _state == LinkVrPanelState.waiting;
          if (starting) {
            _mode = LinkVrVideoMode.of(direct.layout);
            _applyDetectedOptions(direct.detection);
            _subtitles = LinkVrSubtitles(
              direct.source,
              '0',
              _send,
              onReturn: direct.onReturn,
            );
            _sendSettings();
          } else if (fields[1] != 'video') {
            _subtitles?.dispose();
            _subtitles = null;
          }
          _setState(switch (fields[1]) {
            'panel' => LinkVrPanelState.panel,
            'video' => LinkVrPanelState.video,
            _ => LinkVrPanelState.waiting,
          });
          if (_state != LinkVrPanelState.video) {
            videoStatus.value = null;
            _controlsShown = false;
          }
          if (fields[1] == 'panel') _sendSettings();
          if (starting) direct.showRemote();
        }
      case 'caption-clock':
      case 'caption-enable':
        _subtitles?.receive(fields);
      case 'mode-chosen':
        final feed = _subtitles;
        if (feed == null || fields.length != 4) return;
        final choice = LinkVrModeHistory.parseChoice(
          fields.sublist(1),
          feed.id,
          _mode,
        );
        if (choice == null) return;
        _mode = choice;
        unawaited(LinkVrModeHistory.save(feed.source, choice));
        notifyListeners();
      case 'video':
        final status = LinkVrVideoStatus.tryParse(fields);
        if (status == null) return;
        videoStatus.value = status;
        // The thumbstick click changes the 3D layout in the headset.
        final settled =
            DateTime.now().difference(_modeSetAt) >
            const Duration(milliseconds: 700);
        if (settled &&
            (status.stereo != _mode.stereo ||
                status.projection != _mode.projection)) {
          _mode = _mode.copyWith(
            projection: status.projection,
            stereo: status.stereo,
          );
          notifyListeners();
        }
      case 'screen':
        final parsed = LinkVrScreen.tryParse(fields);
        if (parsed == null) return;
        final (kind, screen) = parsed;
        if (screen != _settings.screen(kind)) {
          _updateSettings(_settings.withScreen(kind, screen));
        }
      case 'back':
        _backRequested = true;
        notifyListeners();
        // Never replay an unhandled press on a newly mounted page.
        _backRequested = false;
      case 'caption-follow':
        if (fields.length == 2 && (fields[1] == '1' || fields[1] == '0')) {
          final follow = fields[1] == '1';
          if (follow != _settings.followCaptions) {
            _updateSettings(_settings.copyWith(followCaptions: follow));
          }
        }
      case 'controls':
        if (fields.length > 1) {
          final shown = fields[1] == '1';
          if (shown != _controlsShown) {
            _controlsShown = shown;
            notifyListeners();
          }
        }
      case 'surroundings':
        _surroundingsRequested = true;
        notifyListeners();
      case 'env':
        // Picked in the headset's floating menu, which shows it already.
        final index = fields.length > 1 ? int.tryParse(fields[1]) : null;
        if (index == null ||
            index < 0 ||
            index >= LinkVrEnvironment.values.length) {
          return;
        }
        final environment = LinkVrEnvironment.values[index];
        if (environment != _settings.environment) {
          _updateSettings(_settings.copyWith(environment: environment));
        }
      case 'passthrough':
        final available = fields.length > 1 && fields[1] == '1';
        if (available != _passthroughAvailable) {
          _passthroughAvailable = available;
          notifyListeners();
        }
      case 'settings':
        _settingsRequested = true;
        notifyListeners();
      case 'error':
        if (fields.length > 1 && fields[1] == 'video') {
          _subtitles?.dispose();
          _subtitles = null;
        }
        debugPrint('LinkVrPanel: ${fields.skip(1).join(' ')} failed');
      case 'open':
        if (suppressOpen) return;
        final view = WidgetsBinding.instance.platformDispatcher.implicitView;
        if (view == null) return;
        unawaited(
          openAt(
            _pointer,
            fields,
            singleClick: UserPreferences
                .instance
                .fileBrowserOptions
                .value
                .singleClickToOpen,
            devicePixelRatio: view.devicePixelRatio,
            viewId: view.viewId,
            dispatch: GestureBinding.instance.handlePointerEvent,
          ),
        );
      default:
        final view = WidgetsBinding.instance.platformDispatcher.implicitView;
        if (view == null) return;
        for (final event in _pointer.translate(
          fields,
          devicePixelRatio: view.devicePixelRatio,
          viewId: view.viewId,
        )) {
          GestureBinding.instance.handlePointerEvent(event);
        }
    }
  }

  /// Time between the two clicks of A/X's double-click. Double-tap
  /// recognizers ignore a second tap sooner than kDoubleTapMinTime (40 ms);
  /// the file views want it within 300 ms.
  static const openClickGap = Duration(milliseconds: 80);

  /// A/X in the headset (`open <x> <y>`): opens what the pointer is on, as a
  /// double-click does, or as one click with "Single-click to open" (a second
  /// click would land in the folder just opened).
  @visibleForTesting
  static Future<void> openAt(
    LinkVrPointerTranslator pointer,
    List<String> fields, {
    required bool singleClick,
    required double devicePixelRatio,
    required int viewId,
    required void Function(PointerEvent event) dispatch,
  }) async {
    if (fields.length < 3 || pointer.isDown) return;
    void click() {
      for (final event in pointer.click(
        fields[1],
        fields[2],
        devicePixelRatio: devicePixelRatio,
        viewId: viewId,
      )) {
        dispatch(event);
      }
    }

    click();
    if (singleClick) return;
    await Future<void>.delayed(openClickGap);
    // The trigger went down meanwhile: leave that press alone.
    if (pointer.isDown) return;
    click();
  }

  void _shutDown() {
    _direct = null;
    _subtitles?.dispose();
    _subtitles = null;
    for (final event in _pointer.release()) {
      GestureBinding.instance.handlePointerEvent(event);
    }
    _socket?.destroy();
    _socket = null;
    _server?.close();
    _server = null;
    _process = null;
    videoStatus.value = null;
    _controlsShown = false;
    _setState(LinkVrPanelState.off);
  }

  void _setState(LinkVrPanelState state) {
    if (_state == state) return;
    _state = state;
    notifyListeners();
  }

  static String _newToken() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

/// Turns the VR process's pointer lines into Flutter mouse events.
/// Coordinates arrive in physical pixels of the window's client area.
class LinkVrPointerTranslator {
  LinkVrPointerTranslator({required this.deviceId});

  /// A controller ray shakes while the trigger is pulled. Moves closer than
  /// this to the press (logical pixels) are held back, so a click stays a
  /// click and does not start a drag or a selection rectangle. On the default
  /// screen one degree of ray is about 20 of them, and a trigger pull shakes
  /// the ray by about that much.
  static const double clickSlop = 24;

  final int deviceId;
  final Stopwatch _clock = Stopwatch()..start();
  bool _added = false;
  bool _down = false;
  int _buttons = kPrimaryMouseButton;
  bool _dragging = false;
  Offset _downAt = Offset.zero;
  int _pointer = 0x56520000;
  Offset _last = Offset.zero;
  int _viewId = 0;

  /// Whether a button is held.
  bool get isDown => _down;

  /// A primary click at [x], [y] (physical pixels, as in the pointer lines).
  List<PointerEvent> click(
    String x,
    String y, {
    required double devicePixelRatio,
    required int viewId,
  }) {
    if (_down) return const [];
    return [
      for (final kind in const ['move', 'down', 'up'])
        ...translate(
          ['pointer', kind, x, y],
          devicePixelRatio: devicePixelRatio,
          viewId: viewId,
        ),
    ];
  }

  List<PointerEvent> translate(
    List<String> fields, {
    required double devicePixelRatio,
    required int viewId,
  }) {
    // pointer <kind> <x> <y> | scroll <x> <y> <dy>
    final at = fields.first == 'scroll' ? 1 : 2;
    if (fields.length < at + 2) return const [];
    final x = double.tryParse(fields[at]);
    final y = double.tryParse(fields[at + 1]);
    if (x == null || y == null) return const [];
    var position = Offset(x, y) / devicePixelRatio;
    if (_down && !_dragging && fields[0] == 'pointer') {
      if ((position - _downAt).distance < clickSlop) {
        if (fields[1] == 'move') return const [];
        position = _downAt;
      } else {
        _dragging = true;
      }
    }
    final time = _clock.elapsed;
    _viewId = viewId;
    final events = <PointerEvent>[];
    void ensureAdded() {
      if (_added) return;
      _added = true;
      events.add(
        PointerAddedEvent(
          timeStamp: time,
          kind: PointerDeviceKind.mouse,
          device: deviceId,
          position: position,
          viewId: viewId,
        ),
      );
    }

    switch (fields[0]) {
      case 'pointer':
        switch (fields[1]) {
          case 'move':
            ensureAdded();
            events.add(
              _down
                  ? PointerMoveEvent(
                      timeStamp: time,
                      kind: PointerDeviceKind.mouse,
                      device: deviceId,
                      pointer: _pointer,
                      position: position,
                      delta: position - _last,
                      buttons: _buttons,
                      viewId: viewId,
                    )
                  : PointerHoverEvent(
                      timeStamp: time,
                      kind: PointerDeviceKind.mouse,
                      device: deviceId,
                      position: position,
                      delta: position - _last,
                      viewId: viewId,
                    ),
            );
          case 'down':
            ensureAdded();
            if (_down) break;
            _down = true;
            _buttons = fields.length > 4 && fields[4] == '2'
                ? kSecondaryMouseButton
                : kPrimaryMouseButton;
            _dragging = false;
            _downAt = position;
            _pointer++;
            events.add(
              PointerDownEvent(
                timeStamp: time,
                kind: PointerDeviceKind.mouse,
                device: deviceId,
                pointer: _pointer,
                position: position,
                buttons: _buttons,
                viewId: viewId,
              ),
            );
          case 'up':
            if (!_down) break;
            _down = false;
            events.add(
              PointerUpEvent(
                timeStamp: time,
                kind: PointerDeviceKind.mouse,
                device: deviceId,
                pointer: _pointer,
                position: position,
                viewId: viewId,
              ),
            );
          case 'leave':
            events.addAll(release());
            return events;
        }
      case 'scroll':
        final dy = fields.length > 3 ? double.tryParse(fields[3]) : null;
        if (dy == null || dy == 0) return const [];
        ensureAdded();
        events.add(
          PointerScrollEvent(
            timeStamp: time,
            kind: PointerDeviceKind.mouse,
            device: deviceId,
            position: position,
            scrollDelta: Offset(0, dy),
            viewId: viewId,
          ),
        );
      default:
        return const [];
    }
    _last = position;
    return events;
  }

  /// Ends a press and removes the device, e.g. when the ray leaves the panel.
  List<PointerEvent> release() {
    final time = _clock.elapsed;
    final events = <PointerEvent>[];
    if (_down) {
      _down = false;
      events.add(
        PointerCancelEvent(
          timeStamp: time,
          kind: PointerDeviceKind.mouse,
          device: deviceId,
          pointer: _pointer,
          position: _last,
          viewId: _viewId,
        ),
      );
    }
    if (_added) {
      _added = false;
      events.add(
        PointerRemovedEvent(
          timeStamp: time,
          kind: PointerDeviceKind.mouse,
          device: deviceId,
          position: _last,
          viewId: _viewId,
        ),
      );
    }
    return events;
  }
}
