import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../config/languages/app_localizations.dart';
import '../../../../design_system/cb_design_system.dart';
import '../../../../services/local_ai/model_placement.dart';
import '../local_subtitle_overlay.dart';
import '../../../../services/media/local_subtitle_session.dart';
import '../../../../services/media/media_kit_playback.dart';
import '../../../../services/system/self_process_sampler.dart';
import '../../../../services/system/system_resources.dart';

class VideoPerformanceSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const VideoPerformanceSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        labels.vpPerformanceOverlay,
        style: CbTypography.label.copyWith(color: context.cbColors.textPrimary),
      ),
      subtitle: Text(
        labels.vpPerformanceHint,
        style: CbTypography.caption.copyWith(
          color: context.cbColors.textSecondary,
        ),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Only mounted while enabled. Sampling and paints stay local to the toast.
class VideoPerformanceOverlay extends StatefulWidget {
  final PlaybackPlayer player;
  final SystemResourceSampler? sampler;

  const VideoPerformanceOverlay({
    super.key,
    required this.player,
    this.sampler,
  });

  @override
  State<VideoPerformanceOverlay> createState() =>
      _VideoPerformanceOverlayState();
}

class _VideoPerformanceOverlayState extends State<VideoPerformanceOverlay> {
  late final SystemResourceMonitor _monitor;
  late final Timer _timer;
  bool _reading = false;
  PlaybackFrameStats? _frames;
  SubtitleModelStatuses? _models;
  bool _withAi = false;

  @override
  void initState() {
    super.initState();
    final models = context.read<PlaybackSubtitleModels?>();
    Future<SystemResourceSample?> sampleProcesses() async {
      final ids = [pid, ...?models?.processIds];
      final sample = await SystemResourceMonitor.processSampler(
        () async => ids,
      )!();
      _withAi = ids.length > 1;
      return sample;
    }

    _monitor = SystemResourceMonitor(
      sampler:
          widget.sampler ??
          (Platform.isWindows || Platform.isLinux
              ? sampleProcesses
              : selfProcessSampler()),
      interval: const Duration(seconds: 2),
    )..acquire();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_read()),
    );
    unawaited(_read());
  }

  Future<void> _read() async {
    if (_reading) return;
    _reading = true;
    try {
      final frames = await widget.player.frameStats();
      if (!mounted) return;
      // Read on the existing timer, without listening to every caption token.
      final models = context
          .getInheritedWidgetOfExactType<LocalSubtitleScope>()
          ?.notifier
          ?.modelStatuses;
      if (frames != _frames || models != _models) {
        setState(() {
          _frames = frames;
          _models = models;
        });
      }
    } finally {
      _reading = false;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _monitor.dispose();
    super.dispose();
  }

  static String _memory(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(2)} GiB'
      : '${(bytes / (1 << 20)).round()} MiB';

  static String _percent(double fraction) =>
      '${(fraction * 100).toStringAsFixed(1)}%';

  Widget _model(BuildContext context, String role, SubtitleModelStatus model) {
    final labels = AppLocalizations.of(context)!;
    final colors = context.cbColors;
    final placement = model.placement;
    final state = switch (placement.device) {
      ModelDevice.unloaded => labels.vpNotLoaded,
      ModelDevice.loading => labels.vpLoadingModel,
      ModelDevice.warming => labels.vpWarmingGpu,
      ModelDevice.cpu => 'CPU',
      ModelDevice.fallback => labels.vpCpuFallback,
      ModelDevice.gpu => labels.vpOnGpu,
      ModelDevice.mixed => 'GPU + CPU',
      ModelDevice.unknown => labels.vpDeviceUnknown,
    };
    final color = switch (placement.device) {
      ModelDevice.gpu => colors.status.success,
      ModelDevice.fallback || ModelDevice.mixed => colors.status.warning,
      _ => colors.textSecondary,
    };
    final details = [
      state,
      if (placement.totalLayers != null)
        '${placement.gpuLayers}/${placement.totalLayers} ${labels.vpLayerCount}',
      if (placement.accelerator != null) placement.accelerator!,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: CbSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                role,
                style: CbTypography.labelSm.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: CbSpacing.sm),
              Flexible(
                child: Text(
                  model.name,
                  style: CbTypography.labelSm.copyWith(
                    color: colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Text(
            details.join(' · '),
            style: CbTypography.labelSm.copyWith(color: color),
          ),
          if (placement.encoder case final encoder?)
            Text(
              '${labels.vpEncoder} · $encoder',
              style: CbTypography.caption.copyWith(color: colors.textSecondary),
            ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Widget? child) {
    final colors = context.cbColors;
    final stats = _monitor.latest;
    final decoder = _frames?.hwdec;
    final models = _models;
    final cpu = stats?.cpu;
    final ram = stats?.processRamUsed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: CbSpacing.md,
          children: [
            Text(
              '≈ ${_frames?.fps?.toStringAsFixed(1) ?? '—'} FPS',
              style: TextStyle(color: colors.status.success),
            ),
            if (_frames?.drops case final drops?) Text('DROP $drops'),
            if (decoder != null && decoder.isNotEmpty)
              Text(decoder == 'no' ? 'SW' : decoder.toUpperCase()),
          ],
        ),
        Wrap(
          spacing: CbSpacing.md,
          children: [
            Text(_withAi ? 'APP + AI' : 'APP'),
            Text('CPU ${cpu == null ? '—' : _percent(cpu)}'),
            Text('RAM ${ram == null ? '—' : _memory(ram)}'),
          ],
        ),
        if (stats?.gpu != null || stats?.vramUsed != null)
          Wrap(
            spacing: CbSpacing.md,
            children: [
              if (stats?.gpu case final gpu?) Text('GPU ${_percent(gpu)}'),
              if (stats?.vramUsed case final used?)
                Text('VRAM ${_memory(used)}'),
            ],
          ),
        if (models != null) ...[
          for (final name in {
            ?models.speech.placement.acceleratorName,
            ?models.translation.placement.acceleratorName,
          })
            Text(
              name,
              style: CbTypography.caption.copyWith(color: colors.textSecondary),
            ),
          _model(
            context,
            AppLocalizations.of(context)!.vpAsrModel,
            models.speech,
          ),
          _model(
            context,
            AppLocalizations.of(context)!.vpMtModel,
            models.translation,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: CbSurface(
              level: CbSurfaceLevel.overlay,
              padding: const EdgeInsets.symmetric(
                horizontal: CbSpacing.md,
                vertical: CbSpacing.sm,
              ),
              child: DefaultTextStyle(
                style: CbTypography.mono.copyWith(
                  color: context.cbColors.textPrimary,
                ),
                child: ListenableBuilder(
                  listenable: _monitor,
                  builder: _content,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
