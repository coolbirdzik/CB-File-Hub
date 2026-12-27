import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../services/media/local_subtitle_session.dart';
import '../../../../services/media/mobile_subtitle_worker.dart';
import '../../../../services/media/mobile_translation_packs.dart';
import '../../../../services/media/media_kit_playback.dart';
import '../../../../services/media/subtitle_services.dart';
import '../../../../services/quest/link_vr_subtitles.dart';
import 'subtitle_srt_export.dart';
import 'subtitle_status_overlay.dart';

/// Shared outer layer for local-file and network player layouts. Keeping the
/// session here prevents a surface-specific layout from skipping AI subtitles.
class LocalSubtitleLayer extends StatelessWidget {
  final PlaybackPlayer? player;
  final bool controlsVisible;
  final bool continuous;
  final Widget child;

  const LocalSubtitleLayer({
    super.key,
    required this.player,
    required this.controlsVisible,
    this.continuous = true,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final playback = player;
    if (playback == null) return child;
    return LocalSubtitleOverlay(
      key: ObjectKey(playback),
      player: playback,
      controlsVisible: controlsVisible,
      continuous: continuous,
      child: child,
    );
  }
}

class LocalSubtitleOverlay extends StatefulWidget {
  final PlaybackPlayer player;
  final bool controlsVisible;

  /// See [LocalSubtitleSession.continuous].
  final bool continuous;
  final Widget child;
  const LocalSubtitleOverlay({
    super.key,
    required this.player,
    required this.controlsVisible,
    this.continuous = true,
    required this.child,
  });
  @override
  State<LocalSubtitleOverlay> createState() => _LocalSubtitleOverlayState();
}

class _LocalSubtitleOverlayState extends State<LocalSubtitleOverlay> {
  LocalSubtitleSession? _session;
  final _snackBars =
      <ScaffoldFeatureController<SnackBar, SnackBarClosedReason>>[];
  @override
  void initState() {
    super.initState();
    LinkVrSubtitles.activeSource.addListener(_syncVr);
    _syncVr();
  }

  int _loadId = 0;
  bool get _inVr {
    final source = LinkVrSubtitles.activeSource.value;
    return source != null &&
        (source == widget.player.subtitleSource ||
            source == widget.player.subtitleCacheSource);
  }

  void _syncVr() {
    if (_inVr) {
      _loadId++;
      _session?.removeListener(_announceExports);
      _session?.dispose(keepModels: false);
      if (_session != null) setState(() => _session = null);
    } else if (_session == null) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final id = ++_loadId;
    final services = await SubtitleServices.load();
    if (!mounted || id != _loadId || _inVr) return;
    _session = LocalSubtitleSession(
      player: widget.player,
      preferences: services.preferences,
      models: services.models,
      cache: services.cache,
      wholeMedia: MobileSubtitleWorker.supported && widget.continuous,
      playbackModels: widget.continuous && !MobileSubtitleWorker.supported
          ? context.read<PlaybackSubtitleModels?>()
          : null,
      continuous: widget.continuous,
    )..addListener(_announceExports);
    setState(() {});
  }

  void _announceExports() {
    final session = _session;
    if (!mounted || session == null) return;
    _snackBars.addAll(announceSubtitleExports(context, session));
  }

  @override
  void dispose() {
    LinkVrSubtitles.activeSource.removeListener(_syncVr);
    _session?.removeListener(_announceExports);
    for (final snackBar in _snackBars) {
      try {
        snackBar.close();
      } catch (_) {
        // Already dismissed.
      }
    }
    _session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LocalSubtitleScope(
    session: _session,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: widget.child),
        Positioned.fill(
          child: Builder(
            builder: (context) {
              final session = LocalSubtitleScope.of(context);
              if (session == null || !session.preferences.enabled) {
                return const SizedBox.shrink();
              }
              final caption =
                  session.preferences.bilingual &&
                      session.original != session.text
                  ? '${session.original}\n${session.text}'.trim()
                  : session.text;
              final overlay = SubtitleCaptionOverlay(
                caption: caption,
                googleTranslation:
                    session.preferences.translationModel ==
                        MobileTranslationPacks.id &&
                    session.original != session.text,
                controlsVisible: widget.controlsVisible,
                progress: caption.isEmpty ? session.progress : null,
              );
              if (!MobileSubtitleWorker.supported || !widget.controlsVisible) {
                return overlay;
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 58),
                child: overlay,
              );
            },
          ),
        ),
      ],
    ),
  );
}

/// One owner for inference; only caption/seek/control consumers rebuild on updates.
class LocalSubtitleScope extends InheritedNotifier<LocalSubtitleSession> {
  const LocalSubtitleScope({
    super.key,
    required LocalSubtitleSession? session,
    required super.child,
  }) : super(notifier: session);
  static LocalSubtitleSession? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<LocalSubtitleScope>()
      ?.notifier;
}

class LocalSubtitleControls extends StatelessWidget {
  final VoidCallback onSettings;
  const LocalSubtitleControls({super.key, required this.onSettings});
  @override
  Widget build(BuildContext context) {
    final session = LocalSubtitleScope.of(context);
    return SubtitleControlButton(
      progress: session?.progress,
      liveProgress: session == null
          ? null
          : (changes: session, read: () => session.progress),
      displayDelayMs: session?.displayDelayMs,
      onEnabledChanged: session?.preferences.setEnabled,
      onSettings: onSettings,
      onRetry: session?.restart ?? onSettings,
      onExport: session == null
          ? null
          : () => exportSubtitleSrt(context, session),
      onRegenerate: session?.canRegenerate == true
          ? () async {
              try {
                await session!.regenerate();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.maybeOf(
                    context,
                  )?.showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            }
          : null,
    );
  }
}
