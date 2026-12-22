import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cb_file_manager/config/translation_helper.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/services/media/subtitle_services.dart';
import 'package:cb_file_manager/ui/components/video/local_subtitle_overlay.dart';
import 'package:cb_file_manager/ui/components/video/subtitle_settings_panel.dart';
import 'package:cb_file_manager/ui/screens/media_gallery/video_player_full_screen.dart';
import 'package:cb_file_manager/ui/screens/settings/local_ai_advisor_settings_section.dart';
import 'package:cb_file_manager/ui/utils/route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// VR mode settings while the app shows in the headset: surroundings and the
/// file browser screen's size and place. Returns true to leave VR mode.
Future<bool> showLinkVrSettingsDialog(BuildContext context) async {
  final leave = await RouteUtils.showAcrylicDialog<bool>(
    context: context,
    // A quick second trigger pull on the headset button comes back as a
    // double-click on the same spot, outside the dialog: it must not close it.
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr.linkVrSettings),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: ListenableBuilder(
            listenable: LinkVrPanel.instance,
            builder: (context, _) => const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinkVrEnvironmentPicker(),
                SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _SurroundingsPickerButton(),
                ),
                SizedBox(height: 20),
                LinkVrScreenEditor(kind: LinkVrScreenKind.panel),
              ],
            ),
          ),
        ),
      ),
      actions: [
        const _RecenterButton(),
        TextButton.icon(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          icon: const Icon(PhosphorIconsLight.signOut, size: 18),
          label: Text(dialogContext.tr.linkVrModeStop),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(dialogContext.tr.close),
        ),
      ],
    ),
  );
  return leave == true;
}

String linkVrEnvironmentLabel(BuildContext context, LinkVrEnvironment value) {
  final tr = context.tr;
  return switch (value) {
    LinkVrEnvironment.none => tr.linkVrEnvNone,
    LinkVrEnvironment.cinema => tr.linkVrEnvCinema,
    LinkVrEnvironment.space => tr.linkVrEnvSpace,
    LinkVrEnvironment.sunset => tr.linkVrEnvSunset,
    LinkVrEnvironment.studio => tr.linkVrEnvStudio,
    LinkVrEnvironment.aurora => tr.linkVrEnvAurora,
    LinkVrEnvironment.city => tr.linkVrEnvCity,
    LinkVrEnvironment.beach => tr.linkVrEnvBeach,
    LinkVrEnvironment.light => tr.linkVrEnvLight,
    LinkVrEnvironment.passthrough => tr.linkVrEnvPassthrough,
  };
}

/// Texts of the floating menu the VR process draws in the headset, in the
/// order of LinkVrPanel.menuLabelsLine (windows/vr_mode/xr_menu.h).
List<String> linkVrMenuLabels(BuildContext context) {
  final tr = context.tr;
  return [
    tr.linkVrMenu,
    tr.linkVrEnvironment,
    tr.linkVrRecenter,
    tr.linkVrScreenSize,
    tr.linkVrScreenDistance,
    tr.linkVrScreenCurved,
    tr.linkVrSettings,
    tr.linkVrBackToFiles,
    tr.linkVrModeStop,
    tr.linkVrMenuHint,
    for (final value in LinkVrEnvironment.values)
      linkVrEnvironmentLabel(context, value),
  ];
}

IconData _environmentIcon(LinkVrEnvironment value) => switch (value) {
  LinkVrEnvironment.none => PhosphorIconsLight.circle,
  LinkVrEnvironment.cinema => PhosphorIconsLight.filmSlate,
  LinkVrEnvironment.space => PhosphorIconsLight.moonStars,
  LinkVrEnvironment.sunset => PhosphorIconsLight.sunHorizon,
  LinkVrEnvironment.studio => PhosphorIconsLight.armchair,
  LinkVrEnvironment.aurora => PhosphorIconsLight.snowflake,
  LinkVrEnvironment.city => PhosphorIconsLight.buildings,
  LinkVrEnvironment.beach => PhosphorIconsLight.waves,
  LinkVrEnvironment.light => PhosphorIconsLight.sun,
  LinkVrEnvironment.passthrough => PhosphorIconsLight.eye,
};

/// Brings the screens and surroundings in front of where the headset faces.
class _RecenterButton extends StatelessWidget {
  const _RecenterButton();

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: LinkVrPanel.instance.recenter,
    icon: const Icon(PhosphorIconsLight.crosshair, size: 18),
    label: Text(context.tr.linkVrRecenter),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Choice of 3D surroundings in the headset.
class LinkVrEnvironmentPicker extends StatelessWidget {
  const LinkVrEnvironmentPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final panel = LinkVrPanel.instance;
    final current = panel.settings.environment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SectionTitle(context.tr.linkVrEnvironment),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in LinkVrEnvironment.values)
              ChoiceChip(
                avatar: Icon(_environmentIcon(value), size: 18),
                label: Text(linkVrEnvironmentLabel(context, value)),
                selected: value == current,
                showCheckmark: false,
                onSelected: (_) => panel.setEnvironment(value),
              ),
          ],
        ),
        const _PassthroughHint(padding: EdgeInsets.only(top: 8)),
      ],
    );
  }
}

/// Says why the background is black when passthrough is chosen but the
/// headset cannot show the real room; nothing otherwise.
class _PassthroughHint extends StatelessWidget {
  const _PassthroughHint({required this.padding});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final panel = LinkVrPanel.instance;
    return ListenableBuilder(
      listenable: panel,
      builder: (context, _) {
        if (panel.passthroughAvailable ||
            panel.settings.environment != LinkVrEnvironment.passthrough) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: padding,
          child: Text(
            context.tr.linkVrPassthroughUnavailable,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        );
      },
    );
  }
}

/// Opens the large surroundings picker from the VR settings.
class _SurroundingsPickerButton extends StatelessWidget {
  const _SurroundingsPickerButton();

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    onPressed: () => toggleLinkVrSurroundingsPicker(context),
    icon: const Icon(PhosphorIconsLight.squaresFour, size: 18),
    label: Text(context.tr.linkVrSurroundingsPicker),
  );
}

/// The open surroundings picker; one even with several tab bars.
Route<void>? _surroundingsPicker;

/// Opens [LinkVrSurroundingsPicker] over the whole app window, or closes it
/// when it is already open (the controller's stick click toggles it).
void toggleLinkVrSurroundingsPicker(BuildContext context) {
  final open = _surroundingsPicker;
  if (open != null && open.isActive) {
    open.navigator?.removeRoute(open);
    _surroundingsPicker = null;
    return;
  }
  final route = MaterialPageRoute<void>(
    builder: (_) => const LinkVrSurroundingsPicker(),
  );
  _surroundingsPicker = route;
  Navigator.of(context, rootNavigator: true).push(route).whenComplete(() {
    if (identical(_surroundingsPicker, route)) _surroundingsPicker = null;
  });
}

/// Preview picture of one surroundings, rendered from the VR scene itself
/// (scripts/make_vr_surroundings_previews.ps1); a drawing for passthrough.
String linkVrEnvironmentPreview(LinkVrEnvironment value) =>
    'assets/images/vr_surroundings/${value.name}.jpg';

/// The surroundings as large pictures filling the app window, easy to aim at
/// with the controller in the headset. Picking one switches the headset's
/// surroundings at once; the picker stays open until Done, and closes itself
/// when the headset no longer shows the app window.
class LinkVrSurroundingsPicker extends StatefulWidget {
  const LinkVrSurroundingsPicker({super.key});

  @override
  State<LinkVrSurroundingsPicker> createState() =>
      _LinkVrSurroundingsPickerState();
}

class _LinkVrSurroundingsPickerState extends State<LinkVrSurroundingsPicker> {
  static const double _gap = 16;
  static const double _minTileHeight = 110;

  /// Taps are ignored this long after opening: a quick second trigger pull
  /// on the button that opened the picker comes back from the headset as a
  /// double-click on the same spot, which must not pick or close anything.
  static const Duration settleTime = Duration(milliseconds: 900);

  final LinkVrPanel _panel = LinkVrPanel.instance;
  bool _settled = false;
  Timer? _settleTimer;

  @override
  void initState() {
    super.initState();
    _panel.addListener(_onPanelChanged);
    _settleTimer = Timer(settleTime, () => _settled = true);
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    _panel.removeListener(_onPanelChanged);
    super.dispose();
  }

  void _onPanelChanged() {
    if (_panel.state == LinkVrPanelState.panel) return;
    _panel.removeListener(_onPanelChanged);
    // Not during the listener call: the navigator may be busy building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        route.navigator?.removeRoute(route);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(tr.linkVrSurroundingsPicker),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(140, 48),
                textStyle: Theme.of(context).textTheme.titleMedium,
              ),
              onPressed: () {
                if (_settled) Navigator.of(context).maybePop();
              },
              icon: const Icon(PhosphorIconsLight.check, size: 22),
              label: Text(tr.done),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _PassthroughHint(padding: EdgeInsets.fromLTRB(16, 12, 16, 0)),
          Expanded(child: _tiles()),
        ],
      ),
    );
  }

  Widget _tiles() => ListenableBuilder(
    listenable: _panel,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000 ? 4 : 3;
        final rows = (LinkVrEnvironment.values.length / columns).ceil();
        final width = (constraints.maxWidth - _gap * (columns + 1)) / columns;
        final height = math.max(
          _minTileHeight,
          (constraints.maxHeight - _gap * (rows + 1)) / rows,
        );
        final current = _panel.settings.environment;
        return GridView.count(
          padding: const EdgeInsets.all(_gap),
          crossAxisCount: columns,
          mainAxisSpacing: _gap,
          crossAxisSpacing: _gap,
          childAspectRatio: math.max(width, 1) / height,
          children: [
            for (final value in LinkVrEnvironment.values)
              _SurroundingsTile(
                value: value,
                selected: value == current,
                onTap: () {
                  if (_settled) _panel.setEnvironment(value);
                },
              ),
          ],
        );
      },
    ),
  );
}

class _SurroundingsTile extends StatelessWidget {
  const _SurroundingsTile({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final LinkVrEnvironment value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(16);
    final label = linkVrEnvironmentLabel(context, value);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              linkVrEnvironmentPreview(value),
              fit: BoxFit.cover,
              errorBuilder: (context, _, _) => Center(
                child: Icon(
                  _environmentIcon(value),
                  size: 48,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xB0000000)],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 24, 14, 12),
                  child: Row(
                    children: [
                      Icon(
                        _environmentIcon(value),
                        size: 24,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (selected)
              Positioned(
                top: 10,
                right: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      PhosphorIconsBold.check,
                      size: 22,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ),
            // On top, so the highlight under the controller's ray shows over
            // the picture.
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Size, distance, height and curve of one screen in the headset.
class LinkVrScreenEditor extends StatelessWidget {
  const LinkVrScreenEditor({super.key, required this.kind});

  final LinkVrScreenKind kind;

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final panel = LinkVrPanel.instance;
    final screen = panel.settings.screen(kind);
    final fallback = kind == LinkVrScreenKind.panel
        ? LinkVrScreen.panelDefault
        : LinkVrScreen.videoDefault;
    void set(LinkVrScreen value) => panel.setScreen(kind, value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _SectionTitle(
                kind == LinkVrScreenKind.panel
                    ? tr.linkVrBrowseScreen
                    : tr.linkVrVideoScreen,
              ),
            ),
            TextButton(
              onPressed: screen == fallback ? null : () => set(fallback),
              child: Text(tr.linkVrScreenReset),
            ),
          ],
        ),
        _LogSlider(
          label: tr.linkVrScreenSize,
          value: screen.width,
          min: LinkVrScreen.minWidth,
          max: LinkVrScreen.maxWidth,
          onChanged: (value) => set(screen.copyWith(width: value)),
        ),
        _LogSlider(
          label: tr.linkVrScreenDistance,
          value: screen.distance,
          min: LinkVrScreen.minDistance,
          max: LinkVrScreen.maxDistance,
          onChanged: (value) => set(screen.copyWith(distance: value)),
        ),
        _LabeledSlider(
          label: tr.linkVrScreenHeight,
          valueText: _metres(screen.height, signed: true),
          slider: CbSlider(
            value: screen.height.clamp(-1.5, 1.5).toDouble(),
            min: -1.5,
            max: 1.5,
            divisions: 30,
            onChanged: (value) => set(screen.copyWith(height: value)),
          ),
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(tr.linkVrScreenCurved),
          value: screen.curved,
          onChanged: (value) => set(screen.copyWith(curved: value)),
        ),
        Text(tr.linkVrScreenHint, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

String _metres(double value, {bool signed = false}) {
  final text = '${value.abs().toStringAsFixed(value.abs() < 10 ? 2 : 1)} m';
  if (!signed || value.abs() < 0.005) return text;
  return value < 0 ? '−$text' : '+$text';
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.valueText,
    required this.slider,
  });

  final String label;
  final String valueText;
  final Widget slider;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 96, child: Text(label)),
        Expanded(child: slider),
        SizedBox(
          width: 72,
          child: Text(
            valueText,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// A slider that moves in equal ratios, so small and huge screens are both
/// easy to set.
class _LogSlider extends StatelessWidget {
  const _LogSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final low = math.log(min);
    final high = math.log(max);
    return _LabeledSlider(
      label: label,
      valueText: _metres(value),
      slider: CbSlider(
        value: math.log(value.clamp(min, max)).clamp(low, high),
        min: low,
        max: high,
        onChanged: (position) => onChanged(
          // Two decimals are plenty and keep the saved values tidy.
          (math.exp(position) * 100).roundToDouble() / 100,
        ),
      ),
    );
  }
}

/// Shown in the app window while a video plays in the headset, so the
/// window doubles as a remote: it appears under the video on grip.
/// Closes itself when the headset shows the app
/// window again.
class LinkVrRemoteScreen extends StatefulWidget {
  const LinkVrRemoteScreen({super.key});

  // The player can live in its own window with no file browser toolbar.
  // Several tab bars may also observe the same transition in the main window.
  static Route<void>? _remote;

  static void show(NavigatorState navigator) {
    if (!navigator.mounted || (_remote?.isActive ?? false)) return;
    final route = MaterialPageRoute<void>(
      builder: (_) => const LinkVrRemoteScreen(),
    );
    _remote = route;
    navigator.push(route).whenComplete(() {
      if (identical(_remote, route)) _remote = null;
    });
  }

  @override
  State<LinkVrRemoteScreen> createState() => _LinkVrRemoteScreenState();
}

class _LinkVrRemoteScreenState extends State<LinkVrRemoteScreen> {
  final LinkVrPanel _panel = LinkVrPanel.instance;
  ({File file, Duration position})? _openOnPanel;

  void _showPlayer() {
    final feed = _panel.subtitles;
    if (feed == null) return;
    // A handoff already has a paused player underneath this remote.
    if (feed.onReturn == null) {
      if (!p.windows.isAbsolute(feed.source)) return;
      _openOnPanel = (
        file: File(feed.source),
        position: _panel.videoStatus.value?.position ?? Duration.zero,
      );
    }
    _panel.stopVideo();
  }

  Future<void> _subtitleSettings() async {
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

  @override
  void initState() {
    super.initState();
    _panel.addListener(_onPanelChanged);
  }

  @override
  void dispose() {
    _panel.removeListener(_onPanelChanged);
    super.dispose();
  }

  void _onPanelChanged() {
    if (_panel.state == LinkVrPanelState.video) {
      if (_panel.takeBackRequest()) {
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) {
          unawaited(Navigator.of(context).maybePop());
        } else {
          _panel.setControlsShown(false);
        }
      }
      return;
    }
    _panel.removeListener(_onPanelChanged);
    // Not during the listener call: the navigator may be busy building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_panel.state == LinkVrPanelState.video) {
        // Another video started meanwhile: keep the remote for it.
        _openOnPanel = null;
        _panel.addListener(_onPanelChanged);
        return;
      }
      final route = ModalRoute.of(context);
      final pending = _openOnPanel;
      if (pending != null &&
          route != null &&
          route.isCurrent &&
          (_panel.state == LinkVrPanelState.panel ||
              _panel.state == LinkVrPanelState.off)) {
        // Open in the captured window. The normal launcher would immediately
        // send the file back to immersive mode or open a separate window.
        route.navigator?.pushReplacement(
          MaterialPageRoute<Object?>(
            fullscreenDialog: true,
            builder: (_) => VideoPlayerFullScreen(
              file: pending.file,
              initialPosition: pending.position,
            ),
          ),
        );
        return;
      }
      if (route != null && route.isActive) {
        route.navigator?.removeRoute(route);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final panel = LinkVrPanel.instance;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      // Back (Esc) ends the video; the route closes when the headset shows
      // the app window again.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) panel.stopVideo();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(tr.linkVrRemoteTitle),
          actions: [
            const _RecenterButton(),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.tonalIcon(
                onPressed: panel.stopVideo,
                icon: const Icon(PhosphorIconsLight.folderOpen, size: 18),
                label: Text(
                  panel.isDirect ? tr.linkVrModeStop : tr.linkVrBackToFiles,
                ),
              ),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                const _Transport(),
                ListenableBuilder(
                  listenable: panel,
                  builder: (context, _) {
                    final feed = panel.subtitles;
                    if (feed == null) return const SizedBox.shrink();
                    return ValueListenableBuilder(
                      valueListenable: feed.session,
                      builder: (context, session, _) => LocalSubtitleScope(
                        session: session,
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (feed.onReturn != null ||
                                p.windows.isAbsolute(feed.source))
                              TextButton.icon(
                                onPressed: _showPlayer,
                                icon: const Icon(
                                  PhosphorIconsLight.monitorPlay,
                                ),
                                label: Text(tr.shortcutsGroupVideoPlayer),
                              ),
                            TextButton(
                              onPressed: _subtitleSettings,
                              child: Text(tr.aiSubtitles),
                            ),
                            LocalSubtitleControls(
                              onSettings: _subtitleSettings,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                ListenableBuilder(
                  listenable: panel,
                  builder: (context, _) => SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr.linkVrFollowCaptions),
                    value: panel.settings.followCaptions,
                    onChanged: panel.setFollowCaptions,
                  ),
                ),
                ListenableBuilder(
                  listenable: panel,
                  builder: (context, _) => _VideoModeEditor(mode: panel.mode),
                ),
                const SizedBox(height: 24),
                ListenableBuilder(
                  listenable: panel,
                  builder: (context, _) => const Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LinkVrScreenEditor(kind: LinkVrScreenKind.video),
                      SizedBox(height: 24),
                      LinkVrEnvironmentPicker(),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(tr.linkVrRemoteHint, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _clock(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

/// Seek bar and play controls for the video in the headset.
class _Transport extends StatefulWidget {
  const _Transport();

  @override
  State<_Transport> createState() => _TransportState();
}

class _TransportState extends State<_Transport> {
  /// Where the seek bar is held, in milliseconds; null when not dragged.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final panel = LinkVrPanel.instance;
    return ValueListenableBuilder<LinkVrVideoStatus?>(
      valueListenable: panel.videoStatus,
      builder: (context, status, _) {
        final duration = status?.duration ?? Duration.zero;
        final position = status?.position ?? Duration.zero;
        final total = duration.inMilliseconds.toDouble();
        final shown = _dragging ?? position.inMilliseconds.toDouble();
        final paused = status?.paused ?? false;
        void jump(int seconds) => panel.seek(
          Duration(
            milliseconds: (position.inMilliseconds + seconds * 1000).clamp(
              0,
              math.max(0, duration.inMilliseconds),
            ),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(_clock(Duration(milliseconds: shown.round()))),
                Expanded(
                  child: CbSlider(
                    value: total > 0 ? shown.clamp(0, total).toDouble() : 0,
                    max: total > 0 ? total : 1,
                    onChangeStart: total > 0
                        ? (value) => setState(() => _dragging = value)
                        : null,
                    onChanged: total > 0
                        ? (value) => setState(() => _dragging = value)
                        : null,
                    onChangeEnd: total > 0
                        ? (value) {
                            panel.seek(Duration(milliseconds: value.round()));
                            setState(() => _dragging = null);
                          }
                        : null,
                  ),
                ),
                Text(_clock(duration)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 32,
                  onPressed: status == null ? null : () => jump(-10),
                  icon: const Icon(PhosphorIconsLight.clockCounterClockwise),
                ),
                const SizedBox(width: 24),
                IconButton.filled(
                  iconSize: 40,
                  onPressed: status == null
                      ? null
                      : () => panel.setPaused(!paused),
                  icon: Icon(
                    paused ? PhosphorIconsFill.play : PhosphorIconsFill.pause,
                  ),
                ),
                const SizedBox(width: 24),
                IconButton(
                  iconSize: 32,
                  onPressed: status == null ? null : () => jump(10),
                  icon: const Icon(PhosphorIconsLight.clockClockwise),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Shape, 3D layout and aspect ratio of the video in the headset.
class _VideoModeEditor extends StatelessWidget {
  const _VideoModeEditor({required this.mode});

  final LinkVrVideoMode mode;

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final panel = LinkVrPanel.instance;
    final stereo = mode.stereo != QuestVrStereo.mono;
    final flat = mode.projection == QuestVrProjection.flatScreen;
    Widget row(String label, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          SizedBox(width: 120, child: Text(label)),
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(
          tr.linkVrShape,
          SegmentedButton<QuestVrProjection>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: QuestVrProjection.flatScreen,
                icon: const Icon(PhosphorIconsLight.monitor, size: 18),
                label: Text(tr.linkVrShapeFlat),
              ),
              const ButtonSegment(
                value: QuestVrProjection.sphere180,
                icon: Icon(PhosphorIconsLight.circleHalf, size: 18),
                label: Text('180°'),
              ),
              const ButtonSegment(
                value: QuestVrProjection.sphere360,
                icon: Icon(PhosphorIconsLight.globe, size: 18),
                label: Text('360°'),
              ),
            ],
            selected: {mode.projection},
            onSelectionChanged: (value) =>
                panel.setMode(mode.copyWith(projection: value.first)),
          ),
        ),
        row(
          tr.linkVr3d,
          SegmentedButton<QuestVrStereo>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: QuestVrStereo.mono,
                icon: const Icon(PhosphorIconsLight.rectangle, size: 18),
                label: Text(tr.linkVr3dOff),
              ),
              ButtonSegment(
                value: QuestVrStereo.sideBySide,
                icon: const Icon(PhosphorIconsLight.columns, size: 18),
                label: Text(tr.linkVr3dSideBySide),
              ),
              ButtonSegment(
                value: QuestVrStereo.topBottom,
                icon: const Icon(PhosphorIconsLight.rows, size: 18),
                label: Text(tr.linkVr3dTopBottom),
              ),
            ],
            selected: {mode.stereo},
            onSelectionChanged: (value) =>
                panel.setMode(mode.copyWith(stereo: value.first)),
          ),
        ),
        if (stereo && flat)
          row(
            tr.linkVr3dFrame,
            SegmentedButton<LinkVrStereoSize>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: LinkVrStereoSize.auto,
                  label: Text(tr.linkVrAuto),
                ),
                ButtonSegment(
                  value: LinkVrStereoSize.half,
                  label: Text(tr.linkVr3dHalf),
                ),
                ButtonSegment(
                  value: LinkVrStereoSize.full,
                  label: Text(tr.linkVr3dFull),
                ),
              ],
              selected: {mode.stereoSize},
              onSelectionChanged: (value) =>
                  panel.setMode(mode.copyWith(stereoSize: value.first)),
            ),
          ),
        if (stereo)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(tr.linkVrSwapEyes),
            value: mode.swapEyes,
            onChanged: (value) => panel.setMode(mode.copyWith(swapEyes: value)),
          ),
        if (flat)
          row(
            tr.linkVrAspect,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final aspect in LinkVrVideoMode.aspects)
                  ChoiceChip(
                    label: Text(_aspectLabel(context, aspect)),
                    selected: (mode.aspect - aspect).abs() < 0.001,
                    showCheckmark: false,
                    onSelected: (_) =>
                        panel.setMode(mode.copyWith(aspect: aspect)),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static String _aspectLabel(BuildContext context, double aspect) {
    if (aspect == 0) return context.tr.linkVrAuto;
    const names = [
      (16 / 9, '16:9'),
      (4 / 3, '4:3'),
      (21 / 9, '21:9'),
      (2.35, '2.35:1'),
      (1.0, '1:1'),
    ];
    for (final (value, name) in names) {
      if ((value - aspect).abs() < 0.001) return name;
    }
    return aspect.toStringAsFixed(2);
  }
}
