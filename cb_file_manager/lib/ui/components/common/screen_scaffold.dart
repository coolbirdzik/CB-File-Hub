import '../../../bloc/selection/selection.dart';
import '../../../design_system/fluent_chrome_surface.dart';
import '../../../design_system/fluent_surface_tokens.dart';
import '../../../design_system/primitives/cb_toolbar_icon_theme.dart';
import '../../tab_manager/components/index.dart' as tab_components;
import 'package:material_ui/material_ui.dart';
import '../../../config/design_system_config.dart';

class ScreenScaffold extends StatelessWidget {
  final SelectionState selectionState;
  final Widget body;
  final bool isNetworkPath;

  // Selection mode params
  final VoidCallback onClearSelection;
  final void Function(BuildContext) showRemoveTagsDialog;
  final void Function(BuildContext) showManageAllTagsDialog;
  final void Function(BuildContext) showDeleteConfirmationDialog;
  final Widget? selectionModeFloatingActionButton;
  final Widget? mobileSelectionSummary;
  final bool isDesktop;

  // Normal mode params
  final bool showAppBar;
  final bool showSearchBar;
  final Widget searchBar;
  final Widget pathNavigationBar;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  const ScreenScaffold({
    super.key,
    required this.selectionState,
    required this.body,
    required this.isNetworkPath,
    required this.onClearSelection,
    required this.showRemoveTagsDialog,
    required this.showManageAllTagsDialog,
    required this.showDeleteConfirmationDialog,
    this.selectionModeFloatingActionButton,
    this.mobileSelectionSummary,
    this.isDesktop = false,
    required this.showAppBar,
    required this.showSearchBar,
    required this.searchBar,
    required this.pathNavigationBar,
    required this.actions,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final toolbarActions = isDesktop
        ? [for (final action in actions) CbToolbarIconTheme(child: action)]
        : actions;
    final bool useSelectionAppBar =
        selectionState.isSelectionMode && !isDesktop;
    final Widget? fab = selectionState.isSelectionMode
        ? selectionModeFloatingActionButton
        : floatingActionButton;

    // Desktop uses a flat Fluent command surface rather than a Material
    // Scaffold/AppBar pair. Keeping this branch here lets mobile retain its
    // existing Scaffold semantics while the Windows file browser gets one
    // consistent toolbar, separator, and content surface.
    final useFluentDesktopShell =
        isDesktop &&
        DesignSystemConfig.enableFluentDesktopShell &&
        !DesignSystemConfig.enableLegacyMaterialDesktopShell;

    if (useFluentDesktopShell) {
      final surfaces = FluentSurfaceTokens.of(context);
      return ColoredBox(
        key: const ValueKey<String>('fluent-browser-canvas'),
        color: surfaces.canvas,
        child: Stack(
          children: [
            Column(
              children: [
                if (showAppBar)
                  FluentChromeSurface(
                    key: const ValueKey<String>('fluent-browser-toolbar'),
                    tint: surfaces.chromeTint,
                    tintAlpha: surfaces.toolbarTintAlpha,
                    blurSigma: surfaces.chromeBlur,
                    borderRadius: FluentSurfaceTokens.toolbarRadius,
                    child: SizedBox(
                      height: FluentSurfaceTokens.toolbarHeight,
                      child: Padding(
                        padding: FluentSurfaceTokens.toolbarPadding,
                        child: Row(
                          children: [
                            Expanded(
                              child: showSearchBar
                                  ? searchBar
                                  : pathNavigationBar,
                            ),
                            if (toolbarActions.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              ...toolbarActions,
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(child: body),
              ],
            ),
            if (fab != null)
              PositionedDirectional(end: 22, bottom: 22, child: fab),
          ],
        ),
      );
    }

    if (useSelectionAppBar) {
      return Scaffold(
        backgroundColor: isDesktop ? Colors.transparent : null,
        appBar: tab_components.SelectionAppBar(
          selectedCount: selectionState.selectedCount,
          selectedFileCount: selectionState.selectedFilePaths.length,
          selectedFolderCount: selectionState.selectedFolderPaths.length,
          onClearSelection: onClearSelection,
          selectedFilePaths: selectionState.selectedFilePaths.toList(),
          selectedFolderPaths: selectionState.selectedFolderPaths.toList(),
          showRemoveTagsDialog: showRemoveTagsDialog,
          showManageAllTagsDialog: showManageAllTagsDialog,
          showDeleteConfirmationDialog: showDeleteConfirmationDialog,
          isNetworkPath: isNetworkPath,
        ),
        body: body,
        bottomNavigationBar: mobileSelectionSummary == null
            ? null
            : SafeArea(top: false, child: mobileSelectionSummary!),
        floatingActionButton: fab,
      );
    }

    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : null,
      appBar: showAppBar
          ? AppBar(
              backgroundColor: isDesktop ? Colors.transparent : null,
              elevation: isDesktop ? 0 : null,
              title: showSearchBar ? searchBar : pathNavigationBar,
              actions: toolbarActions,
            )
          : null,
      body: body,
      floatingActionButton: fab,
    );
  }
}
