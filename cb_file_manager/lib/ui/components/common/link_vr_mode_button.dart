import 'dart:async';

import 'package:cb_file_manager/config/translation_helper.dart';
import 'package:cb_file_manager/design_system/primitives/cb_popover_transition.dart';
import 'package:cb_file_manager/design_system/cb_tokens.dart';
import 'package:cb_file_manager/design_system/primitives/cb_decorations.dart';
import 'package:cb_file_manager/design_system/primitives/cb_tooltip.dart';
import 'package:cb_file_manager/design_system/tokens/cb_geometry_tokens.dart';
import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/link_vr_player.dart';
import 'package:cb_file_manager/ui/components/common/app_toast.dart';
import 'package:cb_file_manager/ui/components/common/link_vr_controls.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Toolbar button for VR mode on Windows: shows the whole app in a PC VR
/// headset (Quest Link / Air Link), see [LinkVrPanel]. While VR mode is on
/// it opens a menu (surroundings picker, the floating menu in the headset, VR
/// settings, recenter, leave), and
/// while a video plays in the headset it puts [LinkVrRemoteScreen] over the
/// app.
class LinkVrModeButton extends StatefulWidget {
  const LinkVrModeButton({super.key, this.fluentStyle = false});

  final bool fluentStyle;

  @override
  State<LinkVrModeButton> createState() => _LinkVrModeButtonState();
}

class _LinkVrModeButtonState extends State<LinkVrModeButton> {
  /// Whether the VR settings dialog is showing; one even with several tab
  /// bars, however often the headset's menu asks for it.
  static bool _settingsOpen = false;

  final LinkVrPanel _panel = LinkVrPanel.instance;

  @override
  void initState() {
    super.initState();
    _panel.addListener(_onPanelChanged);
    // A request from Meta Horizon Link's app list may predate this button.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPanelChanged());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The headset's floating menu shows the app's language.
    _panel.setMenuLabels(linkVrMenuLabels(context));
  }

  @override
  void dispose() {
    _panel.removeListener(_onPanelChanged);
    super.dispose();
  }

  Future<void> _openSettings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      if (await showLinkVrSettingsDialog(context)) _panel.stop();
    } finally {
      _settingsOpen = false;
    }
  }

  void _onPanelChanged() {
    if (!mounted) return;
    setState(() {});
    _syncRemote();
    if (_panel.state == LinkVrPanelState.panel && _panel.takeBackRequest()) {
      _goBack();
    }
    // Every tab bar's button hears this; the first one takes the request.
    if (_panel.takeSurroundingsRequest() &&
        _panel.state == LinkVrPanelState.panel) {
      toggleLinkVrSurroundingsPicker(context);
    }
    // "VR settings" in the headset's floating menu.
    if (_panel.takeSettingsRequest() &&
        _panel.state == LinkVrPanelState.panel) {
      unawaited(_openSettings());
    }
    if (!_panel.takeEnterRequest() || _panel.isActive) return;
    _start();
  }

  void _goBack() {
    // Do not dispatch a system Back at the root. TabScreen's PopScope can
    // close the Windows application when its history is empty.
    final root = Navigator.of(context, rootNavigator: true);
    if (root.canPop() && ModalRoute.of(context)?.isCurrent == false) {
      unawaited(root.maybePop());
      return;
    }
    final tabs = context.read<TabManagerBloc?>();
    final active = tabs?.state.activeTab;
    if (tabs == null || active == null) return;
    final nested = active.navigatorKey.currentState;
    if (nested != null && nested.canPop()) {
      unawaited(nested.maybePop());
    } else if (tabs.canTabNavigateBack(active.id)) {
      tabs.backNavigationToPath(active.id);
    }
  }

  void _syncRemote() {
    if (_panel.state != LinkVrPanelState.video) return;
    LinkVrRemoteScreen.show(Navigator.of(context, rootNavigator: true));
  }

  Future<void> _onPressed(BuildContext buttonContext) async {
    if (!_panel.isActive) {
      await _start();
      return;
    }
    if (_panel.state == LinkVrPanelState.waiting) {
      _panel.stop();
      return;
    }
    await _showMenu(buttonContext);
  }

  /// The VR mode menu, under the button.
  Future<void> _showMenu(BuildContext buttonContext) async {
    final tr = context.tr;
    final box = buttonContext.findRenderObject();
    final overlay = Navigator.of(
      context,
      rootNavigator: true,
    ).overlay?.context.findRenderObject();
    if (box is! RenderBox || overlay is! RenderBox) return;
    final topLeft = box.localToGlobal(
      box.size.bottomLeft(Offset.zero),
      ancestor: overlay,
    );
    PopupMenuItem<String> item(String value, IconData icon, String title) =>
        PopupMenuItem<String>(
          value: value,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
            ],
          ),
        );
    // A quick second trigger pull on the button comes back as a
    // double-click outside the menu: it must not close it.
    _panel.suppressOpen = true;
    final String? choice;
    try {
      choice = await showMenu<String>(
        context: context,
        useRootNavigator: true,
        popUpAnimationStyle: CbPopoverTransition.menuStyleOf(context),
        position: RelativeRect.fromRect(
          Rect.fromLTWH(topLeft.dx, topLeft.dy + 4, box.size.width, 1),
          Offset.zero & overlay.size,
        ),
        items: [
          if (_panel.state == LinkVrPanelState.panel)
            item(
              'surroundings',
              PhosphorIconsLight.squaresFour,
              tr.linkVrSurroundingsPicker,
            ),
          item('menu', PhosphorIconsLight.list, tr.linkVrMenuOpenInHeadset),
          item('settings', PhosphorIconsLight.gearSix, tr.linkVrSettings),
          item('recenter', PhosphorIconsLight.crosshair, tr.linkVrRecenter),
          const PopupMenuDivider(),
          item('leave', PhosphorIconsLight.signOut, tr.linkVrModeStop),
        ],
      );
    } finally {
      // The delayed `open` of a double pull can come just after an item was
      // picked (Recenter leaves the file list under the ray): hold on for the
      // VR process's double-pull window (kDoublePullWindow, vr_mode.cpp).
      Timer(const Duration(milliseconds: 750), () {
        _panel.suppressOpen = false;
      });
    }
    if (!mounted) return;
    switch (choice) {
      case 'surroundings':
        toggleLinkVrSurroundingsPicker(context);
      case 'menu':
        _panel.setHeadsetMenuOpen(true);
      case 'settings':
        await _openSettings();
      case 'recenter':
        _panel.recenter();
      case 'leave':
        _panel.stop();
    }
  }

  Future<void> _start() async {
    final tr = context.tr;
    _panel.setMenuLabels(linkVrMenuLabels(context));
    AppToast.info(context, tr.linkVrWaiting);
    LinkVrResult result;
    try {
      result = await _panel.start();
    } catch (e) {
      debugPrint('VR mode failed to start: $e');
      result = LinkVrResult.error;
    }
    final message = switch (result) {
      LinkVrResult.ok => null,
      LinkVrResult.noRuntime => tr.linkVrNoRuntime,
      LinkVrResult.noHeadset => tr.linkVrNoHeadset,
      _ => tr.linkVrStartFailed,
    };
    if (message != null && mounted) AppToast.error(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final theme = Theme.of(context);
        final desktop = CbDecorations.desktop;
        final active = _panel.isActive;
        final tooltip = !active
            ? context.tr.linkVrMode
            : _panel.state == LinkVrPanelState.waiting
            ? context.tr.linkVrModeStop
            : context.tr.linkVrMode;
        final icon = Icon(
          PhosphorIconsLight.virtualReality,
          color: desktop
              ? context.cbColors.icon
              : active
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
          size: desktop ? CbSizes.iconMd : 20,
        );
        final background = active
            ? desktop
                  ? CbDecorations.selectionFill(context.cb)
                  : theme.colorScheme.primary.withValues(alpha: 0.12)
            : desktop
            ? null
            : Colors.transparent;
        void onPressed() => _onPressed(context);
        final Widget button;
        if (widget.fluentStyle) {
          button = CbFluentTooltip(
            message: tooltip,
            child: fluent.IconButton(
              icon: icon,
              style: fluent.ButtonStyle(
                shape: const WidgetStatePropertyAll(
                  RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
                ),
                backgroundColor: background == null
                    ? null
                    : WidgetStatePropertyAll(background),
              ),
              iconButtonMode: fluent.IconButtonMode.small,
              onPressed: onPressed,
            ),
          );
        } else {
          button = Tooltip(
            message: tooltip,
            child: IconButton(
              icon: icon,
              style: IconButton.styleFrom(
                shape: const RoundedRectangleBorder(
                  borderRadius: CbRadii.buttonAll,
                ),
                backgroundColor: background,
              ),
              onPressed: onPressed,
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(right: 4.0),
          child: button,
        );
      },
    );
  }
}
