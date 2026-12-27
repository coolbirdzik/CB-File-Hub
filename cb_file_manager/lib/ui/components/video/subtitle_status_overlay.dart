import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/services/media/subtitle_progress.dart';
import 'package:cb_file_manager/services/media/subtitle_languages.dart';
import 'video_player/video_player_utils.dart';

String _subtitleWorkLabel(AppLocalizations l, SubtitleProgress progress) =>
    switch (progress.stage) {
      SubtitleWorkStage.unloadingModels => l.aiSubtitleUnloadingModels,
      SubtitleWorkStage.loadingSpeech => l.aiSubtitleLoadingSpeech,
      SubtitleWorkStage.loadingTranslation => l.aiSubtitleLoadingTranslation,
      SubtitleWorkStage.recognizing => l.aiSubtitleRecognizing,
      SubtitleWorkStage.translating => l.aiSubtitleTranslating,
      SubtitleWorkStage.readingCache => l.aiSubtitleCacheReading,
      SubtitleWorkStage.idle =>
        progress.phase == SubtitlePhase.loading
            ? l.aiSubtitleLoading
            : l.aiSubtitleProcessing,
    };

/// Displays the current caption or the wait message in the subtitle area.
class SubtitleCaptionOverlay extends StatelessWidget {
  final String caption;
  final bool googleTranslation;
  final bool controlsVisible;
  final SubtitleProgress? progress;
  const SubtitleCaptionOverlay({
    super.key,
    required this.caption,
    this.googleTranslation = false,
    required this.controlsVisible,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    var text = caption;
    final current = progress;
    if (text.isEmpty &&
        current != null &&
        current.busy &&
        (current.duration <= Duration.zero ||
            current.position < current.duration) &&
        !current.completed.any(
          (range) =>
              range.start <= current.position && current.position < range.end,
        )) {
      text = _subtitleWorkLabel(AppLocalizations.of(context)!, current);
    }
    if (text.isEmpty) return const SizedBox.shrink();
    final systemStatus = caption.isEmpty;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxHeight < 300 || constraints.maxWidth < 420;
          final bottom = controlsVisible
              ? (compact ? 60.0 : 68.0)
              : (compact ? 10.0 : 24.0);
          final attribution = googleTranslation && !systemStatus;
          if (constraints.maxHeight < bottom + (attribution ? 66 : 32)) {
            return const SizedBox.shrink();
          }
          return Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 8 : 24,
                0,
                compact ? 8 : 24,
                bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 900,
                  maxHeight: constraints.maxHeight - bottom - 8,
                ),
                child: systemStatus
                    ? _SubtitleSystemStatus(text: text, compact: compact)
                    : Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .78),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                text,
                                key: const ValueKey('ai-subtitle-caption'),
                                textAlign: TextAlign.center,
                                maxLines: compact ? 2 : 4,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: compact ? 16 : 22,
                                  height: 1.35,
                                ),
                              ),
                            ),
                            if (attribution)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Image.asset(
                                  'assets/images/google-translate-white.png',
                                  height: 16,
                                  semanticLabel: 'Powered by Google Translate',
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A transient system message must not look like spoken dialogue.
class _SubtitleSystemStatus extends StatelessWidget {
  final String text;
  final bool compact;

  const _SubtitleSystemStatus({required this.text, required this.compact});

  @override
  Widget build(BuildContext context) {
    // The video chrome is dark regardless of the surrounding app theme.
    final colors = CbColorTokens.of(
      Brightness.dark,
      context.cbColors.accent.base,
    );
    return CbSurface(
      key: const ValueKey('ai-subtitle-system-status'),
      radius: CbRadii.sm,
      color: colors.surfaceOverlay,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? CbSpacing.sm : CbSpacing.md,
        vertical: CbSpacing.xs,
      ),
      child: CbLoadingText(
        text: text,
        maxLines: 2,
        style: compact ? CbTypography.bodySm : CbTypography.body,
        baseColor: colors.textSecondary,
        highlightColor: colors.accent.text,
      ),
    );
  }
}

enum _SubtitleAction { settings, retry, regenerate, export }

/// A compact CC toggle next to a progress/settings button.
class SubtitleControlButton extends StatelessWidget {
  final SubtitleProgress? progress;
  // A popup lives in another route, outside the player inherited notifier.
  final ({Listenable changes, SubtitleProgress Function() read})? liveProgress;
  final ValueNotifier<int>? displayDelayMs;
  final ValueChanged<bool>? onEnabledChanged;
  final VoidCallback onSettings, onRetry;
  final VoidCallback? onRegenerate;

  /// Saves finished cues as an SRT file wherever the user chooses.
  final VoidCallback? onExport;
  const SubtitleControlButton({
    super.key,
    this.progress,
    this.liveProgress,
    this.displayDelayMs,
    required this.onEnabledChanged,
    required this.onSettings,
    required this.onRetry,
    this.onRegenerate,
    this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final current = progress;
    final enabled = current != null && current.phase != SubtitlePhase.off;
    Widget toggle(Color color) => Semantics(
      toggled: enabled,
      child: IconButton(
        key: const ValueKey('ai-subtitle-control'),
        tooltip: enabled ? l.aiSubtitles : l.aiSubtitleOff,
        onPressed: onEnabledChanged == null
            ? null
            : () => onEnabledChanged!(!enabled),
        icon: Icon(
          enabled ? Icons.closed_caption : Icons.closed_caption_outlined,
          color: color,
          size: 18,
        ),
        constraints: const BoxConstraints.tightFor(width: 28, height: 32),
        padding: EdgeInsets.zero,
      ),
    );
    Widget controls(Widget cc, Widget settings) =>
        Row(mainAxisSize: MainAxisSize.min, children: [cc, settings]);
    if (current == null || current.phase == SubtitlePhase.off) {
      return controls(
        toggle(Colors.white54),
        IconButton(
          key: const ValueKey('ai-subtitle-settings-control'),
          tooltip: '${l.aiSubtitles} · ${l.settings}',
          onPressed: onSettings,
          icon: const Icon(
            PhosphorIconsLight.gearSix,
            color: Colors.white70,
            size: 15,
          ),
          constraints: const BoxConstraints.tightFor(width: 26, height: 32),
          padding: EdgeInsets.zero,
        ),
      );
    }
    _StatusDetails details(SubtitleProgress progress) {
      String? percentage;
      final duration = progress.duration.inMicroseconds;
      if (duration > 0 &&
          (progress.busy || progress.phase == SubtitlePhase.ready)) {
        // Session and cache snapshots merge overlapping completed ranges.
        var completedMicros = 0;
        for (final range in progress.completed) {
          final start = range.start.inMicroseconds.clamp(0, duration);
          final end = range.end.inMicroseconds.clamp(0, duration);
          completedMicros += (end - start).toInt();
        }
        // A single percent can represent several minutes of a long movie.
        // Truncate so an incomplete export never appears to be finished.
        final tenths = completedMicros * 1000 ~/ duration;
        percentage = progress.reachedEnd
            ? '100%'
            : duration >= const Duration(minutes: 30).inMicroseconds
            ? '${tenths ~/ 10}.${tenths % 10}%'
            : '${tenths ~/ 10}%';
      }
      final failed = progress.phase == SubtitlePhase.failed;
      final warning =
          progress.phase == SubtitlePhase.missingModels || progress.lagging;
      final color = failed
          ? const Color(0xFFFF9696)
          : progress.busy || warning
          ? const Color(0xFFFFC36B)
          : const Color(0xFF61DEC9);
      final title = switch (progress.phase) {
        SubtitlePhase.off => l.aiSubtitleOff,
        SubtitlePhase.missingModels => l.aiSubtitleMissing,
        SubtitlePhase.failed => l.aiSubtitleFailed,
        SubtitlePhase.ready =>
          progress.cacheState == SubtitleCacheState.reused
              ? l.aiSubtitleCacheReused
              : progress.reachedEnd
              ? l.aiSubtitleComplete
              : l.aiSubtitleReady,
        SubtitlePhase.loading ||
        SubtitlePhase.processing => _subtitleWorkLabel(l, progress),
      };
      final model = progress.modelName;
      final source = progress.sourceLanguage;
      final target = progress.targetLanguage;
      final languages = source == null || target == null
          ? null
          : '${source == 'auto' ? l.aiSubtitleAuto : subtitleLanguageEnglishName(source)} → ${subtitleLanguageEnglishName(target)}';
      final cacheLabel = switch (progress.cacheState) {
        SubtitleCacheState.checking => l.aiSubtitleCacheReading,
        SubtitleCacheState.automatic => l.aiSubtitleCacheAutomatic,
        SubtitleCacheState.reused => l.aiSubtitleCacheReused,
        SubtitleCacheState.saved => l.aiSubtitleCacheSaved,
        SubtitleCacheState.failed => l.aiSubtitleCacheFailed,
        SubtitleCacheState.unavailable => l.aiSubtitleCacheUnavailable,
      };
      String time(Duration value) => VideoPlayerUtils.formatDuration(value);
      final processed = progress.processedUntil;
      final completedLabel = processed == null
          ? l.aiSubtitleNoProcessed
          : l.aiSubtitleProcessedUntil(
              time(processed),
              progress.duration > Duration.zero
                  ? time(progress.duration)
                  : '--:--',
            );
      final pending = progress.pending;
      final rangeLabel = pending == null
          ? null
          : l.aiSubtitleProcessingRange(time(pending.start), time(pending.end));
      final detail = [
        title,
        ?model,
        ?languages,
        completedLabel,
        ?rangeLabel,
        cacheLabel,
        if (progress.lagging) l.aiSubtitleLag,
        if (progress.error != null) progress.error!,
      ].join('\n');

      return _StatusDetails(
        progress: progress,
        displayDelayMs: displayDelayMs,
        title: title,
        percentage: percentage,
        color: color,
        failed: failed,
        model: model,
        languages: languages,
        cacheLabel: cacheLabel,
        // Kept as text: the timeline cannot show where processing stands
        // for a screen reader.
        semanticsDetail: detail,
        actions: [
          (
            _SubtitleAction.settings,
            PhosphorIconsLight.gearSix,
            l.aiSubtitles,
            'ai-subtitle-settings',
          ),
          if (failed)
            (
              _SubtitleAction.retry,
              PhosphorIconsLight.arrowClockwise,
              l.retry,
              'ai-subtitle-retry',
            ),
          if (onExport != null && progress.completed.isNotEmpty)
            (
              _SubtitleAction.export,
              PhosphorIconsLight.downloadSimple,
              l.aiSubtitleExportSrt,
              'ai-subtitle-export',
            ),
          if (onRegenerate != null)
            (
              _SubtitleAction.regenerate,
              PhosphorIconsLight.arrowsClockwise,
              l.aiSubtitleRegenerate,
              'ai-subtitle-regenerate',
            ),
        ],
      );
    }

    final status = details(current);
    final percentage = status.percentage,
        color = status.color,
        title = status.title;
    final live = liveProgress;
    final settings = PopupMenuButton<_SubtitleAction>(
      popUpAnimationStyle: CbPopoverTransition.menuStyleOf(context),
      key: const ValueKey('ai-subtitle-settings-control'),
      tooltip: '${l.aiSubtitles} · ${l.settings}\n${status.semanticsDetail}',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(maxWidth: 360),
      onSelected: (action) {
        switch (action) {
          case _SubtitleAction.settings:
            onSettings();
          case _SubtitleAction.retry:
            onRetry();
          case _SubtitleAction.regenerate:
            onRegenerate?.call();
          case _SubtitleAction.export:
            onExport?.call();
        }
      },
      itemBuilder: (context) => [
        _SubtitleStatusCard(
          height: displayDelayMs == null ? 160 : 200,
          child: live == null
              ? status
              : ListenableBuilder(
                  listenable: live.changes,
                  builder: (context, _) => details(live.read()),
                ),
        ),
      ],
      child: Semantics(
        button: true,
        label: '${l.aiSubtitles} · ${l.settings}: $title',
        value: percentage,
        child: SizedBox(
          height: 32,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(PhosphorIconsLight.gearSix, color: color, size: 14),
                if (percentage != null || current.busy) ...[
                  const SizedBox(width: 3),
                  ExcludeSemantics(
                    child: current.busy
                        ? CbLoadingText(
                            key: const ValueKey('ai-subtitle-busy'),
                            text: percentage ?? title,
                            compact: percentage == null,
                            style: CbTypography.labelXs,
                            highlightColor: color,
                          )
                        : Text(
                            percentage!,
                            style: CbTypography.labelXs.copyWith(color: color),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return controls(toggle(color), settings);
  }
}

typedef _CardAction = (_SubtitleAction, IconData, String label, String key);

/// The CC popover: status at a glance, details as icon rows, actions as icons.
/// A custom entry because a disabled [PopupMenuItem] cannot host buttons.
class _SubtitleStatusCard extends PopupMenuEntry<_SubtitleAction> {
  final Widget child;
  @override
  final double height;
  const _SubtitleStatusCard({required this.height, required this.child});
  @override
  bool represents(_SubtitleAction? value) => false;

  @override
  State<_SubtitleStatusCard> createState() => _SubtitleStatusCardState();
}

class _SubtitleStatusCardState extends State<_SubtitleStatusCard> {
  @override
  Widget build(BuildContext context) => widget.child;
}

class _StatusDetails extends StatelessWidget {
  final SubtitleProgress progress;
  final ValueNotifier<int>? displayDelayMs;
  final String title;
  final String? percentage, model, languages;
  final String cacheLabel, semanticsDetail;
  final Color color;
  final bool failed;
  final List<_CardAction> actions;

  const _StatusDetails({
    required this.progress,
    required this.displayDelayMs,
    required this.title,
    required this.percentage,
    required this.color,
    required this.failed,
    required this.model,
    required this.languages,
    required this.cacheLabel,
    required this.semanticsDetail,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final muted = CbTypography.bodySm.copyWith(color: colors.textSecondary);
    final cacheIcon = switch (progress.cacheState) {
      SubtitleCacheState.failed ||
      SubtitleCacheState.unavailable => PhosphorIconsLight.warning,
      SubtitleCacheState.saved ||
      SubtitleCacheState.reused => PhosphorIconsLight.checkCircle,
      _ => PhosphorIconsLight.database,
    };
    final error = progress.error;
    final pending = progress.pending;
    final delay = displayDelayMs;

    Widget info(IconData icon, String text, {Color? tint, int lines = 1}) =>
        Padding(
          padding: const EdgeInsets.only(top: CbSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: CbSizes.iconSm, color: tint ?? colors.icon),
              const SizedBox(width: CbSpacing.sm),
              Expanded(
                child: Text(
                  text,
                  maxLines: lines,
                  overflow: TextOverflow.ellipsis,
                  style: tint == null ? muted : muted.copyWith(color: tint),
                ),
              ),
            ],
          ),
        );

    return Semantics(
      container: true,
      label: semanticsDetail,
      child: Padding(
        key: const ValueKey('ai-subtitle-status'),
        padding: const EdgeInsets.fromLTRB(
          CbSpacing.md,
          CbSpacing.xs,
          CbSpacing.sm,
          0,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 240),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    Icon(
                      failed
                          ? PhosphorIconsLight.warningCircle
                          : PhosphorIconsLight.closedCaptioning,
                      size: CbSizes.iconMd,
                      color: color,
                    ),
                    const SizedBox(width: CbSpacing.sm),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CbTypography.label,
                      ),
                    ),
                    if (percentage != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: CbSpacing.xs,
                        ),
                        child: Text(
                          percentage!,
                          style: CbTypography.label.copyWith(color: color),
                        ),
                      ),
                  ],
                ),
              ),
              if (progress.duration > Duration.zero)
                Padding(
                  padding: const EdgeInsets.only(
                    top: CbSpacing.sm,
                    right: CbSpacing.xs,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.fill,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: SizedBox(
                      height: 4,
                      child: CustomPaint(
                        painter: SubtitleTimelinePainter(
                          progress,
                          showPosition: false,
                          showBackground: false,
                        ),
                      ),
                    ),
                  ),
                ),
              ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: CbSpacing.xs),
                    if (model != null)
                      info(PhosphorIconsLight.waveform, model!),
                    if (languages != null)
                      info(PhosphorIconsLight.translate, languages!),
                    if (pending != null)
                      info(
                        PhosphorIconsLight.clock,
                        l.aiSubtitleProcessingRange(
                          VideoPlayerUtils.formatDuration(pending.start),
                          VideoPlayerUtils.formatDuration(pending.end),
                        ),
                      ),
                    info(cacheIcon, cacheLabel),
                    if (progress.lagging)
                      info(
                        PhosphorIconsLight.hourglassMedium,
                        l.aiSubtitleLag,
                        tint: colors.status.warning,
                      ),
                    if (error != null)
                      info(
                        PhosphorIconsLight.warningCircle,
                        error,
                        tint: colors.status.danger,
                        lines: 3,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: CbSpacing.sm),
              if (delay != null)
                ValueListenableBuilder<int>(
                  valueListenable: delay,
                  builder: (context, ms, _) => Row(
                    children: [
                      Expanded(child: Text(l.aiSubtitleTiming, style: muted)),
                      CbButton.icon(
                        icon: PhosphorIconsLight.minus,
                        tooltip: l.aiSubtitleEarlier,
                        size: CbButtonSize.sm,
                        variant: CbButtonVariant.subtle,
                        onPressed: ms <= -5000
                            ? null
                            : () => delay.value -= 100,
                      ),
                      SizedBox(
                        width: 68,
                        child: Text(
                          '${ms > 0 ? '+' : ''}$ms ms',
                          textAlign: TextAlign.center,
                          style: CbTypography.label,
                        ),
                      ),
                      CbButton.icon(
                        icon: PhosphorIconsLight.plus,
                        tooltip: l.aiSubtitleLater,
                        size: CbButtonSize.sm,
                        variant: CbButtonVariant.subtle,
                        onPressed: ms >= 5000 ? null : () => delay.value += 100,
                      ),
                      CbButton.icon(
                        icon: PhosphorIconsLight.arrowCounterClockwise,
                        tooltip: l.aiSubtitleResetTiming,
                        size: CbButtonSize.sm,
                        variant: CbButtonVariant.subtle,
                        onPressed: ms == 0 ? null : () => delay.value = 0,
                      ),
                    ],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: CbSpacing.xs,
                children: [
                  for (final (action, icon, label, key) in actions)
                    CbButton.icon(
                      key: ValueKey(key),
                      icon: icon,
                      tooltip: label,
                      variant: CbButtonVariant.subtle,
                      onPressed: () => Navigator.of(context).pop(action),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tints only unplayed parts of the existing track with AI progress.
/// Slider hit testing, keyboard seeking and the playback thumb stay unchanged.
class SubtitleSeekTrackShape extends RoundedRectSliderTrackShape {
  final SubtitleProgress progress;
  const SubtitleSeekTrackShape(this.progress);
  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    if (progress.phase == SubtitlePhase.off || !isEnabled) return;
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (track.isEmpty) return;
    final ltr = textDirection == TextDirection.ltr;
    final thumbX = thumbCenter.dx.clamp(track.left, track.right);
    context.canvas.save();
    context.canvas.clipRRect(
      RRect.fromRectAndRadius(track, Radius.circular(track.height / 2)),
    );
    // Played media stays white. AI ranges only tint what lies ahead of the
    // playback thumb, on the same baseline and within the same track height.
    context.canvas.clipRect(
      Rect.fromLTRB(
        ltr ? thumbX : track.left,
        track.top,
        ltr ? track.right : thumbX,
        track.bottom,
      ),
    );
    context.canvas.translate(ltr ? track.left : track.right, track.top);
    if (!ltr) context.canvas.scale(-1, 1);
    SubtitleTimelinePainter(
      progress,
      showPosition: false,
      showBackground: false,
    ).paint(context.canvas, track.size);
    context.canvas.restore();
  }
}

/// Green only covers finished intervals. Seeking/skipping never paints an
/// unprocessed prefix as complete. Amber denotes the current unfinished chunk.
class SubtitleTimelinePainter extends CustomPainter {
  final SubtitleProgress progress;
  final bool showPosition, showBackground;
  SubtitleTimelinePainter(
    this.progress, {
    this.showPosition = true,
    this.showBackground = true,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final track = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(3),
    );
    canvas.save();
    canvas.clipRRect(track);
    if (showBackground) {
      canvas.drawRRect(track, Paint()..color = Colors.white24);
    }
    final duration = progress.duration.inMilliseconds;
    if (duration > 0) {
      double x(Duration value) =>
          (value.inMilliseconds / duration).clamp(0.0, 1.0) * size.width;
      void range(SubtitleTimeRange span, Color color) {
        final left = x(span.start), right = x(span.end);
        if (right > left) {
          canvas.drawRect(
            Rect.fromLTRB(left, 0, right, size.height),
            Paint()..color = color,
          );
        }
      }

      for (final span in progress.completed) {
        range(span, const Color(0xFF61DEC9));
      }
      final pending = progress.pending;
      if (progress.busy && pending != null) {
        range(pending, const Color(0x99FFC36B));
      }
      if (showPosition) {
        final cursor = x(progress.position);
        canvas.drawRect(
          Rect.fromLTWH(cursor - 1, 0, 2, size.height),
          Paint()..color = Colors.white,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SubtitleTimelinePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.showPosition != showPosition ||
      oldDelegate.showBackground != showBackground;
}
