// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cb_file_manager/services/media/media_kit_playback.dart';
import 'package:cb_file_manager/services/media/vr_video_shader.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/ui/components/video/quest_vr_launch_dialog.dart';
import 'package:window_manager/window_manager.dart';
import 'package:path/path.dart' as pathlib;
import 'package:image/image.dart' as img;
import 'package:cb_native/cb_native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:open_filex/open_filex.dart';
import 'package:gal/gal.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/image_viewer_screen.dart';
// Windows PiP uses a separate OS window (external process).

import '../../../../services/pip_window_service.dart';
import '../pip_window/windows_pip_overlay.dart';
import '../../../../services/streaming/smb_http_proxy_server.dart';
import 'package:cb_file_manager/ui/state/video_ui_state.dart';

import '../../../../helpers/files/file_type_registry.dart';
import '../../../../helpers/core/user_preferences.dart';
import '../../streaming/stream_speed_indicator.dart';
import '../../streaming/buffer_info_widget.dart';
import '../../../utils/format_utils.dart';
import '../../../utils/route.dart';
import '../../../../config/languages/app_localizations.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import '../../../tab_manager/core/tab_manager.dart';
import 'video_player_advanced_menu.dart';
import 'video_player_context_menu_region.dart';
import 'video_player_desktop_toolbar.dart';
import 'video_cut_panel.dart';
import 'video_player_control_buttons.dart';
import 'video_player_dialogs.dart';
import 'video_player_fast_seek.dart';
import 'video_player_loading.dart';
import 'video_player_models.dart';
import 'video_player_seek_preview.dart';
import 'video_player_seek_slider.dart';
import 'video_player_utils.dart';
import 'video_player_osd.dart';
import 'video_performance_overlay.dart';
import '../local_subtitle_overlay.dart';
import '../mobile_subtitle_sheet.dart';
import '../../../../services/media/mobile_subtitle_worker.dart';
import '../subtitle_status_overlay.dart';
import '../subtitle_settings_panel.dart';
import '../../../../services/media/subtitle_services.dart';
import '../../../screens/settings/local_ai_advisor_settings_section.dart';
import 'video_playlist.dart';
import 'audio_track_choices.dart';
import 'package:cb_file_manager/config/translation_helper.dart';

part 'video_player.volume.dart';
part 'video_player.settings.dart';

/// Unified video player component supporting multiple media sources
/// Consolidates functionality from CustomVideoPlayer and StreamingMediaPlayer
class VideoPlayer extends StatefulWidget {
  // Media source properties
  final File? file;
  final String? streamingUrl;
  final String? smbMrl;
  final Stream<List<int>>? fileStream;

  // Media metadata
  final String fileName;
  final FileCategory? fileType;

  // Playback configuration
  final bool autoPlay;
  final Duration initialPosition;
  final bool looping;
  final bool showControls;
  final bool allowFullScreen;
  final bool allowMuting;
  final bool allowPlaybackSpeedChanging;

  // Callback functions
  final Function(Map<String, dynamic>)? onVideoInitialized;
  final Function(String)? onError;
  final VoidCallback? onNextVideo;
  final VoidCallback? onPreviousVideo;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onControlVisibilityChanged;
  final VoidCallback? onFullScreenChanged;
  final VoidCallback? onInitialized;
  final Function(String folderPath, String highlightedFileName)? onOpenFolder;

  // Navigation state
  /// [onNextVideo] also runs when a non-looping video plays to the end.
  final bool hasNextVideo;
  final bool hasPreviousVideo;

  /// Starts in fullscreen, for a player that replaces one already in
  /// fullscreen (the window or system UI is still in that state).
  final bool initiallyFullScreen;

  /// Files offered by the playlist button; it is hidden for fewer than two.
  final List<File>? playlist;
  final ValueChanged<File>? onPlaylistItemSelected;

  // UI configuration
  final bool showStreamingSpeed;
  final VoidCallback? onToggleStreamingSpeed;

  /// AI subtitles generate to the end of the media, also while paused. Compact
  /// previews pass false to stay within a short window around the playhead.
  final bool continuousAiSubtitles;

  const VideoPlayer._({
    super.key,
    this.file,
    this.streamingUrl,
    this.smbMrl,
    this.fileStream,
    required this.fileName,
    this.fileType,
    this.autoPlay = true,
    this.initialPosition = Duration.zero,
    this.looping = false,
    this.showControls = true,
    this.allowFullScreen = true,
    this.allowMuting = true,
    this.allowPlaybackSpeedChanging = true,
    this.onVideoInitialized,
    this.onError,
    this.onNextVideo,
    this.onPreviousVideo,
    this.onClose,
    this.onControlVisibilityChanged,
    this.onFullScreenChanged,
    this.onInitialized,
    this.onOpenFolder,
    this.hasNextVideo = false,
    this.hasPreviousVideo = false,
    this.playlist,
    this.onPlaylistItemSelected,
    this.initiallyFullScreen = false,
    this.showStreamingSpeed = false,
    this.onToggleStreamingSpeed,
    this.continuousAiSubtitles = true,
  }) : assert(
         file != null ||
             streamingUrl != null ||
             smbMrl != null ||
             fileStream != null,
         'At least one media source must be provided',
       );

  /// Constructor for local file playback
  VideoPlayer.file({
    Key? key,
    required File file,
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
    bool looping = false,
    bool showControls = true,
    bool allowFullScreen = true,
    bool allowMuting = true,
    bool allowPlaybackSpeedChanging = true,
    Function(Map<String, dynamic>)? onVideoInitialized,
    Function(String)? onError,
    VoidCallback? onNextVideo,
    VoidCallback? onPreviousVideo,
    ValueChanged<bool>? onControlVisibilityChanged,
    VoidCallback? onFullScreenChanged,
    VoidCallback? onInitialized,
    Function(String folderPath, String highlightedFileName)? onOpenFolder,
    bool hasNextVideo = false,
    bool hasPreviousVideo = false,
    List<File>? playlist,
    ValueChanged<File>? onPlaylistItemSelected,
    bool initiallyFullScreen = false,
    bool showStreamingSpeed = false,
    VoidCallback? onToggleStreamingSpeed,
    bool continuousAiSubtitles = true,
  }) : this._(
         key: key,
         file: file,
         initialPosition: initialPosition,
         fileName: pathlib.basename(file.path),
         fileType: FileTypeRegistry.getCategory(
           VideoPlayerUtils.extensionFromPath(file.path),
         ),
         autoPlay: autoPlay,
         looping: looping,
         showControls: showControls,
         allowFullScreen: allowFullScreen,
         allowMuting: allowMuting,
         allowPlaybackSpeedChanging: allowPlaybackSpeedChanging,
         onVideoInitialized: onVideoInitialized,
         onError: onError,
         onNextVideo: onNextVideo,
         onPreviousVideo: onPreviousVideo,
         onControlVisibilityChanged: onControlVisibilityChanged,
         onFullScreenChanged: onFullScreenChanged,
         onInitialized: onInitialized,
         onOpenFolder: onOpenFolder,
         hasNextVideo: hasNextVideo,
         hasPreviousVideo: hasPreviousVideo,
         playlist: playlist,
         onPlaylistItemSelected: onPlaylistItemSelected,
         initiallyFullScreen: initiallyFullScreen,
         showStreamingSpeed: showStreamingSpeed,
         onToggleStreamingSpeed: onToggleStreamingSpeed,
         continuousAiSubtitles: continuousAiSubtitles,
       );

  /// Constructor for streaming URL playback
  VideoPlayer.url({
    Key? key,
    required String streamingUrl,
    required String fileName,
    FileCategory? fileType,
    bool autoPlay = true,
    bool looping = false,
    bool showControls = true,
    bool allowFullScreen = true,
    bool allowMuting = true,
    bool allowPlaybackSpeedChanging = true,
    Function(Map<String, dynamic>)? onVideoInitialized,
    Function(String)? onError,
    VoidCallback? onClose,
    ValueChanged<bool>? onControlVisibilityChanged,
    VoidCallback? onFullScreenChanged,
    VoidCallback? onInitialized,
    bool showStreamingSpeed = false,
    VoidCallback? onToggleStreamingSpeed,
  }) : this._(
         key: key,
         streamingUrl: streamingUrl,
         fileName: fileName,
         fileType:
             fileType ??
             FileTypeRegistry.getCategory(
               VideoPlayerUtils.extensionFromPath(fileName),
             ),
         autoPlay: autoPlay,
         looping: looping,
         showControls: showControls,
         allowFullScreen: allowFullScreen,
         allowMuting: allowMuting,
         allowPlaybackSpeedChanging: allowPlaybackSpeedChanging,
         onVideoInitialized: onVideoInitialized,
         onError: onError,
         onClose: onClose,
         onControlVisibilityChanged: onControlVisibilityChanged,
         onFullScreenChanged: onFullScreenChanged,
         onInitialized: onInitialized,
         showStreamingSpeed: showStreamingSpeed,
         onToggleStreamingSpeed: onToggleStreamingSpeed,
       );

  /// Constructor for SMB MRL playback
  VideoPlayer.smb({
    Key? key,
    required String smbMrl,
    required String fileName,
    FileCategory? fileType,
    bool autoPlay = true,
    bool looping = false,
    bool showControls = true,
    bool allowFullScreen = true,
    bool allowMuting = true,
    bool allowPlaybackSpeedChanging = true,
    Function(Map<String, dynamic>)? onVideoInitialized,
    Function(String)? onError,
    VoidCallback? onClose,
    ValueChanged<bool>? onControlVisibilityChanged,
    VoidCallback? onFullScreenChanged,
    VoidCallback? onInitialized,
    bool showStreamingSpeed = false,
    VoidCallback? onToggleStreamingSpeed,
  }) : this._(
         key: key,
         smbMrl: smbMrl,
         fileName: fileName,
         fileType:
             fileType ??
             FileTypeRegistry.getCategory(
               VideoPlayerUtils.extensionFromPath(fileName),
             ),
         autoPlay: autoPlay,
         looping: looping,
         showControls: showControls,
         allowFullScreen: allowFullScreen,
         allowMuting: allowMuting,
         allowPlaybackSpeedChanging: allowPlaybackSpeedChanging,
         onVideoInitialized: onVideoInitialized,
         onError: onError,
         onClose: onClose,
         onControlVisibilityChanged: onControlVisibilityChanged,
         onFullScreenChanged: onFullScreenChanged,
         onInitialized: onInitialized,
         showStreamingSpeed: showStreamingSpeed,
         onToggleStreamingSpeed: onToggleStreamingSpeed,
       );

  /// Constructor for file stream playback
  VideoPlayer.stream({
    Key? key,
    required Stream<List<int>> fileStream,
    required String fileName,
    FileCategory? fileType,
    bool autoPlay = true,
    bool looping = false,
    bool showControls = true,
    bool allowFullScreen = true,
    bool allowMuting = true,
    bool allowPlaybackSpeedChanging = true,
    Function(Map<String, dynamic>)? onVideoInitialized,
    Function(String)? onError,
    VoidCallback? onClose,
    ValueChanged<bool>? onControlVisibilityChanged,
    VoidCallback? onFullScreenChanged,
    VoidCallback? onInitialized,
    bool showStreamingSpeed = false,
    VoidCallback? onToggleStreamingSpeed,
  }) : this._(
         key: key,
         fileStream: fileStream,
         fileName: fileName,
         fileType:
             fileType ??
             FileTypeRegistry.getCategory(
               VideoPlayerUtils.extensionFromPath(fileName),
             ),
         autoPlay: autoPlay,
         looping: looping,
         showControls: showControls,
         allowFullScreen: allowFullScreen,
         allowMuting: allowMuting,
         allowPlaybackSpeedChanging: allowPlaybackSpeedChanging,
         onVideoInitialized: onVideoInitialized,
         onError: onError,
         onClose: onClose,
         onControlVisibilityChanged: onControlVisibilityChanged,
         onFullScreenChanged: onFullScreenChanged,
         onInitialized: onInitialized,
         showStreamingSpeed: showStreamingSpeed,
         onToggleStreamingSpeed: onToggleStreamingSpeed,
       );

  @override
  State<VideoPlayer> createState() => _VideoPlayerState();
}

class _VideoPlayerState extends _VideoPlayerSettingsHost
    with
        WidgetsBindingObserver,
        _VideoPlayerVolumeMixin,
        _VideoPlayerSettingsMixin {
  // media_kit controllers
  @override
  PlaybackPlayer? _player;
  @override
  PlaybackVideoController? _videoController;

  // RepaintBoundary key for screenshot capture
  final GlobalKey _screenshotKey = GlobalKey();

  // State variables
  bool _isLoading = true;
  bool _hasError = false;
  late bool _isFullScreen = widget.initiallyFullScreen;
  bool _isDesktopFullScreenToggleInProgress = false;
  bool _desktopWasMaximizedBeforeFullScreen = false;
  bool? _desktopWasResizableBeforeFullScreen;
  Rect? _desktopBoundsBeforeFullScreen;
  bool _isPlaying = false;
  @override
  bool _isMuted = false;
  String _errorMessage = '';
  @override
  double _savedVolume = 70.0;
  bool _showControls = true;
  bool _cutMode = false;
  bool _playerMenuOpen = false;
  final _cutPanelKey = GlobalKey<VideoCutPanelState>();
  final bool _showSpeedIndicator = false;

  // The end of playback hands over to the next video only once.
  bool _advancedToNextVideo = false;

  // Persist a software-decoding preference only once after a GPU error.
  bool _hwDecodeFallbackAttempted = false;

  // Seeking state to prevent loading indicator during seek
  bool _isSeeking = false;
  Timer? _seekingTimer;
  Duration? _seekDragPosition;
  // Bumped by every new seek drag, so a finished drag that is still landing
  // does not clear the state of the drag that replaced it.
  int _seekDragGeneration = 0;
  Timer? _seekPreviewTimer;
  Duration? _pendingSeekPreview;
  bool _pendingSeekPreviewExact = false;
  // The last preview already landed on this exact frame; releasing there needs
  // no second seek.
  Duration? _exactPreviewTarget;
  Future<void>? _exactPreviewSeek;

  // Seek bar hover thumbnails, decoded apart from the main player.
  VideoSeekPreviewController? _seekHoverFrames;
  bool _isHoveringSeekBar = false;

  // New advanced features state
  @override
  final List<SubtitleTrack> _subtitleTracks = [];
  @override
  int? _selectedSubtitleTrack = -1;
  @override
  double _playbackSpeed = 1.0;
  bool _isPictureInPicture = false;
  bool _isAndroidPip = false;
  // When true, do not render the video surface to avoid texture overlay over new routes (Android)
  bool _suspendVideoSurface = false;

  // PiP IPC (desktop): server to receive state back from PiP window
  ServerSocket? _pipServer;
  Socket? _pipClient;
  StreamSubscription<Socket>? _pipServerSub;
  StreamSubscription<String>? _pipMsgSub;
  String? _pipToken;

  // Video filters
  @override
  double _brightness = 1.0; // The filter sliders use 100% as neutral.
  @override
  double _contrast = 1.0;
  @override
  double _saturation = 1.0;

  // Sleep timer
  Timer? _sleepTimer;
  @override
  Duration? _sleepDuration;

  // GPU VR 180/360 projection state
  @override
  VrViewState _vrView = const VrViewState();
  final VrShaderController _vrShader = VrShaderController();

  // Viewport-capped output texture sizing (prevents 8K DXGI surface OOM)
  Timer? _outputSizeTimer;
  Size _lastViewportSize = Size.zero;
  double _lastViewportDpr = 1.0;

  // Throttle mouse-move control timer resets so hovering doesn't setState every pixel
  DateTime _lastHoverRefresh = DateTime.fromMillisecondsSinceEpoch(0);

  // Video statistics - placeholder for future use
  Timer? _statsUpdateTimer;

  // Video player settings
  @override
  String _selectedCodec = 'auto'; // auto, h264, h265, vp9, av1
  @override
  String _videoDecoder = 'auto'; // auto, software, hardware
  @override
  bool get _hardwareAcceleration =>
      _buildVideoControllerConfig().enableHardwareAcceleration;
  @override
  String _audioDecoder = 'auto'; // auto, software, hardware
  @override
  int _bufferSize = 10; // MB
  @override
  int _networkTimeout = 30; // seconds
  @override
  String _subtitleEncoding = 'utf-8';
  @override
  String _videoOutputFormat = 'auto'; // auto, yuv420p, rgb24
  @override
  String _videoScaleMode = 'contain'; // cover, contain, fill, fitWidth, fitHeight, none, scaleDown

  // Timers
  Timer? _initializationTimeout;
  Timer? _hideControlsTimer;
  static const Duration _controlsAutoHideDuration = Duration(seconds: 3);

  // Streaming state
  Stream<List<int>>? _currentStream;
  StreamController<List<int>>? _streamController;
  int _totalBytesBuffered = 0;
  int _chunkCountBuffered = 0;

  // Progressive buffering state
  File? _tempFile;
  RandomAccessFile? _tempRaf;
  StreamSubscription<List<int>>? _bufferSub;
  int _bytesWritten = 0;
  bool _playerOpenedFromTemp = false;
  Timer? _noDataTimer;
  DateTime? _firstDataTime;

  @override
  double _lastVolume = 70.0;
  @override
  bool _isRestoringVolume = false;

  Map<String, dynamic>? _videoMetadata;
  bool _hasNotifiedInitialization = false;

  // Clicking the player focuses it, so its keys work when it's embedded
  // (e.g. the file preview pane) and autofocus didn't apply.
  final FocusNode _keyboardFocusNode = FocusNode(
    debugLabel: 'video-player-keyboard',
  );

  // Fast forward/rewind state (long press on mobile, hold arrow on desktop)
  bool _isFastSeeking = false;
  bool _fastSeekingForward = true; // true = forward, false = backward
  Timer? _fastSeekTimer;
  int _fastSeekSeconds = 5; // Current seek amount, increases over time
  int _fastSeekTicks = 0; // Count of seek ticks to accelerate

  // Centered OSD (volume level, wheel seek offset, wheel mode switch)
  bool _osdVisible = false;
  IconData? _osdIcon;
  String _osdLabel = '';
  double? _osdProgress;
  String? _osdHint;
  Timer? _osdTimer;

  // Mouse wheel over the video: volume or seek; middle-click toggles
  @override
  VideoWheelAction _videoWheelAction = VideoWheelAction.volume;
  static const int _wheelSeekStepSeconds = 5;
  Duration _wheelSeekOrigin = Duration.zero;
  Timer? _wheelSeekCommitTimer;

  // Seek speed: 0=slow, 1=medium, 2=fast — loaded from preferences
  @override
  int _videoSeekSpeed = 1;
  // Off: a held seek keeps its first step instead of growing over time.
  @override
  bool _videoSeekAcceleration = false;
  @override
  int _videoKeyboardSeekSeconds =
      UserPreferences.defaultVideoKeyboardSeekSeconds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VideoUiState.notifyPlayerMounted();

    // Ensure system UI is visible when video player starts (not fullscreen)
    if (Platform.isAndroid || Platform.isIOS) {
      if (!_isFullScreen) {
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
        );
        // Explicitly set light status bar icons to ensure visibility on dark backgrounds
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      }
      // Guard against plugins or platform views hiding system UI unexpectedly
      SystemChrome.setSystemUIChangeCallback((visible) async {
        if (!mounted) return;
        if (!_isFullScreen && visible == false) {
          await SystemChrome.setEnabledSystemUIMode(
            SystemUiMode.manual,
            overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
          );
          SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
        }
      });
    }

    // Load settings first, then initialize the player so configuration is applied
    _loadSettings().whenComplete(_initializePlayer);
    _setupAndroidPipChannelListener();
  }

  void _showWindowsOverlayPip(
    BuildContext context, {
    required String sourceType,
    required String source,
    required String fileName,
    required int positionMs,
    required double volume,
    required bool playing,
  }) async {
    // Pause current playback to avoid double audio while overlay plays
    try {
      if (_player != null && _player!.state.playing) {
        await _player!.pause();
      }
    } catch (_) {}

    if (context.mounted) {
      WindowsPipOverlay.show(
        context,
        args: {
          'sourceType': sourceType,
          'source': source,
          'fileName': fileName,
          'positionMs': positionMs,
          'volume': volume,
          'playing': playing,
        },
        onClose:
            ({
              required int positionMs,
              required double volume,
              required bool playing,
            }) async {
              try {
                if (_player != null) {
                  await _player!.seek(Duration(milliseconds: positionMs));
                  await _player!.setVolume(volume.clamp(0.0, 100.0));
                  if (playing) {
                    await _player!.play();
                  }
                }
              } catch (_) {}
              if (mounted) {
                setState(() => _isPictureInPicture = false);
              }
            },
      );

      if (mounted) {
        setState(() => _isPictureInPicture = true);
        final l10n = AppLocalizations.of(context)!;
        AppToast.success(context, l10n.pipOverlayEnabled);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VideoUiState.notifyPlayerDisposed();
    _disposeResources();
    _osdTimer?.cancel();
    _wheelSeekCommitTimer?.cancel();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startHideControlsTimer();
    }
  }

  void _disposeResources() {
    try {
      _outputSizeTimer?.cancel();
      _outputSizeTimer = null;
      _vrShader.dispose();
      _releaseMediaResources();
      // Clear video controller reference before disposing the player
      _videoController = null;
      _player?.dispose();
      _player = null;

      // Close PiP IPC if any
      _pipMsgSub?.cancel();
      _pipServerSub?.cancel();
      _pipClient?.destroy();
      _pipServer?.close();
    } catch (e) {
      debugPrint('Error disposing resources: $e');
    }
    // Reset global fullscreen flag if needed
    try {
      if (VideoUiState.isFullscreen.value == true) {
        VideoUiState.isFullscreen.value = false;
      }
    } catch (_) {}
  }

  /// Releases everything tied to the current media source while keeping the
  /// player, its video surface and the PiP link alive for the next source.
  void _releaseMediaResources() {
    try {
      _hideControlsTimer?.cancel();

      _initializationTimeout?.cancel();
      _noDataTimer?.cancel();
      _bufferSub?.cancel();
      _sleepTimer?.cancel();
      _statsUpdateTimer?.cancel();
      _seekingTimer?.cancel();
      _seekPreviewTimer?.cancel();
      _seekPreviewTimer = null;
      _pendingSeekPreview = null;
      _seekDragPosition = null;
      _seekDragGeneration++;
      _isSeeking = false;
      _seekHoverFrames?.dispose();
      _seekHoverFrames = null;
      _isHoveringSeekBar = false;
      _fastSeekTimer?.cancel();
      _isFastSeeking = false;
      _outputSizeTimer?.cancel();
      _outputSizeTimer = null;
      if (_vrView.isActive) {
        _vrView = const VrViewState();
        unawaited(_vrShader.clear(_player));
      }
      // Cleared so a later full dispose does not close or delete them twice.
      _tempRaf?.close();
      _tempRaf = null;
      _tempFile?.delete();
      _tempFile = null;

      _streamController?.close();
      _streamController = null;
    } catch (e) {
      debugPrint('Error releasing media resources: $e');
    }
  }

  void _setupAndroidPipChannelListener() {
    if (!kIsWeb && Platform.isAndroid) {
      const channel = MethodChannel('cb_file_manager/pip');
      channel.setMethodCallHandler((call) async {
        debugPrint('PiP channel method call: ${call.method}');

        if (call.method == 'onPipChanged') {
          final args = call.arguments;
          bool inPip = false;
          if (args is Map) {
            inPip = args['inPip'] == true;
          }

          debugPrint('PiP state changed: $inPip');

          if (mounted) {
            setState(() {
              _isAndroidPip = inPip;
            });
          }

          if (inPip) {
            debugPrint('Entering Android PiP mode');
          } else {
            debugPrint('Exiting Android PiP mode');
            // Try to restore state from native PiP payload if provided
            try {
              int posMs = 0;
              bool playing = false;
              double? volume;
              if (args is Map) {
                posMs = (args['positionMs'] as num?)?.toInt() ?? 0;
                playing = args['playing'] == true;
                volume = (args['volume'] as num?)?.toDouble();
              }
              if (_player != null) {
                if (posMs > 0) {
                  await _player!.seek(Duration(milliseconds: posMs));
                }
                if (volume != null) {
                  await _player!.setVolume((volume * 100).clamp(0.0, 100.0));
                }
                if (playing) {
                  await _player!.play();
                }
              }
            } catch (e) {
              debugPrint('Restore after PiP error: $e');
            }
          }
        }
      });
    }
  }

  @override
  void didUpdateWidget(VideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reinitialize if media source changed
    if (_hasMediaSourceChanged(oldWidget)) {
      _cutMode = false;
      if (_hasError) {
        // A failed source (e.g. a hardware-decode fallback) needs a fresh
        // player so the updated decoding preferences take effect.
        _disposeResources();
      } else {
        // Reuse the player and its video surface: recreating libmpv and the
        // texture on every switch is the slow part of opening the next video.
        _releaseMediaResources();
        _videoMetadata = null;
      }
      _initializePlayer();
    }
  }

  bool _hasMediaSourceChanged(VideoPlayer oldWidget) {
    return oldWidget.file?.path != widget.file?.path ||
        oldWidget.streamingUrl != widget.streamingUrl ||
        oldWidget.smbMrl != widget.smbMrl ||
        oldWidget.fileStream != widget.fileStream;
  }

  /// Applies the persisted decoder choice to libmpv.
  @override
  PlaybackVideoConfiguration _buildVideoControllerConfig() =>
      PlaybackVideoConfiguration.forDecoder(_videoDecoder);

  Future<void> _initializePlayer() async {
    if (!mounted) return;
    try {
      setState(() {
        _isLoading = true;
        _hasError = false;
        _errorMessage = '';
      });

      // Fresh initialization: allow a software-decoding fallback attempt again
      // for this media source.
      _hwDecodeFallbackAttempted = false;
      _hasNotifiedInitialization = false;

      _initializationTimeout?.cancel();
      _initializationTimeout = Timer(const Duration(seconds: 30), () {
        if (_isLoading && mounted) {
          setState(() {
            _isLoading = false;
            _hasError = true;
            _errorMessage = 'Video initialization timed out after 30 seconds';
          });
          widget.onError?.call(_errorMessage);
        }
      });

      // Load saved volume and mute preferences
      final userPreferences = UserPreferences.instance;
      await userPreferences.init();

      // Seek speed is already loaded by _loadSettings, which runs first.
      final (savedVolume, savedMuted) = await (
        userPreferences.getVideoPlayerVolume(),
        userPreferences.getVideoPlayerMute(),
      ).wait;
      // Disposed while loading preferences: don't create an orphaned player.
      if (!mounted) return;
      if (savedVolume > 0.1) _lastVolume = savedVolume;

      setState(() {
        _savedVolume = savedVolume.clamp(0.0, 100.0);

        _isMuted = savedMuted;
      });

      debugPrint(
        'Loaded volume preferences - volume: ${_savedVolume.toStringAsFixed(1)}, muted: $_isMuted',
      );

      // Avoid early player volume stream events overriding restored volume during initialization.
      _isRestoringVolume = true;

      {
        if (_player == null) {
          final isNetworkSource =
              widget.smbMrl != null || widget.streamingUrl != null;
          _player = PlaybackPlayer(
            configuration: PlaybackConfiguration(
              networkCaching: Duration(seconds: isNetworkSource ? 5 : 1),
              looping: widget.looping,
              bufferSizeMb: math.max(_bufferSize, 64),
            ),
          );
          _videoController = PlaybackVideoController(
            _player!,
            configuration: _buildVideoControllerConfig(),
          );
          _setupPlayerEventListeners();
        }
      }

      // Open media based on source type
      await _openMediaSource();
      if (!mounted) return;
      if (widget.initialPosition > Duration.zero) {
        await _player?.seek(widget.initialPosition);
        if (!mounted) return;
      }

      // Apply saved volume preferences with multiple attempts
      await _applyVolumeSettings();
      _isRestoringVolume = false;

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error initializing player: $e');
      _isRestoringVolume = false;
      if (mounted) {
        setState(() {
          _errorMessage = 'Error initializing player: $e';
          _isLoading = false;
          _hasError = true;
        });
        widget.onError?.call(_errorMessage);
      }
    }
  }

  void _setupPlayerEventListeners() {
    final player = _player;
    if (player == null) return;
    bool isCurrent() => mounted && identical(_player, player);

    // Track buffering state - but ignore buffering during seek to prevent UI flicker
    player.stream.buffering.listen((buffering) {
      if (!_isSeeking && isCurrent()) {
        setState(() {
          _isLoading = buffering;
        });
      }
    });

    // Track play state changes
    player.stream.playing.listen((playing) {
      if (isCurrent() && _isPlaying != playing) {
        setState(() {
          _isPlaying = playing;
        });
        if (playing) {
          _startHideControlsTimer();
        } else {
          _hideControlsTimer?.cancel();
          _showControlsWithTimer();
        }
      }
    });

    // Persist only user changes (in the volume mixin). media_kit's initial default
    // volume must not overwrite the restored volume or mute preference.
    player.stream.volume.listen((_) {
      if (isCurrent()) setState(() {});
    });
    player.stream.duration.listen((duration) {
      if (isCurrent() && duration > Duration.zero) _extractVideoMetadata();
    });
    player.stream.width.listen((width) {
      if (isCurrent() && width != null) {
        _extractVideoMetadata();
        _scheduleOutputSizeSync();
      }
    });
    player.stream.videoParams.listen((_) {
      if (isCurrent()) _scheduleOutputSizeSync();
    });
    player.stream.completed.listen((completed) {
      if (!completed || !isCurrent() || _advancedToNextVideo || _cutMode) {
        return;
      }
      if (widget.looping || !widget.hasNextVideo) return;
      _advancedToNextVideo = true;
      widget.onNextVideo?.call();
    });

    // Track errors
    player.stream.error.listen((error) {
      if (!isCurrent()) return;
      debugPrint('Player error: $error');

      // A missing/unavailable audio device (no sound card, disabled output,
      // headless CI runner) does not stop mpv from decoding and playing
      // video — it just plays silently. Surfacing this as a fatal error
      // would replace working video controls with an error screen over
      // something the user cannot even hear is wrong.
      if (_isAudioDeviceError(error)) {
        return;
      }

      // Corrupt audio packets ("Error decoding audio.") are skipped by mpv and
      // playback continues, so keep the player instead of showing an error.
      if (PlaybackPlayer.isRecoverableAudioDecodeError(error)) {
        return;
      }

      // Hardware (D3D11/Direct3D) decoding can fail on some Windows
      // GPUs/drivers or under GPU-memory pressure. We do NOT recreate the
      // VideoController here: another D3D11 device creation against a failing
      // driver can tear down the entire Flutter engine ("Lost connection to
      // device"). PlaybackPlayer instead switches libmpv's decoder to the CPU
      // in place, and the choice is persisted for next time.
      if (PlaybackPlayer.isHardwareDecodeError(error)) {
        final firstFailure = !_hwDecodeFallbackAttempted;
        // On 4K/8K videos, a GPU error is often transient VRAM pressure rather
        // than a broken driver: fall back for this session without permanently
        // locking future playback to CPU decoding.
        if (!(_player?.isLargeVideo ?? false)) {
          _persistSoftwareDecodingPreference();
        } else {
          _hwDecodeFallbackAttempted = true;
        }
        if (_player?.fellBackToSoftware ?? false) {
          if (firstFailure && mounted) {
            AppToast.warning(
              context,
              AppLocalizations.of(context)!.videoDecodingFellBackToCpu,
            );
          }
          return;
        }
        if (mounted && !_hasError) {
          setState(() {
            _hasError = true;
            _errorMessage =
                'Video card ran out of memory while decoding this video. '
                'Hardware acceleration has been disabled — please reopen the '
                'video to retry with software decoding.\n\n'
                'Original error: $error';
          });
          widget.onError?.call(_errorMessage);
        }
        return;
      }

      if (mounted && !_hasError) {
        setState(() {
          _hasError = true;
          _errorMessage = error;
        });
        widget.onError?.call(_errorMessage);
      }
    });
  }

  bool _isAudioDeviceError(String error) {
    final lower = error.toLowerCase();
    return lower.contains('audio device') || lower.contains('no sound');
  }

  /// Persists `video_decoder=software` so the next playback session on this
  /// machine skips the failing hardware path. Does not touch the live
  /// player/controller — see notes in the error listener above for why we
  /// avoid creating new GPU resources here.
  void _persistSoftwareDecodingPreference() {
    if (_hwDecodeFallbackAttempted) return;
    _hwDecodeFallbackAttempted = true;
    debugPrint(
      'VideoPlayer: persisting software decoding preference after HW failure',
    );
    () async {
      try {
        final prefs = UserPreferences.instance;
        await prefs.init();
        await prefs.setVideoPlayerBool('hardware_acceleration', false);
        await prefs.setVideoPlayerString('video_decoder', 'software');
        // Update in-memory state so a manual settings reopen reflects reality.
        if (mounted) _videoDecoder = 'software';
      } catch (e) {
        debugPrint('VideoPlayer: failed to persist software decoding pref: $e');
      }
    }();
  }

  Future<void> _openMediaSource() async {
    // Held locally: dispose() can null _player while open() is in flight.
    final player = _player!;
    if (widget.file != null) {
      // Local file playback
      await player.open(
        PlaybackMedia(widget.file!.path),
        play: widget.autoPlay,
      );
      if (widget.autoPlay && mounted) {
        await player.play();
      }
    } else if (widget.streamingUrl != null) {
      // Streaming URL playback
      await player.open(
        PlaybackMedia(widget.streamingUrl!),
        play: widget.autoPlay,
      );
      if (widget.autoPlay && mounted) {
        await player.play();
      }
    } else if (widget.smbMrl != null) {
      // Direct SMB playback uses the same media_kit backend as local files.
      {
        await _openSmbMrl();
      }
    } else if (widget.fileStream != null) {
      // File stream playback
      await _openFileStream();
    }

    // Metadata comes from the native media_kit event streams.
  }

  Future<void> _openSmbMrl() async {
    // Preserve authentication and escaping for the shared SMB source resolver.
    await _player!.open(PlaybackMedia(widget.smbMrl!), play: widget.autoPlay);
  }

  Future<void> _openFileStream() async {
    // Progressive buffering: start playback after initial buffer
    _streamController = StreamController<List<int>>.broadcast();
    _currentStream = _streamController!.stream;
    debugPrint('VideoPlayer: Starting progressive buffering...');
    // Respect configured initial buffer size (MB)
    final initialBytes = (_bufferSize > 0 ? _bufferSize : 10) * 1024 * 1024;
    await _startProgressiveBufferingAndPlay(
      widget.fileStream!,
      initialBufferBytes: initialBytes,
    );
  }

  void _extractVideoMetadata() {
    if (_player != null &&
        (_player!.state.duration > Duration.zero ||
            _player!.state.width != null)) {
      _initializationTimeout?.cancel();
      _videoMetadata = {
        'duration': _player!.state.duration,
        'width': _player!.state.width,
        'height': _player!.state.height,
      };

      widget.onVideoInitialized?.call(_videoMetadata!);
      if (!_hasNotifiedInitialization) {
        _hasNotifiedInitialization = true;
        widget.onInitialized?.call();
      }
    }
  }

  Future<void> _startProgressiveBufferingAndPlay(
    Stream<List<int>> source, {
    int initialBufferBytes = 2 * 1024 * 1024,
    int flushEveryBytes = 512 * 1024,
  }) async {
    final tempDir = Directory.systemTemp;
    _tempFile = File(
      '${tempDir.path}/temp_media_${DateTime.now().millisecondsSinceEpoch}',
    );

    try {
      _tempRaf = await _tempFile!.open(mode: FileMode.write);
    } catch (e) {
      debugPrint('VideoPlayer: Error opening temp file: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Cannot create temp file: $e';
          _hasError = true;
        });
      }
      return;
    }

    _bytesWritten = 0;
    _playerOpenedFromTemp = false;
    _firstDataTime = null;
    int bytesSinceFlush = 0;

    _noDataTimer?.cancel();
    _noDataTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_firstDataTime == null) return;
      final since = DateTime.now().difference(_firstDataTime!);
      if (since > const Duration(seconds: 30) && _bytesWritten == 0) {
        debugPrint('VideoPlayer: No data for 30s');
        if (mounted) {
          setState(() {
            _errorMessage = 'No data received from stream.';
            _hasError = true;
          });
        }
      }
    });

    _bufferSub = source.listen(
      (chunk) async {
        if (chunk.isEmpty) return;
        _firstDataTime ??= DateTime.now();

        try {
          await _tempRaf!.writeFrom(chunk);
          _bytesWritten += chunk.length;
          bytesSinceFlush += chunk.length;

          if (mounted) {
            setState(() {
              _totalBytesBuffered = _bytesWritten;
              _chunkCountBuffered += 1;
            });
          }
          _streamController?.add(chunk);

          if (bytesSinceFlush >= flushEveryBytes) {
            await _tempRaf!.flush();
            bytesSinceFlush = 0;
          }

          if (!_playerOpenedFromTemp && _bytesWritten >= initialBufferBytes) {
            _playerOpenedFromTemp = true;
            try {
              await _tempRaf!.flush();
            } catch (_) {}
            debugPrint(
              'VideoPlayer: Opening from temp with ${_formatBytes(_bytesWritten)} buffered',
            );
            try {
              await _player!.open(PlaybackMedia(_tempFile!.path));
              if (widget.autoPlay) {
                await _player!.play();
              }
            } catch (e) {
              debugPrint('VideoPlayer: Open error: $e');
              if (mounted) {
                setState(() {
                  _errorMessage = 'Error opening playback: $e';
                  _hasError = true;
                });
              }
            }
          }
        } catch (e) {
          debugPrint('VideoPlayer: Write error: $e');
          if (mounted) {
            setState(() {
              _errorMessage = 'Error writing temp data: $e';
              _hasError = true;
            });
          }
        }
      },
      onError: (e) async {
        debugPrint('VideoPlayer: Buffer error: $e');
        try {
          await _tempRaf?.flush();
          await _tempRaf?.close();
        } catch (_) {}
        if (mounted) {
          setState(() {
            _errorMessage = 'Stream data error: $e';
            _hasError = true;
          });
        }
      },
      onDone: () async {
        debugPrint(
          'VideoPlayer: Buffer done at ${_formatBytes(_bytesWritten)}',
        );
        try {
          await _tempRaf?.flush();
          await _tempRaf?.close();
        } catch (_) {}
        _tempRaf = null;
        if (!_playerOpenedFromTemp && _tempFile != null) {
          try {
            await _player!.open(PlaybackMedia(_tempFile!.path));
            if (widget.autoPlay) {
              await _player!.play();
            }
          } catch (e) {
            debugPrint('VideoPlayer: Open on done error: $e');
          }
        }
      },
      cancelOnError: true,
    );
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    } else if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    } else {
      return '$bytes B';
    }
  }

  @override
  Widget build(BuildContext context) {
    // Determine the appropriate player widget (it already shows its own loading when needed)
    final surface = widget.file != null
        ? _buildLocalFilePlayer()
        : _buildStreamingPlayer();
    // Keep the surface at a stable element depth when diagnostics change.
    final playerWidget = Stack(
      fit: StackFit.passthrough,
      children: [
        surface,
        if (_showPerformance && _player != null)
          Positioned(
            top: CbSpacing.md,
            left: CbSpacing.md,
            right: CbSpacing.md,
            child: VideoPerformanceOverlay(
              key: ObjectKey(_player),
              player: _player!,
            ),
          ),
      ],
    );
    // Local files have their own surface/control layout. Mount the AI session
    // above both layouts so opening a file also starts subtitle generation.
    if (_aiSubtitlesAvailable) {
      return LocalSubtitleLayer(
        key: ValueKey(
          '${widget.file?.path ?? widget.smbMrl ?? widget.streamingUrl ?? _tempFile?.path}:${identityHashCode(_player)}',
        ),
        player: _player,
        controlsVisible: _showControls,
        continuous: widget.continuousAiSubtitles,
        child: playerWidget,
      );
    }
    return playerWidget;
  }

  bool get _mobileSubtitles =>
      MobileSubtitleWorker.supported &&
      !QuestPlatform.isQuest &&
      MobileSubtitleWorker.accepts(widget.file?.path ?? widget.streamingUrl);

  bool get _aiSubtitlesAvailable =>
      widget.fileType == FileCategory.video &&
      (Platform.isWindows ||
          Platform.isLinux ||
          Platform.isMacOS ||
          _mobileSubtitles);

  Widget _buildLocalFilePlayer() {
    if (_hasError) return _buildErrorWidget(_errorMessage);
    return _videoController == null
        ? const Center(child: CbLoadingText(highlightColor: Colors.white))
        : Focus(
            focusNode: _keyboardFocusNode,
            autofocus: true,
            onKeyEvent: (node, event) => _handleKeyEvent(event),
            onFocusChange: (focused) {
              if (!focused) _stopFastSeeking();
            },
            child: Listener(
              onPointerDown: _handlePointerDown,
              onPointerSignal: _handlePointerSignal,
              child: MouseRegion(
                onHover: (_) {
                  if (!_showControls) {
                    _showControlsWithTimer();
                  } else {
                    final now = DateTime.now();
                    if (now.difference(_lastHoverRefresh) >=
                        const Duration(milliseconds: 500)) {
                      _lastHoverRefresh = now;
                      _startHideControlsTimer();
                    }
                  }
                },
                child: GestureDetector(
                  onTap: () {
                    _showControlsWithTimer();
                  },
                  child: Stack(
                    children: [
                      GestureDetector(
                        onDoubleTap: widget.allowFullScreen
                            ? _toggleFullScreen
                            : null,
                        child: VideoPlayerContextMenuRegion(
                          onRequested: _showPlayerContextMenu,
                          child: _buildPrimaryVideoSurface(),
                        ),
                      ),
                      if (_isLoading)
                        Positioned.fill(
                          child: IgnorePointer(child: _buildLoadingWidget()),
                        ),
                      if (_vrView.isActive &&
                          !_isAndroidPip &&
                          widget.showControls &&
                          _showControls)
                        _buildVrHud(),
                      if (!_isAndroidPip &&
                          widget.showControls &&
                          _showControls)
                        _buildCustomControls(),
                      _buildOsd(),
                    ],
                  ),
                ),
              ),
            ),
          );
  }

  // Tránh clip tròn trên desktop để giảm jank; _buildVideoWidget đã cô lập bằng RepaintBoundary.
  Widget _buildPrimaryVideoSurface() {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final surface = _buildVideoWidget();
    if (isDesktop) {
      // No rounded corners on desktop to prevent expensive saveLayer while playing
      return surface;
    }
    return ClipRRect(
      borderRadius: _isFullScreen
          ? BorderRadius.zero
          : BorderRadius.circular(16.0),
      child: surface,
    );
  }

  Widget _buildStreamingPlayer() {
    return Focus(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: (node, event) => _handleKeyEvent(event),
      onFocusChange: (focused) {
        if (!focused) _stopFastSeeking();
      },
      child: Listener(
        onPointerDown: _handlePointerDown,
        onPointerSignal: _handlePointerSignal,
        child: _buildPlayerBody(),
      ),
    );
  }

  Widget _buildPlayerBody() {
    if (_hasError) {
      return _buildErrorWidget(_errorMessage);
    }

    if (_videoController == null) {
      return _buildLoadingWidget();
    }

    return _buildPlayer();
  }

  Widget _buildPlayer() {
    if (widget.fileType == FileCategory.video) {
      return _buildVideoPlayer();
    } else {
      return _buildAudioPlayer();
    }
  }

  Widget _buildVideoPlayer() {
    // On Android we prefer media_kit for all sources

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _showControlsWithTimer();
      },
      onDoubleTap: _toggleFullScreen,
      child: Stack(
        // Hidden desktop overlays are SizedBox.shrink(). Without tight
        // constraints they collapse this Stack (and its positioned media_kit surface)
        // to zero when the controls hide, even though playback keeps running.
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: VideoPlayerContextMenuRegion(
              onRequested: _showPlayerContextMenu,
              child: _buildVideoWidget(),
            ),
          ),
          if (_isLoading)
            Positioned.fill(child: IgnorePointer(child: _buildLoadingWidget())),
          if (_vrView.isActive &&
              !_isAndroidPip &&
              widget.showControls &&
              _showControls)
            _buildVrHud(),
          if (widget.showControls && _showControls) _buildCustomControls(),
          if (widget.smbMrl != null && !_isAndroidPip && !_suspendVideoSurface)
            if (_player case final player?)
              PositionedDirectional(
                top: 12,
                end: 12,
                child: _SmbPlaybackSpeedBadge(
                  key: ObjectKey(player),
                  player: player,
                ),
              ),
          if (_showSpeedIndicator && _currentStream != null)
            _buildSpeedIndicatorOverlay(),
          _buildFastSeekIndicator(),
          _buildOsd(),
        ],
      ),
    );
  }

  @override
  void _setVrView(VrViewState next) {
    if (!mounted) return;
    final modeChanged = next.mode != _vrView.mode;
    setState(() => _vrView = next);
    final player = _player;
    if (player != null) {
      unawaited(_vrShader.apply(player, next));
    }
    if (modeChanged) {
      _scheduleOutputSizeSync(immediate: true);
    }
  }

  void _scheduleOutputSizeSync({bool immediate = false}) {
    _outputSizeTimer?.cancel();
    void run() {
      if (!mounted) return;
      final player = _player;
      if (player == null) return;
      final videoW = player.state.width ?? 0;
      final videoH = player.state.height ?? 0;
      if (videoW <= 0 || videoH <= 0) return;
      if (_lastViewportSize.width <= 0 || _lastViewportSize.height <= 0) return;

      if (!player.isLargeVideo && !_vrView.isActive) {
        unawaited(player.setOutputSize(width: null, height: null));
        return;
      }
      final capped = PlaybackPlayer.computeCappedOutputSize(
        videoWidth: videoW,
        videoHeight: videoH,
        viewportWidth: _lastViewportSize.width,
        viewportHeight: _lastViewportSize.height,
        devicePixelRatio: _lastViewportDpr,
        forceViewportSize: _vrView.isActive,
      );
      unawaited(
        player.setOutputSize(width: capped?.width, height: capped?.height),
      );
    }

    if (immediate) {
      run();
    } else {
      _outputSizeTimer = Timer(const Duration(milliseconds: 120), run);
    }
  }

  void _onVrPanUpdate(DragUpdateDetails details) {
    if (!_vrView.isSpherical) return;
    final sensitivity = (_vrView.fovDeg / 95.0) * 0.22;
    _setVrView(
      _vrView.copyWith(
        yawDeg: _vrView.yawDeg - details.delta.dx * sensitivity,
        pitchDeg: _vrView.pitchDeg + details.delta.dy * sensitivity,
      ),
    );
  }

  Widget _buildVrHud() {
    return PositionedDirectional(
      top: 12,
      start: 12,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                PhosphorIconsLight.goggles,
                color: Colors.lightBlueAccent,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                _vrView.isSpherical
                    ? '${_vrModeLabel(context, _vrView.mode)} · ${_vrView.fovDeg.round()}°'
                    : _vrModeLabel(context, _vrView.mode),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (_vrView.isSpherical) ...[
                const SizedBox(width: 4),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  tooltip: context.tr.vpVrResetView,
                  icon: const Icon(
                    PhosphorIconsLight.arrowsCounterClockwise,
                    color: Colors.white70,
                    size: 15,
                  ),
                  onPressed: () => _setVrView(_vrView.resetView()),
                ),
              ],
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: context.tr.vpOff,
                icon: const Icon(
                  PhosphorIconsLight.x,
                  color: Colors.white70,
                  size: 15,
                ),
                onPressed: () => _setVrView(const VrViewState()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoWidget() {
    final boxFit = _vrView.isActive
        ? BoxFit.cover
        : VideoPlayerUtils.getBoxFitFromString(_videoScaleMode);

    // Check for media_kit player first (works on all platforms)
    if (_videoController != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final nextSize = constraints.biggest;
          if (nextSize.isFinite &&
              nextSize.width > 0 &&
              nextSize.height > 0 &&
              ((nextSize.width - _lastViewportSize.width).abs() > 8 ||
                  (nextSize.height - _lastViewportSize.height).abs() > 8 ||
                  (dpr - _lastViewportDpr).abs() > 0.05)) {
            _lastViewportSize = nextSize;
            _lastViewportDpr = dpr;
            _scheduleOutputSizeSync();
          }
          Widget videoSurface = RepaintBoundary(
            key: _screenshotKey,
            child: Visibility(
              visible: !_suspendVideoSurface,
              maintainState: true,
              child: PlaybackVideo(
                controller: _videoController!,
                fill: Colors.black,
                fit: boxFit,
              ),
            ),
          );
          if (_vrView.isSpherical) {
            videoSurface = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: _onVrPanUpdate,
              child: videoSurface,
            );
          }
          return videoSurface;
        },
      );
    } else {
      return _buildLoadingWidget();
    }
  }

  // Initialize Exo for Android as a media_kit fallback (non-PiP & PiP)

  // UI Helper Methods
  Widget _buildErrorWidget(String message) {
    return VideoPlayerErrorWidget(
      message: message,
      onRetry: () {
        _disposeResources();
        setState(() {
          _hasError = false;
          _isLoading = true;
        });
        _initializePlayer();
      },
    );
  }

  /// Single unified loading text for init and for the video placeholder.
  /// Avoids "big" VideoPlayerLoadingWidget + a second different loading in SMB/media_kit mode.
  Widget _buildLoadingWidget() {
    return const Center(child: CbLoadingText(highlightColor: Colors.white));
  }

  Widget _buildFastSeekIndicator() {
    return FastSeekIndicator(
      isFastSeeking: _isFastSeeking,
      fastSeekSeconds: _fastSeekSeconds,
      fastSeekingForward: _fastSeekingForward,
    );
  }

  Widget _buildOsd() {
    return VideoPlayerOsd(
      visible: _osdVisible,
      icon: _osdIcon,
      label: _osdLabel,
      progress: _osdProgress,
      hint: _osdHint,
    );
  }

  void _flashOsd({
    required IconData icon,
    required String label,
    double? progress,
    String? hint,
  }) {
    if (!mounted) return;
    _osdTimer?.cancel();
    setState(() {
      _osdVisible = true;
      _osdIcon = icon;
      _osdLabel = label;
      _osdProgress = progress;
      _osdHint = hint;
    });
    // Linger a bit longer when there is a hint to read.
    _osdTimer = Timer(Duration(milliseconds: hint != null ? 2000 : 1200), () {
      if (mounted) setState(() => _osdVisible = false);
    });
  }

  void _flashVolumeOsd({String? hint}) {
    final v = _currentEffectiveVolume0to100();
    _flashOsd(
      icon: v <= 0.1
          ? PhosphorIconsLight.speakerSlash
          : v < 50
          ? PhosphorIconsLight.speakerLow
          : PhosphorIconsLight.speakerHigh,
      label: '${v.round()}%',
      progress: v / 100.0,
      hint: hint,
    );
  }

  /// "Middle-click to switch to `other mode`" for wheel-driven OSDs.
  String _wheelSwitchHint() {
    final l10n = AppLocalizations.of(context)!;
    return l10n.videoWheelSwitchHint(
      _videoWheelAction == VideoWheelAction.volume
          ? l10n.videoWheelSeek
          : l10n.videoWheelVolume,
    );
  }

  Widget _buildAudioPlayer() {
    return Stack(
      children: [
        if (_videoController != null)
          SizedBox(
            width: 1,
            height: 1,
            child: PlaybackVideo(controller: _videoController!),
          ),
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.grey[800],
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Icon(
                  PhosphorIconsLight.musicNote,
                  size: 80,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                widget.fileName,
                style: Theme.of(
                  context,
                ).textTheme.headlineSmall?.copyWith(color: Colors.white),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              _buildAudioControls(),
            ],
          ),
        ),
        if (_showSpeedIndicator && _currentStream != null)
          _buildSpeedIndicatorOverlay(),
      ],
    );
  }

  Widget _buildAudioControls() {
    if (_player == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<bool>(
      stream: _player!.stream.playing,
      builder: (context, snapshot) {
        final isPlaying = snapshot.data ?? false;

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: () => _player!.previous(),
              icon: const Icon(
                PhosphorIconsLight.skipBack,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            IconButton(
              onPressed: () => _player!.playOrPause(),
              icon: Icon(
                isPlaying
                    ? PhosphorIconsLight.pauseCircle
                    : PhosphorIconsLight.playCircle,
                color: Colors.white,
                size: 64,
              ),
            ),
            const SizedBox(width: 16),
            IconButton(
              onPressed: () => _player!.next(),
              icon: const Icon(
                PhosphorIconsLight.skipForward,
                color: Colors.white,
                size: 32,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSpeedIndicatorOverlay() {
    return Positioned(
      top: 16,
      right: 16,
      child: Column(
        children: [
          StreamSpeedIndicator(
            stream: _currentStream,
            label: context.tr.vpStreamSpeed,
          ),
          const SizedBox(height: 12),
          BufferInfoWidget(
            stream: _currentStream,
            label: context.tr.vpBufferInfo,
          ),
          const SizedBox(height: 12),
          Container(
            width: 200,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.black.withValues(alpha: 0.9),
                  Colors.black.withValues(alpha: 0.7),
                ],
              ),
              borderRadius: BorderRadius.circular(16.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Debug Info',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Buffered: ${_formatBytes(_totalBytesBuffered)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
                Text(
                  'Chunks: $_chunkCountBuffered',
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
                Text(
                  'Stream Active: ${_streamController != null ? "Yes" : "No"}',
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Event Handlers
  KeyEventResult _handleKeyEvent(KeyEvent event) {
    // Editable timecodes keep normal text navigation and typing shortcuts.
    if (FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      return KeyEventResult.ignored;
    }
    if (_cutMode &&
        event is KeyDownEvent &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      if (event.logicalKey == LogicalKeyboardKey.keyI) {
        _cutPanelKey.currentState?.markIn();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyO) {
        _cutPanelKey.currentState?.markOut();
        return KeyEventResult.handled;
      }
    }
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.contextMenu ||
            (event.logicalKey == LogicalKeyboardKey.f10 &&
                HardwareKeyboard.instance.isShiftPressed))) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        _showPlayerContextMenu(box.localToGlobal(box.size.center(Offset.zero)));
        return KeyEventResult.handled;
      }
    }
    final isCtrlPressed = HardwareKeyboard.instance.isControlPressed;

    // After a cut thumb is dragged, plain arrows nudge that cut point by 1s
    // (key repeats included) instead of seeking the playhead.
    if (_cutMode &&
        (event is KeyDownEvent || event is KeyRepeatEvent) &&
        (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight) &&
        !isCtrlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !_isFastSeeking) {
      final step = Duration(
        seconds: event.logicalKey == LogicalKeyboardKey.arrowRight ? 1 : -1,
      );
      if (_cutPanelKey.currentState?.nudgeActiveBoundary(step) ?? false) {
        _showControlsWithTimer();
        return KeyEventResult.handled;
      }
    }

    // Our timer owns repetition; consume platform repeats as well.
    if (event is KeyRepeatEvent &&
        (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight)) {
      return KeyEventResult.handled;
    }

    if (event is KeyDownEvent) {
      // Ctrl+Arrow starts at 30 seconds and accelerates while held.
      if (isCtrlPressed && event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        _startFastSeeking(forward: false, withCtrl: true, fromKeyboard: true);
        return KeyEventResult.handled;
      } else if (isCtrlPressed &&
          event.logicalKey == LogicalKeyboardKey.arrowRight) {
        _startFastSeeking(forward: true, withCtrl: true, fromKeyboard: true);
        return KeyEventResult.handled;
      }
      // Spacebar for pause/play
      else if (event.logicalKey == LogicalKeyboardKey.space) {
        _togglePlayPause();
        return KeyEventResult.handled;
      }
      // Arrow keys for seeking (hold for continuous seek)
      else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        _startFastSeeking(forward: false, fromKeyboard: true);
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        _startFastSeeking(forward: true, fromKeyboard: true);
        return KeyEventResult.handled;
      }
      // Arrow up/down for volume
      else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        _increaseVolume();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        _decreaseVolume();
        return KeyEventResult.handled;
      }
      // M for mute/unmute
      else if (event.logicalKey == LogicalKeyboardKey.keyM) {
        _toggleMute();
        return KeyEventResult.handled;
      }
      // F for fullscreen
      else if (event.logicalKey == LogicalKeyboardKey.keyF) {
        _toggleFullScreen();
        return KeyEventResult.handled;
      }
      // R to reset VR camera view
      else if (event.logicalKey == LogicalKeyboardKey.keyR &&
          _vrView.isSpherical) {
        _setVrView(_vrView.resetView());
        _flashOsd(
          icon: PhosphorIconsLight.goggles,
          label: context.tr.vpVrResetView,
        );
        return KeyEventResult.handled;
      }
      // Escape to exit fullscreen
      else if (event.logicalKey == LogicalKeyboardKey.escape) {
        if (_isFullScreen) {
          _toggleFullScreen();
          return KeyEventResult.handled;
        }
      }
    } else if (event is KeyUpEvent) {
      // Stop fast seeking when arrow key is released
      if ((event.logicalKey == LogicalKeyboardKey.arrowLeft ||
              event.logicalKey == LogicalKeyboardKey.arrowRight) &&
          _isFastSeeking) {
        _stopFastSeeking();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _showControlsWithTimer() {
    if (_isAndroidPip) return;
    if (!mounted) return;
    setState(() {
      _showControls = true;
    });
    _startHideControlsTimer();
    widget.onControlVisibilityChanged?.call(true);
  }

  bool _isCurrentlyPlaying() {
    return _player?.state.playing ?? false;
  }

  bool _shouldAutoHideControls() {
    if (!widget.showControls || _cutMode || _playerMenuOpen) return false;
    if (_isAndroidPip) return false;
    if (_isSeeking || _isFastSeeking || _isHoveringSeekBar) return false;
    return _isCurrentlyPlaying();
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    if (!_shouldAutoHideControls()) return;
    _hideControlsTimer = Timer(_controlsAutoHideDuration, () {
      if (mounted && _shouldAutoHideControls()) {
        setState(() {
          _showControls = false;
        });
        widget.onControlVisibilityChanged?.call(false);
      }
    });
  }

  Future<void> _toggleFullScreen() async {
    if (!widget.allowFullScreen) return;

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      // Desktop platforms - use window_manager
      if (_isDesktopFullScreenToggleInProgress) return;
      _isDesktopFullScreenToggleInProgress = true;
      try {
        if (Platform.isWindows) {
          const channel = MethodChannel('cb_file_manager/window_utils');
          final entering = !_isFullScreen;
          await channel.invokeMethod('setNativeFullScreen', {
            'isFullScreen': entering,
          });

          setState(() {
            _isFullScreen = entering;
            _showControls = true;
            _startHideControlsTimer();
          });
          widget.onFullScreenChanged?.call();
          return;
        }

        bool isFullScreen = await windowManager.isFullScreen();
        if (isFullScreen) {
          await windowManager.setFullScreen(false);

          // Allow platform-side size refresh to settle before restoring bounds.
          await Future<void>.delayed(const Duration(milliseconds: 60));

          if (_desktopWasResizableBeforeFullScreen != null) {
            await windowManager.setResizable(
              _desktopWasResizableBeforeFullScreen!,
            );
          } else {
            await windowManager.setResizable(true);
          }

          if (_desktopWasMaximizedBeforeFullScreen) {
            await windowManager.maximize();
          } else if (_desktopBoundsBeforeFullScreen != null) {
            await windowManager.setBounds(_desktopBoundsBeforeFullScreen!);
          }

          _desktopWasMaximizedBeforeFullScreen = false;
          _desktopWasResizableBeforeFullScreen = null;
          _desktopBoundsBeforeFullScreen = null;
        } else {
          _desktopWasMaximizedBeforeFullScreen = await windowManager
              .isMaximized();
          _desktopWasResizableBeforeFullScreen = await windowManager
              .isResizable();
          _desktopBoundsBeforeFullScreen = await windowManager.getBounds();

          await windowManager.setFullScreen(true);
        }

        await windowManager.focus();
        setState(() {
          _isFullScreen = !isFullScreen;
          _showControls = true;
          _startHideControlsTimer();
        });
        widget.onFullScreenChanged?.call();
      } catch (e) {
        debugPrint('Error toggling fullscreen: $e');
      } finally {
        _isDesktopFullScreenToggleInProgress = false;
      }
    } else {
      // Mobile platforms - use system chrome
      setState(() {
        _isFullScreen = !_isFullScreen;
        VideoUiState.isFullscreen.value = _isFullScreen;
        _showControls = true;
        _startHideControlsTimer();
      });

      if (_isFullScreen) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        // Hide all system UI in fullscreen (immersive experience)
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
        // Restore both status bar and nav bar
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
        );
        // Restore light status bar icons after exiting fullscreen
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      }
      widget.onFullScreenChanged?.call();
    }
  }

  void _togglePlayPause() async {
    if (_player != null) {
      if (_player!.state.playing) {
        await _player!.pause();
      } else {
        await _player!.play();
      }
      _showControlsWithTimer();
      if (mounted) setState(() {});
    }
  }

  void _seekForward([int seconds = 10]) async {
    _startSeeking();

    const safetyBuffer = Duration(seconds: 1);

    if (_player != null) {
      final currentPosition = _player!.state.position;
      final dur = _player!.state.duration;
      final maxPos = dur - safetyBuffer < Duration.zero
          ? Duration.zero
          : dur - safetyBuffer;
      final newPosition = currentPosition + Duration(seconds: seconds);
      final seekPosition = newPosition > maxPos ? maxPos : newPosition;
      await _player!.seek(seekPosition);
    }

    _showControlsWithTimer();
  }

  void _seekBackward([int seconds = 10]) async {
    _startSeeking();

    if (_player != null) {
      final currentPosition = _player!.state.position;
      final newPosition = currentPosition - Duration(seconds: seconds);
      final seekPosition = newPosition < Duration.zero
          ? Duration.zero
          : newPosition;
      await _player!.seek(seekPosition);
    }

    _showControlsWithTimer();
  }

  // Fast seeking methods (hold an arrow key; long press opens the player menu)
  // Repeats every 100ms after a hold delay, by the configured key step (30s
  // with Ctrl). With acceleration on, the step grows while held:
  // normal: step -> 5s -> ... -> 10m; Ctrl: 30s -> 60s -> 2m -> ... -> 20m
  void _startFastSeeking({
    required bool forward,
    bool withCtrl = false,
    bool fromKeyboard = false,
  }) {
    if (_isFastSeeking || _player == null) return;

    // Same live, throttled previews as a slider drag, with audio kept playing.
    final origin = _seekDragPosition ?? _player!.state.position;
    _startSeekDrag();
    _seekDragPosition = origin;

    _fastSeekTicks = 0;
    // Lossless cut needs frame-area precision: plain arrows step 1s there.
    final cutPrecision = _cutMode && !withCtrl;
    final baseStep = cutPrecision
        ? 1
        : (fromKeyboard ? _videoKeyboardSeekSeconds : 3);
    _fastSeekSeconds = withCtrl ? 30 : baseStep;

    setState(() {
      _isFastSeeking = true;
      _fastSeekingForward = forward;
    });

    // Perform initial seek
    _advanceFastSeek();

    // Give a normal key tap time to release before continuous seeking starts.
    _fastSeekTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!mounted || !_isFastSeeking) {
        _fastSeekTimer?.cancel();
        return;
      }

      if (fromKeyboard && timer.tick < 4) return;

      // Hold the boundary preview until release instead of resuming into EOF
      // while the user still has the key/finger down.
      final currentPos = _seekDragPosition ?? Duration.zero;
      final totalDuration = _player?.state.duration ?? Duration.zero;

      if (_fastSeekingForward &&
          currentPos >= totalDuration - const Duration(seconds: 1)) {
        return;
      }
      if (!_fastSeekingForward && currentPos <= Duration.zero) {
        return;
      }

      // Holding an arrow while cutting keeps the 1s step (no acceleration).
      if (!_videoSeekAcceleration || cutPrecision) {
        _advanceFastSeek();
        return;
      }

      _fastSeekTicks++;

      // Scale tick by speed: slow=0 → climbs 2.5× slower, fast=2 → climbs 2.5× faster
      final double tickMultiplier = _videoSeekSpeed == 0
          ? 0.4
          : (_videoSeekSpeed == 2 ? 2.5 : 1.0);
      final int scaledTick = (tickMultiplier > 1.0
          ? (_fastSeekTicks * tickMultiplier).round()
          : (tickMultiplier < 1.0
                ? (_fastSeekTicks * tickMultiplier).ceil()
                : _fastSeekTicks));

      if (withCtrl) {
        // Ctrl+Arrow: aggressive (10 ticks = 1s real time)
        // 0-0.5s: 30s, 0.5-1.5s: 60s, 1.5-3s: 2m
        // 3-5s: 5m, 5-7s: 10m, 7s+: 20m
        if (scaledTick > 70) {
          _fastSeekSeconds = 1200; // 20 minutes
        } else if (scaledTick > 50) {
          _fastSeekSeconds = 600; // 10 minutes
        } else if (scaledTick > 30) {
          _fastSeekSeconds = 300; // 5 minutes
        } else if (scaledTick > 15) {
          _fastSeekSeconds = 120; // 2 minutes
        } else if (scaledTick > 5) {
          _fastSeekSeconds = 60; // 1 minute
        } else {
          _fastSeekSeconds = 30;
        }
      } else {
        // Normal arrow: acceleration (10 ticks = 1s real time)
        // Start from the configured step, then accelerate as before.
        // 3-4s: 30s, 4-5.5s: 60s, 5.5-7s: 2m
        // 7-9s: 5m, 9s+: 10m
        if (scaledTick > 90) {
          _fastSeekSeconds = 600; // 10 minutes
        } else if (scaledTick > 70) {
          _fastSeekSeconds = 300; // 5 minutes
        } else if (scaledTick > 55) {
          _fastSeekSeconds = 120; // 2 minutes
        } else if (scaledTick > 40) {
          _fastSeekSeconds = 60;
        } else if (scaledTick > 30) {
          _fastSeekSeconds = 30;
        } else if (scaledTick > 20) {
          _fastSeekSeconds = 20;
        } else if (scaledTick > 10) {
          _fastSeekSeconds = 10;
        } else if (scaledTick > 3) {
          _fastSeekSeconds = 5;
        } else {
          _fastSeekSeconds = baseStep;
        }
        // A larger configured step must not slow down when acceleration starts.
        if (_fastSeekSeconds < baseStep) {
          _fastSeekSeconds = baseStep;
        }
      }

      _advanceFastSeek();

      // Update UI to show current speed
      if (mounted) setState(() {});
    });

    _showControlsWithTimer();
  }

  void _advanceFastSeek() {
    final player = _player;
    if (player == null) return;
    // media_kit position events lag behind the 100ms repeat timer. Accumulate from
    // the requested position so every tick actually advances the preview.
    final current = _seekDragPosition ?? player.state.position;
    final delta = Duration(
      seconds: _fastSeekingForward ? _fastSeekSeconds : -_fastSeekSeconds,
    );
    final maxMs = (player.state.duration.inMilliseconds - 1000).clamp(
      0,
      player.state.duration.inMilliseconds,
    );
    // A keyframe preview lands on the keyframe before its target. While the
    // step is shorter than a typical GOP that is the same keyframe each tick,
    // and the picture keeps snapping back. Long steps clear the GOP anyway.
    _seekDuringDrag(
      (current + delta).inMilliseconds.clamp(0, maxMs).toDouble(),
      exact: _fastSeekSeconds < 30,
    );
  }

  void _stopFastSeeking() {
    _fastSeekTimer?.cancel();
    _fastSeekTimer = null;

    if (_isFastSeeking) {
      unawaited(_finishSeekDrag());
      setState(() {
        _isFastSeeking = false;
        _fastSeekSeconds = 5;
        _fastSeekTicks = 0;
      });
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    _keyboardFocusNode.requestFocus();
    if (event.kind == PointerDeviceKind.mouse &&
        (event.buttons & kMiddleMouseButton) != 0) {
      _toggleVideoWheelAction();
    }
  }

  // Mouse wheel over the player adjusts volume or seeks, per
  // [_videoWheelAction]. Registering with the resolver lets nested
  // scrollables (e.g. playlist) keep their own scroll and stops ancestors
  // from scrolling the page.
  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    if (_videoWheelAction == VideoWheelAction.volume && !widget.allowMuting) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      // Wheel up = zoom in (narrower FOV) / louder / forward.
      final up = dy < 0;
      if (_vrView.isSpherical) {
        final next = _vrView.copyWith(
          fovDeg: _vrView.fovDeg + (up ? -5.0 : 5.0),
        );
        _setVrView(next);
        _flashOsd(
          icon: PhosphorIconsLight.goggles,
          label: 'FOV ${next.fovDeg.round()}°',
          progress:
              (next.fovDeg - VrViewState.minFovDeg) /
              (VrViewState.maxFovDeg - VrViewState.minFovDeg),
        );
        return;
      }
      switch (_videoWheelAction) {
        case VideoWheelAction.volume:
          if (up) {
            _increaseVolume(fromWheel: true);
          } else {
            _decreaseVolume(fromWheel: true);
          }
          _showControlsWithTimer();
        case VideoWheelAction.seek:
          _wheelSeek(forward: up);
      }
    });
  }

  Future<void> _toggleVideoWheelAction() async {
    final next = _videoWheelAction == VideoWheelAction.volume
        ? VideoWheelAction.seek
        : VideoWheelAction.volume;
    setState(() => _videoWheelAction = next);
    final l10n = AppLocalizations.of(context)!;
    _flashOsd(
      icon: PhosphorIconsLight.mouseScroll,
      label: l10n.videoWheelModeSwitched(
        next == VideoWheelAction.volume
            ? l10n.videoWheelVolume
            : l10n.videoWheelSeek,
      ),
      hint: _wheelSwitchHint(),
    );
    try {
      await UserPreferences.instance.setVideoWheelAction(next);
    } catch (_) {
      // Best-effort.
    }
  }

  // Wheel notches accumulate into one seek drag (same path as holding
  // an arrow key) and land on the exact frame shortly after the last notch.
  void _wheelSeek({required bool forward}) {
    final player = _player;
    if (player == null || _isFastSeeking) return;
    final duration = player.state.duration;
    if (duration <= Duration.zero) return;

    if (_wheelSeekCommitTimer == null) {
      // A previous burst that is still landing holds its target here; the
      // reported position lags behind it.
      final origin = _seekDragPosition ?? player.state.position;
      _startSeekDrag();
      _wheelSeekOrigin = origin;
      _seekDragPosition = origin;
    }

    final current = _seekDragPosition ?? player.state.position;
    final delta = Duration(
      seconds: forward ? _wheelSeekStepSeconds : -_wheelSeekStepSeconds,
    );
    final maxMs = (duration.inMilliseconds - 1000).clamp(
      0,
      duration.inMilliseconds,
    );
    final targetMs = (current + delta).inMilliseconds.clamp(0, maxMs);
    _seekDuringDrag(targetMs.toDouble());

    final offset = Duration(milliseconds: targetMs) - _wheelSeekOrigin;
    _flashOsd(
      icon: offset.isNegative
          ? PhosphorIconsLight.rewind
          : PhosphorIconsLight.fastForward,
      label: _formatSeekOffset(offset),
      progress: targetMs / duration.inMilliseconds,
      hint: _wheelSwitchHint(),
    );

    _wheelSeekCommitTimer?.cancel();
    _wheelSeekCommitTimer = Timer(const Duration(milliseconds: 400), () {
      _wheelSeekCommitTimer = null;
      if (!mounted) return;
      _finishSeekDrag();
      _showControlsWithTimer();
    });
  }

  String _formatSeekOffset(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final seconds = offset.inSeconds.abs();
    if (seconds < 60) return '$sign${seconds}s';
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$sign${seconds ~/ 60}:$rest';
  }

  void _increaseVolume({bool fromWheel = false}) async {
    final current = (_player?.state.volume ?? _savedVolume);
    await _setVolumeFromUser((current + 5).clamp(0.0, 100.0));
    if (!mounted) return;
    _flashVolumeOsd(hint: fromWheel ? _wheelSwitchHint() : null);
  }

  void _decreaseVolume({bool fromWheel = false}) async {
    final current = (_player?.state.volume ?? _savedVolume);
    await _setVolumeFromUser((current - 5).clamp(0.0, 100.0));
    if (!mounted) return;
    _flashVolumeOsd(hint: fromWheel ? _wheelSwitchHint() : null);
  }

  void _toggleMute() async {
    await _toggleMuteFromUser();
    _flashVolumeOsd();
  }

  // Custom Controls
  Widget _buildCustomControls() {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (isDesktop) {
      return _buildDesktopControls();
    }
    // Mobile-specific redesigned controls
    return _buildMobileControls();
  }

  // New: Mobile-focused overlay controls with cleaner layout & working bindings
  Widget _buildMobileControls() {
    return Stack(
      children: [
        // Top gradient
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(
            ignoring: true,
            child: Container(
              height: 140,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.6),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),

        // Center play/pause
        if (_showControls) Center(child: _buildPlayPauseButton()),

        // Bottom controls
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.75),
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    // Current time
                    StreamBuilder<Duration>(
                      stream: _player!.stream.position,
                      builder: (context, snap) {
                        final pos = _seekDisplayPosition(
                          snap.data ?? Duration.zero,
                        );
                        return Text(
                          VideoPlayerUtils.formatDuration(pos),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        );
                      },
                    ),

                    const SizedBox(width: 8),

                    // Slider expanded
                    Expanded(child: _buildMobileSeekSlider()),

                    const SizedBox(width: 8),

                    // Duration
                    Text(
                      VideoPlayerUtils.formatDuration(_player!.state.duration),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    if (_aiSubtitlesAvailable)
                      Builder(
                        builder: (inner) {
                          final session = LocalSubtitleScope.of(inner);
                          return IconButton(
                            key: const ValueKey('mobile-ai-subtitles'),
                            icon: const Icon(PhosphorIconsLight.subtitles),
                            color: session?.preferences.enabled == true
                                ? Colors.lightBlueAccent
                                : Colors.white,
                            tooltip: context.tr.aiSubtitles,
                            onPressed: () =>
                                showMobileSubtitles(context, session: session),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                MobileVideoControlBar(
                  playback: [
                    VideoPlayerControlButton(
                      icon: PhosphorIconsLight.skipBack,
                      onPressed: () => _seekBackward(10),
                      tooltip: context.tr.vpRewind10,
                    ),
                    _buildPlayPauseButton(),
                    VideoPlayerControlButton(
                      icon: PhosphorIconsLight.skipForward,
                      onPressed: () => _seekForward(10),
                      tooltip: context.tr.vpForward10,
                    ),
                  ],
                  actions: [
                    if (_hasPlaylist) _buildPlaylistButton(),
                    if (widget.allowMuting) _buildVolumeButtonOnly(),
                    Builder(
                      builder: (inner) =>
                          _buildAdvancedControlsMenu(mobileContext: inner),
                    ),
                    if (widget.allowFullScreen)
                      VideoPlayerControlButton(
                        icon: _isFullScreen
                            ? PhosphorIconsLight.cornersIn
                            : PhosphorIconsLight.cornersOut,
                        onPressed: _toggleFullScreen,
                        enabled: true,
                        tooltip: _isFullScreen
                            ? 'Exit fullscreen'
                            : 'Enter fullscreen',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Slider used by mobile controls with support for media_kit
  Widget _buildMobileSeekSlider() {
    {
      return _withSeekHoverPreview(
        StreamBuilder<Duration>(
          stream: _player!.stream.position,
          builder: (context, snapshot) {
            final position = snapshot.data ?? Duration.zero;
            final duration = _player!.state.duration;
            final maxMs = duration.inMilliseconds <= 0
                ? 1
                : duration.inMilliseconds;
            final value = _seekSliderValue(position, maxMs);
            return VideoPlayerSeekSlider(
              value: value,
              min: 0,
              max: maxMs.toDouble(),
              onChangeStart: _startSeekDrag,
              onChanged: _seekDuringDrag,
              onChangeEnd: _finishSeekDrag,
            );
          },
        ),
      );
    }
  }

  Widget _withSeekHoverPreview(Widget seekSlider) {
    final state = _player!.state;
    final width = state.width ?? 0;
    final height = state.height ?? 0;
    final hasVideo = width > 0 && height > 0;
    return VideoSeekHoverPreview(
      duration: state.duration,
      frames: hasVideo ? _seekHoverFramesForSource() : null,
      videoAspectRatio: hasVideo ? width / height : null,
      onHoverChanged: _setSeekBarHovered,
      child: seekSlider,
    );
  }

  VideoSeekPreviewController? _seekHoverFramesForSource() {
    // A progressive fileStream cannot be opened by a second decoder.
    final source = widget.file?.path ?? widget.streamingUrl ?? widget.smbMrl;
    if (source == null) return null;
    final state = _player?.state;
    final width = state?.width ?? 0;
    final height = state?.height ?? 0;
    return _seekHoverFrames ??= VideoSeekPreviewController(
      source: source,
      enableHardwareAcceleration: _hardwareAcceleration,
      videoAspectRatio: width > 0 && height > 0 ? width / height : null,
    );
  }

  void _setSeekBarHovered(bool hovered) {
    if (!mounted || _isHoveringSeekBar == hovered) return;
    _isHoveringSeekBar = hovered;
    // Keep the bar on screen while the user reads a thumbnail.
    if (hovered) {
      _hideControlsTimer?.cancel();
    } else {
      _startHideControlsTimer();
    }
  }

  // Mobile-only compact volume toggle button (no inline slider)
  Widget _buildVolumeButtonOnly() {
    if (_player != null) {
      return StreamBuilder<double>(
        stream: _player!.stream.volume,
        initialData: _savedVolume,
        builder: (context, snapshot) {
          final volume = snapshot.data ?? _savedVolume;
          final isMuted = volume <= 0.1;
          return VideoPlayerControlButton(
            icon: isMuted
                ? PhosphorIconsLight.speakerSlash
                : volume < 50
                ? PhosphorIconsLight.speakerLow
                : PhosphorIconsLight.speakerHigh,
            onPressed: _toggleMute,
            enabled: true,
            tooltip: isMuted ? 'Unmute' : 'Mute',
          );
        },
      );
    } else {
      return const SizedBox.shrink();
    }
  }

  bool get _canLosslessCut =>
      (Platform.isWindows || Platform.isMacOS || Platform.isLinux) &&
      widget.file != null &&
      widget.fileType == FileCategory.video;

  void _toggleLosslessCut() {
    setState(() {
      _cutMode = !_cutMode;
      _showControls = true;
    });
    _startHideControlsTimer();
    widget.onControlVisibilityChanged?.call(true);
  }

  Widget _buildCutButton() => VideoPlayerControlButton(
    icon: PhosphorIconsLight.scissors,
    tooltip: context.tr.cutTitle,
    enabled: (_player?.state.duration ?? Duration.zero) > Duration.zero,
    onPressed: _toggleLosslessCut,
  );

  Widget _buildDesktopSeekControl() => _withSeekHoverPreview(
    Semantics(
      container: true,
      child: StreamBuilder<Duration>(
        stream: _player!.stream.position,
        builder: (context, snapshot) {
          final position = snapshot.data ?? Duration.zero;
          final duration = _player!.state.duration;
          final maxMs = duration.inMilliseconds <= 0
              ? 1
              : duration.inMilliseconds;
          final subtitles = LocalSubtitleScope.of(context);
          final subtitleProgress = subtitles?.preferences.enabled == true
              ? subtitles!.progress
              : null;
          return Semantics(
            container: true,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                trackShape: subtitleProgress == null
                    ? null
                    : SubtitleSeekTrackShape(subtitleProgress),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: CbSlider(
                value: _seekSliderValue(position, maxMs),
                min: 0,
                max: maxMs.toDouble(),
                activeColor: Colors.white,
                inactiveColor: Colors.white24,
                onChangeStart: (_) => _startSeekDrag(),
                onChanged: _seekDuringDrag,
                onChangeEnd: (value) =>
                    _finishSeekDrag(Duration(milliseconds: value.toInt())),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _buildDesktopControls() => LayoutBuilder(
    builder: (context, constraints) => Stack(
      children: [
        if (_cutMode && _canLosslessCut)
          Positioned(
            left: 12,
            right: 12,
            bottom: 64,
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: VideoCutPanel.constraintsFor(constraints.biggest),
                child: VideoCutPanel(
                  key: _cutPanelKey,
                  source: widget.file!.path,
                  duration: _player!.state.duration,
                  position: () => _seekDragPosition ?? _player!.state.position,
                  onSeek: (position) => _player?.seek(position),
                  onRangeSeekStart: _startSeekDrag,
                  onRangeSeek: (position) =>
                      _seekDuringDrag(position.inMilliseconds.toDouble()),
                  onRangeSeekEnd: (position) => _finishSeekDrag(position),
                  onClose: _toggleLosslessCut,
                ),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0xB3000000)],
              ),
            ),
            child: VideoPlayerDesktopToolbar(
              playPause: _buildPlayPauseButton(),
              seekControl: _buildDesktopSeekControl(),
              position: StreamBuilder<Duration>(
                stream: _player!.stream.position,
                builder: (context, snapshot) => Text(
                  VideoPlayerUtils.formatDuration(
                    _seekDisplayPosition(snapshot.data ?? Duration.zero),
                  ),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              duration: Text(
                VideoPlayerUtils.formatDuration(_player!.state.duration),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              cut: _canLosslessCut ? _buildCutButton() : null,
              playlist: _hasPlaylist ? _buildPlaylistButton() : null,
              volume: widget.allowMuting ? _buildVolumeControl() : null,
              subtitles: widget.fileType == FileCategory.video
                  ? LocalSubtitleControls(onSettings: _showAiSubtitleDialog)
                  : null,
              menu: _buildAdvancedControlsMenu(),
              fullscreen: widget.allowFullScreen
                  ? VideoPlayerControlButton(
                      icon: _isFullScreen
                          ? PhosphorIconsLight.cornersIn
                          : PhosphorIconsLight.cornersOut,
                      onPressed: _toggleFullScreen,
                      tooltip: _isFullScreen
                          ? context.tr.vpExitFullscreen
                          : context.tr.vpEnterFullscreen,
                    )
                  : null,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildPlayPauseButton() {
    if (_player != null) {
      return StreamBuilder<bool>(
        stream: _player!.stream.playing,
        initialData: _isPlaying,
        builder: (context, snapshot) {
          final isPlaying = snapshot.data ?? _player!.state.playing;
          return VideoPlayerControlButton(
            icon: isPlaying
                ? PhosphorIconsLight.pause
                : PhosphorIconsLight.play,
            onPressed: _togglePlayPause,
            size: 40,
            padding: 10,
            enabled: true,
          );
        },
      );
    } else {
      return const VideoPlayerControlButton(
        icon: PhosphorIconsLight.play,
        onPressed: null,
        size: 40,
        padding: 10,
        enabled: false,
      );
    }
  }

  Widget _buildVolumeControl() {
    final volume = _currentEffectiveVolume0to100();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_player != null)
          VideoPlayerControlButton(
            icon: _isMuted
                ? PhosphorIconsLight.speakerSlash
                : volume < 50
                ? PhosphorIconsLight.speakerLow
                : PhosphorIconsLight.speakerHigh,
            onPressed: _toggleMute,
            tooltip: _isMuted ? 'Unmute' : 'Mute',
          )
        else
          const SizedBox.shrink(),
        if (!_isFullScreen ||
            (Platform.isWindows || Platform.isLinux || Platform.isMacOS))
          SizedBox(
            width: 80,
            child: VideoPlayerVolumeSlider(
              value: volume,
              onChanged: (v) => _setVolumeFromUser(v),
            ),
          ),
      ],
    );
  }

  void _showAudioTrackDialog() {
    final player = _player;
    if (player == null) return;
    RouteUtils.showAcrylicDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr.vpAudioTracks),
        content: SizedBox(
          width: 420,
          height: (player.state.tracks.audio.length * 56.0).clamp(112.0, 360.0),
          child: StreamBuilder(
            stream: player.stream.track,
            builder: (context, snapshot) => AudioTrackChoices(
              tracks: player.state.tracks.audio,
              selected: player.state.track.audio.id,
              onSelect: player.controller.setAudioTrack,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.tr.close),
          ),
        ],
      ),
    );
  }

  Future<void> _showAiSubtitleDialog() async {
    final services = await SubtitleServices.load();
    if (!mounted) return;
    await RouteUtils.showAcrylicDialog(
      context: context,
      builder: (_) => SubtitleSettingsDialog(
        models: services.models,
        downloads: services.downloads,
        preferences: services.preferences,
        onManageModels: (context) =>
            showLocalModelManagerDialog(context, subtitleOnly: true),
      ),
    );
  }

  Future<void> _takeScreenshot() async {
    final localizations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    // Track if video was playing before we pause it for screenshot
    final wasPlaying = _player?.state.playing ?? false;

    try {
      Uint8List? screenshotBytes;
      String? screenshotPath;

      debugPrint('========== SCREENSHOT CAPTURE DEBUG ==========');

      debugPrint('_player: ${_player != null}');
      debugPrint('_videoController: ${_videoController != null}');

      // Pause video momentarily to stabilize frame and ensure proper rendering
      if (wasPlaying) {
        debugPrint('Pausing video to stabilize frame for screenshot...');
        if (_player != null) {
          await _player!.pause();
        }
        // Wait for pause to take effect and frame to render
        await Future.delayed(const Duration(milliseconds: 100));
      }

      // Try to capture screenshot based on active player
      // If still null, try media_kit API screenshot
      if (_player != null && _videoController != null) {
        debugPrint('Attempting media_kit screenshot...');
        try {
          screenshotBytes = await _player!.screenshot();
          if (screenshotBytes != null) {
            debugPrint(
              'media_kit screenshot successful: ${screenshotBytes.length} bytes',
            );
          } else {
            debugPrint('media_kit screenshot returned null');
          }
        } catch (e) {
          debugPrint('media_kit screenshot failed: $e');
        }
      }

      // Final fallback: RepaintBoundary (any platform)
      if (screenshotBytes == null) {
        try {
          final boundary =
              _screenshotKey.currentContext?.findRenderObject()
                  as RenderRepaintBoundary?;
          debugPrint('RepaintBoundary fallback available: ${boundary != null}');
          if (boundary != null) {
            // Ensure the latest frame is painted before capturing
            await Future.delayed(const Duration(milliseconds: 16));
            if (mounted) {
              final pixelRatio = MediaQuery.of(context).devicePixelRatio;
              final image = await boundary.toImage(
                pixelRatio: pixelRatio.clamp(1.0, 3.0),
              );
              final byteData = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (byteData != null) {
                screenshotBytes = byteData.buffer.asUint8List();
                debugPrint(
                  'RepaintBoundary screenshot successful: ${screenshotBytes.length} bytes',
                );
              }
            }
          }
        } catch (e) {
          debugPrint('RepaintBoundary screenshot fallback failed: $e');
        }
      }

      // Validate screenshot can be decoded; if not, try re-encoding to PNG
      if (screenshotBytes != null) {
        bool canDecode = true;
        try {
          // Validate by attempting to instantiate an image codec
          await ui.instantiateImageCodec(screenshotBytes);
        } catch (_) {
          canDecode = false;
        }
        if (!canDecode) {
          debugPrint(
            'Captured bytes not directly decodable; attempting PNG re-encode...',
          );
          try {
            // Re-encode on a Rust thread when package:cb_native is built.
            var reencoded = (await NativeImage.thumbnail(
              bytes: screenshotBytes,
              width: 0xFFFF,
              height: 0xFFFF,
              fit: NativeThumbnailFit.shrinkOnly,
              format: NativeImageFormat.png,
            ))?.bytes;
            if (reencoded == null) {
              final decoded = img.decodeImage(screenshotBytes);
              if (decoded != null) {
                reencoded = Uint8List.fromList(img.encodePng(decoded));
              }
            }
            if (reencoded != null) {
              screenshotBytes = reencoded;
              // Test again
              try {
                await ui.instantiateImageCodec(screenshotBytes);
                canDecode = true;
                debugPrint('PNG re-encode successful.');
              } catch (e) {
                debugPrint('PNG re-encode still not decodable: $e');
              }
            } else {
              debugPrint('image.decodeImage returned null; cannot re-encode.');
            }
          } catch (e) {
            debugPrint('Error during PNG re-encode: $e');
          }
        }
      }

      debugPrint(
        'Final screenshotBytes: ${screenshotBytes != null ? "${screenshotBytes.length} bytes" : "null"}',
      );
      debugPrint('========== END SCREENSHOT CAPTURE DEBUG ==========');

      // If we got screenshot bytes, save them
      if (screenshotBytes != null && screenshotBytes.isNotEmpty) {
        debugPrint(
          'Screenshot captured, size: ${screenshotBytes.length} bytes',
        );

        // Validate screenshot is not completely black/empty by checking file size
        // Completely black images are usually very small (~< 500 bytes)
        if (screenshotBytes.length < 500) {
          debugPrint(
            'Screenshot rejected: File too small (${screenshotBytes.length} bytes - likely black/empty image)',
          );
          if (mounted) {
            AppToast.error(context, localizations.screenshotFailed);
          }
          return;
        }

        if (Platform.isAndroid || Platform.isIOS) {
          // Save to user's Pictures folder on mobile devices
          try {
            final timestamp = DateTime.now()
                .toIso8601String()
                .replaceAll(':', '-')
                .replaceAll('.', '-');
            final fileName = 'screenshot_$timestamp.png';

            // Save to user's Pictures directory (visible in file manager)
            Directory screenshotsDir;

            if (Platform.isAndroid) {
              // On Android, get actual Pictures directory using path_provider
              // This gives us the standard Pictures folder that's accessible
              final directory = await getExternalStorageDirectory();
              if (directory == null) {
                throw Exception('Cannot access external storage');
              }
              // Navigate up from /Android/data/app-id to /sdcard
              final parts = directory.path.split('/');
              final sdcard = parts.take(parts.length - 3).join('/');
              screenshotsDir = Directory('$sdcard/Pictures/VideoScreenshots');
            } else {
              // iOS: Use Documents directory
              screenshotsDir = Directory(
                pathlib.join(
                  (await getApplicationDocumentsDirectory()).path,
                  'Screenshots',
                ),
              );
            }

            if (!await screenshotsDir.exists()) {
              await screenshotsDir.create(recursive: true);
            }

            final screenshotFile = File(
              pathlib.join(screenshotsDir.path, fileName),
            );
            debugPrint(
              '💾 Saving screenshot bytes: ${screenshotBytes.length} bytes to ${screenshotFile.path}',
            );
            await screenshotFile.writeAsBytes(screenshotBytes, flush: true);

            // Ensure file is fully written to disk
            await Future.delayed(const Duration(milliseconds: 200));

            // Verify file is readable
            final fileSize = await screenshotFile.length();
            debugPrint('✅ Screenshot file verified: $fileSize bytes on disk');
            screenshotPath = screenshotFile.path;
            debugPrint('📁 Screenshot path: $screenshotPath');

            // Also save to gallery with Gal package for easy access
            try {
              await Gal.putImage(
                screenshotFile.path,
                album: 'VideoScreenshots',
              );
              debugPrint('Screenshot also saved to gallery album');
            } catch (e) {
              debugPrint('Warning: Could not add to gallery: $e');
              // Continue anyway - file is already saved
            }
          } catch (e) {
            debugPrint('Failed to save screenshot: $e');
            throw Exception('Could not save screenshot: $e');
          }
        } else {
          // Desktop: Save to downloads directory
          try {
            final screenshotDir =
                await getDownloadsDirectory() ??
                await getApplicationDocumentsDirectory();
            final timestamp = DateTime.now()
                .toIso8601String()
                .replaceAll(':', '-')
                .replaceAll('.', '-');
            final fileName = 'screenshot_$timestamp.png';
            final file = File(pathlib.join(screenshotDir.path, fileName));

            await file.writeAsBytes(screenshotBytes);
            screenshotPath = file.path;
            debugPrint('Screenshot saved to: $screenshotPath');
          } catch (e) {
            debugPrint('Failed to write screenshot file: $e');
            throw Exception('Could not write screenshot file: $e');
          }
        }

        // Show success message with path
        if (mounted) {
          final filePath = screenshotPath; // Non-null local variable

          // Cleanup: Delete old black/small screenshot files that are < 1KB
          _cleanupOldBlackScreenshots();

          AppToast.show(
            context,
            '${localizations.screenshotSaved}\n$filePath',
            icon: PhosphorIconsLight.checkCircle,
            accentColor: theme.colorScheme.primary,
            duration: const Duration(seconds: 5),
            actionLabel: localizations.viewImage,
            onAction: () => _openScreenshotImage(filePath),
          );
        }
      } else {
        // Screenshot failed - show helpful message
        debugPrint('Screenshot capture failed - no bytes captured');
        if (mounted) {
          {
            AppToast.error(context, localizations.screenshotFailed);
          }
        }
      }
    } catch (e) {
      debugPrint('Error taking screenshot: $e');
      if (mounted) {
        AppToast.error(context, localizations.screenshotFailed);
      }
    } finally {
      // Resume video if it was playing before screenshot
      if (wasPlaying) {
        try {
          debugPrint('Resuming video playback after screenshot...');
          if (_player != null) {
            await _player!.play();
          }
          debugPrint('✅ Video resumed');
        } catch (e) {
          debugPrint('Failed to resume video: $e');
        }
      }
    }
  }

  /// Cleanup old black or empty screenshot files (< 1KB) from VideoScreenshots folder
  Future<void> _cleanupOldBlackScreenshots() async {
    try {
      Directory screenshotsDir;

      if (Platform.isAndroid) {
        final directory = await getExternalStorageDirectory();
        if (directory == null) {
          debugPrint('Cannot access external storage for cleanup');
          return;
        }
        // Navigate to actual Pictures folder
        final parts = directory.path.split('/');
        final sdcard = parts.take(parts.length - 3).join('/');
        screenshotsDir = Directory('$sdcard/Pictures/VideoScreenshots');
      } else {
        // iOS
        screenshotsDir = Directory(
          pathlib.join(
            (await getApplicationDocumentsDirectory()).path,
            'Screenshots',
          ),
        );
      }

      if (!await screenshotsDir.exists()) return;

      final files = screenshotsDir.listSync();
      int deletedCount = 0;

      for (final file in files) {
        if (file is File && file.path.endsWith('.png')) {
          try {
            final fileSize = await file.length();
            // Delete files < 1KB (likely black/empty captures)
            if (fileSize < 1024) {
              await file.delete();
              deletedCount++;
              debugPrint(
                '🗑️ Deleted black screenshot: ${file.path} ($fileSize bytes)',
              );
            }
          } catch (e) {
            debugPrint('Could not delete old screenshot: $e');
          }
        }
      }

      if (deletedCount > 0) {
        debugPrint('Cleaned up $deletedCount old black screenshot(s)');
      }
    } catch (e) {
      debugPrint('Error during screenshot cleanup: $e');
    }
  }

  Future<void> _openScreenshotImage(String filePath) async {
    final localizations = AppLocalizations.of(context)!;
    try {
      debugPrint('========== SCREENSHOT OPEN IMAGE DEBUG ==========');
      debugPrint('Attempting to open image in new tab: $filePath');

      // Validate existence
      final file = File(filePath);
      final exists = await file.exists();
      debugPrint('File exists: $exists');

      if (!exists) {
        if (mounted) {
          AppToast.error(
            context,
            localizations.screenshotFileNotFound,
            duration: const Duration(seconds: 3),
          );
        }
        return;
      }

      bool opened = false;

      // Mobile: open directly via Navigator and temporarily hide the video surface to avoid texture overlay
      if (Platform.isAndroid) {
        final wasPlaying = _player?.state.playing == true || false;
        try {
          await _suspendVideoForRoutePush();

          // Load image bytes before opening viewer
          debugPrint('📂 Loading screenshot from: $filePath');
          final imageFile = File(filePath);
          final exists = await imageFile.exists();
          debugPrint('   File exists: $exists');
          final imageBytes = await imageFile.readAsBytes();
          debugPrint('   ✅ Loaded ${imageBytes.length} bytes');
          // Verify bytes are valid image data (PNG signature: 89 50 4E 47)
          if (imageBytes.length > 4) {
            final isPng =
                imageBytes[0] == 0x89 &&
                imageBytes[1] == 0x50 &&
                imageBytes[2] == 0x4E &&
                imageBytes[3] == 0x47;
            debugPrint('   Is valid PNG: $isPng');
          }

          if (mounted) {
            await Navigator.of(context, rootNavigator: true).push(
              CbFullBleedPageRoute(
                builder: (_) =>
                    ImageViewerScreen(file: imageFile, imageBytes: imageBytes),
              ),
            );
          }
          return;
        } catch (e, stack) {
          debugPrint('Navigator push ImageViewerScreen failed (Android): $e');
          debugPrint('Stack trace: $stack');
        } finally {
          // Restore video after returning from ImageViewerScreen
          await _resumeVideoAfterRoutePop(resumePlaying: wasPlaying);
        }
      }

      if (Platform.isIOS) {
        final wasPlaying = _player?.state.playing == true || false;
        try {
          // Pause playback and hide video surface (prevents texture overlay above pushed route)
          await _pauseVideo();
          if (mounted) {
            setState(() {
              _suspendVideoSurface = true;
            });
          }

          // Load image bytes before opening viewer
          debugPrint('📂 Loading screenshot (iOS) from: $filePath');
          final imageFile = File(filePath);
          final exists = await imageFile.exists();
          debugPrint('   File exists: $exists');
          final imageBytes = await imageFile.readAsBytes();
          debugPrint('   ✅ Loaded ${imageBytes.length} bytes');
          // Verify bytes are valid image data
          if (imageBytes.length > 4) {
            final isPng =
                imageBytes[0] == 0x89 &&
                imageBytes[1] == 0x50 &&
                imageBytes[2] == 0x4E &&
                imageBytes[3] == 0x47;
            debugPrint('   Is valid PNG: $isPng');
          }

          // Ensure one frame renders without the video texture before pushing new route
          await Future.delayed(const Duration(milliseconds: 50));
          if (mounted) {
            await Navigator.of(context, rootNavigator: true).push(
              CbFullBleedPageRoute(
                builder: (_) =>
                    ImageViewerScreen(file: imageFile, imageBytes: imageBytes),
              ),
            );
          }
        } catch (e, stackTrace) {
          debugPrint('Navigator push ImageViewerScreen failed (mobile): $e');
          debugPrint('Stack trace: $stackTrace');
        } finally {
          if (mounted) {
            setState(() {
              _suspendVideoSurface = false;
            });
          }
          // Optionally resume playback
          try {
            if (wasPlaying) {
              if (_player != null) {
                await _player!.play();
              }
            }
          } catch (_) {}
        }
        return;
      }

      // Try to find TabManagerBloc in the widget tree
      try {
        if (mounted) {
          // Check if TabManagerBloc is available in the context
          BlocProvider.of<TabManagerBloc>(context, listen: false);
          // If we got here, TabManagerBloc is available
          final encoded = Uri.encodeComponent(filePath);
          final routePath = '#image?path=$encoded';

          TabNavigator.openTab(
            context,
            routePath,
            // Let SystemScreenRouter update tab title to the image file name
          );
          opened = true;
          debugPrint('SUCCESS: Opened image tab via TabManager: $routePath');
        }
      } catch (e, stackTrace) {
        debugPrint(
          'TabManager.openTab failed (TabManagerBloc not in context): $e',
        );
        debugPrint('Stack trace: $stackTrace');
        // Continue to fallback methods
      }

      debugPrint('After TabManager attempt, opened: $opened');

      if (!opened) {
        // Fallback: push in-app image viewer route
        debugPrint('Attempting fallback: Navigator push ImageViewerScreen');
        try {
          if (mounted) {
            await Navigator.of(context, rootNavigator: true).push(
              CbFullBleedPageRoute(
                builder: (_) => ImageViewerScreen(file: File(filePath)),
              ),
            );
            opened = true;
            debugPrint('SUCCESS: Opened image via Navigator push');
          }
        } catch (e, stackTrace) {
          debugPrint('Navigator push ImageViewerScreen failed: $e');
          debugPrint('Stack trace: $stackTrace');
        }
      }

      if (!opened) {
        // Last resort: open with system handler
        try {
          final result = await OpenFilex.open(filePath);
          debugPrint('OpenFilex result: ${result.type} - ${result.message}');
          // Check if the result indicates success
          opened = result.type.toString().contains('done');
        } catch (e) {
          debugPrint('OpenFilex failed: $e');
        }
      }

      if (!opened) {
        // Final fallback: try to launch file URI
        try {
          final uri = Uri.file(filePath);
          final can = await canLaunchUrl(uri);
          if (can) {
            await launchUrl(uri);
            opened = true;
          } else {
            throw 'Cannot launch file URI';
          }
        } catch (e) {
          debugPrint('Launch file URI failed: $e');
          if (mounted) {
            AppToast.error(
              context,
              localizations.screenshotCannotOpenTab,
              duration: const Duration(seconds: 3),
            );
          }
        }
      }

      debugPrint('========== END SCREENSHOT OPEN IMAGE DEBUG ==========');
    } catch (e, st) {
      debugPrint('========== SCREENSHOT OPEN IMAGE ERROR ==========');
      debugPrint('ERROR: $e');
      debugPrint(st.toString());
      debugPrint('========== END ERROR ==========');
      if (mounted) {
        AppToast.error(
          context,
          '${localizations.screenshotErrorOpeningFolder}: ${e.toString()}',
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  bool get _hasPlaylist =>
      widget.onPlaylistItemSelected != null &&
      (widget.playlist?.length ?? 0) > 1;

  Widget _buildPlaylistButton() {
    return VideoPlayerControlButton(
      icon: PhosphorIconsLight.playlist,
      onPressed: _showPlaylist,
      tooltip: AppLocalizations.of(context)!.videoPlaylist,
    );
  }

  Future<void> _showPlaylist() async {
    final items = widget.playlist;
    final onSelected = widget.onPlaylistItemSelected;
    if (items == null || onSelected == null) return;
    // Keep the controls up while the panel is open.
    _hideControlsTimer?.cancel();
    await showVideoPlaylistPanel(
      context: context,
      items: items,
      currentPath: widget.file?.path ?? '',
      onSelected: onSelected,
    );
    if (mounted) _startHideControlsTimer();
  }

  /// Advanced controls menu với popup menu để giảm số nút trên thanh điều khiển
  void _setPlayerMenuOpen(bool open) {
    if (!mounted) return;
    setState(() {
      _playerMenuOpen = open;
      _showControls = true;
    });
    if (open) {
      _hideControlsTimer?.cancel();
    } else {
      _startHideControlsTimer();
    }
    widget.onControlVisibilityChanged?.call(true);
  }

  Future<void> _showPlayerContextMenu(Offset position) async {
    if (_playerMenuOpen || !widget.showControls) return;
    final sourceWidget = widget;
    final sourcePlayer = _player;
    final menu = _buildAdvancedControlsMenu();
    _setPlayerMenuOpen(true);
    try {
      await menu.showAt(
        context,
        position,
        isCurrent: () =>
            mounted &&
            !_hasMediaSourceChanged(sourceWidget) &&
            identical(sourcePlayer, _player),
      );
    } finally {
      if (mounted) _setPlayerMenuOpen(false);
    }
  }

  void _openLosslessCut() {
    if (!_canLosslessCut ||
        (_player?.state.duration ?? Duration.zero) <= Duration.zero) {
      return;
    }
    if (!_cutMode) _toggleLosslessCut();
  }

  VideoPlayerAdvancedMenu _buildAdvancedControlsMenu({
    BuildContext? mobileContext,
  }) {
    final mobileSession = mobileContext == null
        ? null
        : LocalSubtitleScope.of(mobileContext);
    return VideoPlayerAdvancedMenu(
      onPlayPause: _togglePlayPause,
      onRewind: () => _seekBackward(10),
      onForward: () => _seekForward(10),
      onMute: widget.allowMuting ? _toggleMute : null,
      onFullscreen: widget.allowFullScreen ? _toggleFullScreen : null,
      onLosslessCut: _canLosslessCut ? _openLosslessCut : null,
      losslessCutEnabled:
          (_player?.state.duration ?? Duration.zero) > Duration.zero,
      isPlaying: _player?.state.playing ?? false,
      isMuted: _isMuted,
      isFullscreen: _isFullScreen,
      onMenuOpened: () => _setPlayerMenuOpen(true),
      onMenuClosed: () => _setPlayerMenuOpen(false),
      onScreenshot: _takeScreenshot,
      onAudioTracks: _showAudioTrackDialog,
      onSubtitles: !_aiSubtitlesAvailable
          ? _showSubtitleDialog
          : _mobileSubtitles
          ? () => showMobileSubtitles(context, session: mobileSession)
          : _showAiSubtitleDialog,
      onSpeed: _showPlaybackSpeedDialog,
      // Horizon OS has no phone-style picture-in-picture.
      onPip: QuestPlatform.isQuest ? null : _togglePictureInPicture,
      onFilters: _showVideoFiltersDialog,
      onVrMode: widget.fileType == FileCategory.video
          ? _showVrModeDialog
          : null,
      onSleepTimer: _showSleepTimerDialog,
      onSettings: _showSettingsDialog,
      hasSubtitles: _subtitleTracks.isNotEmpty || _aiSubtitlesAvailable,
      playbackSpeed: _playbackSpeed,
      isPictureInPicture: _isPictureInPicture,
      isVrModeActive: _vrView.isActive,
      sleepDuration: _sleepDuration,
    );
  }

  Future<void> _togglePictureInPicture() async {
    // Android: enter native Picture-in-Picture
    if (Platform.isAndroid) {
      try {
        const channel = MethodChannel('cb_file_manager/pip');

        // Determine aspect ratio from current video if possible
        int w = 16;
        int h = 9;
        try {
          if (_player != null) {
            final pw = _player!.state.width;
            final ph = _player!.state.height;
            if (pw != null && ph != null && pw > 0 && ph > 0) {
              w = pw;
              h = ph;
            }
          }
        } catch (_) {
          // Fallback to 16:9 if we can't get dimensions
          w = 16;
          h = 9;
        }

        // Pause Flutter-side playback to avoid double audio; native player will take over in PiP.
        try {
          if (_player != null && _player!.state.playing) {
            await _player!.pause();
          }
        } catch (_) {}
        // Set Android PiP state before entering PiP mode so UI hides overlays
        setState(() => _isAndroidPip = true);

        // Build source info for native PiP player
        String sourceTypeForPip = 'url';
        String sourceForPip = '';
        if (widget.file != null) {
          sourceTypeForPip = 'file';
          sourceForPip = widget.file!.path;
        } else if (widget.streamingUrl != null) {
          sourceTypeForPip = 'url';
          sourceForPip = widget.streamingUrl!;
        } else if (widget.smbMrl != null) {
          try {
            final uri = await SmbHttpProxyServer.instance.urlFor(
              widget.smbMrl!,
            );
            sourceTypeForPip = 'url';
            sourceForPip = uri.toString();
          } catch (_) {}
        }

        try {
          final result = await channel.invokeMethod('enterPip', {
            'width': w,
            'height': h,
            // Provide native with source so it can render independently of Flutter
            'sourceType': sourceTypeForPip,
            'source': sourceForPip,
            'positionMs': _player != null
                ? _player!.state.position.inMilliseconds
                : 0,
            'playing': true,
            'volume': _player != null
                ? (_player!.state.volume.clamp(0.0, 100.0) / 100.0)
                : (_savedVolume / 100.0),
          });

          if (result == true) {
            debugPrint('PiP entered successfully');
          } else {
            debugPrint('PiP entry failed');
            if (mounted) {
              setState(() => _isAndroidPip = false);
              final l10n = AppLocalizations.of(context)!;
              AppToast.error(context, l10n.pipAndroidEnableFailed);
            }
          }
        } catch (e) {
          debugPrint('PiP method call error: $e');
          if (mounted) {
            setState(() => _isAndroidPip = false);
            final l10n = AppLocalizations.of(context)!;
            AppToast.error(context, l10n.pipError(e.toString()));
          }
        }
      } catch (e) {
        debugPrint('PIP error: $e');
        if (mounted) {
          setState(() => _isAndroidPip = false);
          final l10n = AppLocalizations.of(context)!;
          AppToast.error(context, l10n.pipError(e.toString()));
        }
      }
      return;
    }

    // Desktop (Windows): prefer external window; fallback to overlay if needed
    if (Platform.isWindows) {
      // Read user preference: default to external PiP window
      bool preferExternal = true;
      try {
        final up = UserPreferences.instance;
        await up.init();
        preferExternal =
            await up.getVideoPlayerBool(
              'windows_pip_external',
              defaultValue: true,
            ) ??
            true;
      } catch (_) {}
      final positionMs = _player != null
          ? _player!.state.position.inMilliseconds
          : 0;
      final volume = _player != null
          ? (_player!.state.volume).clamp(0.0, 100.0)
          : _savedVolume;
      final playing = _player != null ? _player!.state.playing : false;

      String? sourceType;
      String? source;
      if (widget.streamingUrl != null && widget.streamingUrl!.isNotEmpty) {
        sourceType = 'url';
        source = widget.streamingUrl!;
      } else if (widget.file != null) {
        sourceType = 'file';
        source = widget.file!.path;
      } else if (widget.smbMrl != null) {
        sourceType = 'smb';
        source = widget.smbMrl!;
      }

      if (sourceType == null || source == null || source.isEmpty) {
        if (mounted) {
          final l10n = AppLocalizations.of(context)!;
          AppToast.warning(context, l10n.pipNoSource);
        }
        return;
      }

      if (preferExternal) {
        // Attempt external PiP window process first
        // Start IPC server for PiP -> main sync
        _startPipIpcServer().then((ipc) {
          final args = <String, dynamic>{
            'sourceType': sourceType,
            'source': source,
            'fileName': widget.fileName,
            'positionMs': positionMs,
            'volume': volume,
            'playing': playing,
          };
          if (ipc != null) {
            args['ipcPort'] = ipc['port'];
            args['ipcToken'] = ipc['token'];
          }

          final ok = PipWindowService.openDesktopPipWindow(args);
          ok.then((started) async {
            if (started) {
              // Pause current playback to avoid double audio
              try {
                if (_player != null && _player!.state.playing) {
                  await _player!.pause();
                }
              } catch (_) {}
              if (mounted) {
                setState(() => _isPictureInPicture = true);
                final l10n = AppLocalizations.of(context)!;
                AppToast.success(context, l10n.pipOpenedInSeparateWindow);
              }
            } else {
              // External failed: close IPC and fallback to overlay
              _closePipIpc();
              if (mounted) {
                _showWindowsOverlayPip(
                  context,
                  sourceType: sourceType!,
                  source: source!,
                  fileName: widget.fileName,
                  positionMs: positionMs,
                  volume: volume,
                  playing: playing,
                );
              }
            }
          });
        });
        return;
      }

      // Prefer overlay per user setting
      if (mounted) {
        _showWindowsOverlayPip(
          context,
          sourceType: sourceType,
          source: source,
          fileName: widget.fileName,
          positionMs: positionMs,
          volume: volume,
          playing: playing,
        );
      }
      return;
    }

    // Other platforms: not implemented yet
    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      AppToast.info(context, l10n.pipNotSupportedOnPlatform);
    }
  }

  Future<Map<String, dynamic>?> _startPipIpcServer() async {
    try {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _pipServer = server;
      _pipToken = _generateIpcToken();
      _pipServerSub = server.listen((client) {
        _pipClient = client;
        // Expect line-delimited UTF8 JSON
        _pipMsgSub = client
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              _handlePipMessage,
              onDone: () {
                _closePipIpc();
              },
              onError: (e) {
                _closePipIpc();
              },
            );
      });
      return {'port': server.port, 'token': _pipToken!};
    } catch (e) {
      debugPrint('Failed to start PiP IPC server: $e');
      _closePipIpc();
      return null;
    }
  }

  void _closePipIpc() {
    try {
      _pipMsgSub?.cancel();
      _pipServerSub?.cancel();
      _pipClient?.destroy();
      _pipServer?.close();
    } catch (_) {}
    _pipMsgSub = null;
    _pipServerSub = null;
    _pipClient = null;
    _pipServer = null;
    _pipToken = null;
    if (mounted) {
      setState(() {
        _isPictureInPicture = false;
      });
    }
  }

  void _handlePipMessage(String line) async {
    try {
      final data = jsonDecode(line);
      if (data is! Map) return;
      final token = data['token'];
      if (token != _pipToken) return; // ignore unknown
      final type = data['type'] as String?;
      if (type == 'closing') {
        final pos = (data['positionMs'] as num?)?.toInt() ?? 0;
        final vol = (data['volume'] as num?)?.toDouble();
        final playing = data['playing'] == true;
        // Apply state
        try {
          if (_player != null) {
            await _player!.seek(Duration(milliseconds: pos));
            if (vol != null) await _player!.setVolume(vol.clamp(0.0, 100.0));
            if (playing) {
              await _player!.play();
            } else {
              await _player!.pause();
            }
          }
        } catch (e) {
          debugPrint('Failed applying PiP state: $e');
        }
      }
      if (type == 'closing') {
        // Focus main window and cleanup IPC
        try {
          if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
            await windowManager.focus();
          }
        } catch (_) {}
        _closePipIpc();
      }
    } catch (e) {
      debugPrint('Invalid PiP IPC message: $e');
    }
  }

  String _generateIpcToken() {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final r = (ts ^ (ts << 7)) & 0x7FFFFFFF;
    return r.toRadixString(36) + ts.toRadixString(36);
  }

  @override
  void _setSleepTimer(Duration duration) {
    _cancelSleepTimer();
    setState(() {
      _sleepDuration = duration;
    });

    _sleepTimer = Timer(duration, () {
      if (mounted) {
        _pauseVideo();
        setState(() {
          _sleepDuration = null;
        });
      }
    });
  }

  @override
  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    setState(() {
      _sleepDuration = null;
    });
  }

  Future<void> _pauseVideo() async {
    if (_player != null) {
      await _player!.pause();
      setState(() {
        _isPlaying = false;
      });
    }
  }

  Duration _seekDisplayPosition(Duration playbackPosition) =>
      _seekDragPosition ?? playbackPosition;

  double _seekSliderValue(Duration playbackPosition, int maxMs) =>
      _seekDisplayPosition(
        playbackPosition,
      ).inMilliseconds.clamp(0, maxMs).toDouble();

  void _startSeekDrag() {
    // Playback is left running so the audio follows the seek instead of going
    // silent for the duration of the drag.
    _seekDragGeneration++;
    _seekingTimer?.cancel();
    _hideControlsTimer?.cancel();
    _seekPreviewTimer?.cancel();
    _seekPreviewTimer = null;
    _pendingSeekPreview = null;
    _exactPreviewTarget = null;
    _exactPreviewSeek = null;
    setState(() {
      _isSeeking = true;
      _seekDragPosition = null;
    });
  }

  /// [exact] previews land on the target frame. Keyframe previews are cheaper,
  /// and on 4K/8K streams avoid decoding dozens of giant frames per drag tick;
  /// releasing the slider still lands on the exact target in [_finishSeekDrag].
  void _seekDuringDrag(double value, {bool? exact}) {
    final target = Duration(milliseconds: value.toInt());
    setState(() => _seekDragPosition = target);

    _pendingSeekPreview = target;
    _pendingSeekPreviewExact = exact ?? !(_player?.isLargeVideo ?? false);
    if (_seekPreviewTimer == null) _flushSeekPreview();
  }

  void _flushSeekPreview() {
    final target = _pendingSeekPreview;
    _pendingSeekPreview = null;
    final player = _player;
    if (target == null || player == null) return;
    // Slider and wheel previews are exact; 4K stays responsive because it is
    // decoded on the GPU (PlaybackVideoConfiguration.gpuDecodeLargeVideos).
    final exact = _pendingSeekPreviewExact;
    final seek = player.seek(target, exact: exact);
    unawaited(seek);
    _exactPreviewTarget = exact ? target : null;
    _exactPreviewSeek = exact ? seek : null;

    // Seeks stay throttled because a playing input needs time to reacquire its
    // clock between seeks, or the decoder strands in "no reference clock".
    // Always keep the newest pointer position, including when the user holds
    // the thumb still.
    _seekPreviewTimer = Timer(const Duration(milliseconds: 150), () {
      _seekPreviewTimer = null;
      if (mounted) _flushSeekPreview();
    });
  }

  /// Completes when the final seek has landed.
  Future<void> _finishSeekDrag([Duration? finalPosition]) {
    _seekPreviewTimer?.cancel();
    _seekPreviewTimer = null;
    final previewed = _pendingSeekPreview == null ? _exactPreviewSeek : null;
    final previewTarget = _exactPreviewTarget;
    _pendingSeekPreview = null;
    _exactPreviewTarget = null;
    _exactPreviewSeek = null;
    final target = finalPosition ?? _seekDragPosition;
    final player = _player;
    // Seeking again to the frame on screen re-decodes it: a visible stall.
    final landed = target == null || player == null
        ? Future<void>.value()
        : previewed != null && target == previewTarget
        ? previewed
        : player.seek(target);

    // Hold the slider on the target until the seek has landed. Position events
    // still report the old time before that, and releasing the slider to them
    // makes it jump back before it moves forward.
    _seekingTimer?.cancel();
    _seekingTimer = null;
    final generation = _seekDragGeneration;
    unawaited(
      Future.wait<void>([
        landed.timeout(const Duration(seconds: 3)).catchError((Object _) {}),
        Future<void>.delayed(const Duration(milliseconds: 200)),
      ]).then((_) {
        if (!mounted || generation != _seekDragGeneration) return;
        setState(() {
          _isSeeking = false;
          _seekDragPosition = null;
        });
        _startHideControlsTimer();
      }),
    );
    return landed;
  }

  /// Starts the seeking state to prevent UI flickering during seek operations.
  void _startSeeking() {
    if (!_isSeeking) {
      setState(() {
        _isSeeking = true;
      });
    }

    // Cancel existing timer
    _seekingTimer?.cancel();

    // Set timer to end seeking state after a brief delay
    _seekingTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          _isSeeking = false;
        });
      }
    });
  }

  // Keep the native view mounted while an image route covers the player.
  Future<void> _suspendVideoForRoutePush() async {
    await _pauseVideo();
    if (mounted) setState(() => _suspendVideoSurface = true);
  }

  Future<void> _resumeVideoAfterRoutePop({bool resumePlaying = false}) async {
    if (mounted) setState(() => _suspendVideoSurface = false);
    if (resumePlaying) await _player?.play();
  }
}

class _SmbPlaybackSpeedBadge extends StatefulWidget {
  const _SmbPlaybackSpeedBadge({super.key, required this.player});

  final PlaybackPlayer player;

  @override
  State<_SmbPlaybackSpeedBadge> createState() => _SmbPlaybackSpeedBadgeState();
}

class _SmbPlaybackSpeedBadgeState extends State<_SmbPlaybackSpeedBadge> {
  late final _speed = widget.player.sampleSmbReadSpeed();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: StreamBuilder<int?>(
        stream: _speed,
        builder: (context, snapshot) {
          final speed = snapshot.data;
          final value = speed == null
              ? '—'
              : '${FormatUtils.formatFileSize(speed)}/s';
          return DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                '↓ $value',
                semanticsLabel: '${context.tr.vpStreamSpeed} $value',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontFeatures: [ui.FontFeature.tabularFigures()],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
