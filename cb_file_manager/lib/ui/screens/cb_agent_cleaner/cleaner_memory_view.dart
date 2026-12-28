import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../bloc/cleaner_memory/cleaner_memory_cubit.dart';
import '../../../config/languages/app_localizations.dart';
import '../../../services/app_insights/app_insights_models.dart';
import '../../../services/memory/memory_models.dart';
import '../../utils/format_utils.dart';
import 'cleaner_progress_widgets.dart';
import 'installed_app_icon.dart';

/// Apps shown before "Show all", and processes listed under an open app.
const int _appsShown = 20;
const int _processesShown = 15;
const double _contentMaxWidth = 980;
const double _sizeColumnWidth = 76;

String _size(int bytes) => FormatUtils.formatFileSize(bytes);

/// Memory page: how the RAM is split right now, whether it is enough, and
/// which apps hold the most of it. Read-only.
class CleanerMemoryView extends StatefulWidget {
  final CleanerMemoryCubit cubit;

  /// The platform's own app icons (macOS, Windows).
  final bool showAppIcons;

  const CleanerMemoryView({
    super.key,
    required this.cubit,
    this.showAppIcons = false,
  });

  @override
  State<CleanerMemoryView> createState() => _CleanerMemoryViewState();
}

class _CleanerMemoryViewState extends State<CleanerMemoryView> {
  final Set<String> _expanded = {};
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return BlocBuilder<CleanerMemoryCubit, CleanerMemoryState>(
      key: const ValueKey<String>('cleaner-memory-view'),
      bloc: widget.cubit,
      builder: (context, state) {
        final report = state.report;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(l, state),
            const Divider(height: 1),
            Expanded(
              child: report != null
                  ? _buildReport(l, state, report)
                  : state.errorMessage != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(CbSpacing.lg),
                        child: Text(
                          l.cleanerMemoryFailed(state.errorMessage!),
                          key: const ValueKey<String>('cleaner-memory-error'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : state.isLoading
                  ? CleanerScanPanel(title: l.cleanerMemoryReading)
                  // Not opened yet: nothing may animate in the hidden pane.
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(AppLocalizations l, CleanerMemoryState state) {
    final c = context.cbColors;
    final report = state.report;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(PhosphorIconsLight.memory, size: 19, color: c.accent.base),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.cleanerMemoryTitle,
                  style: CbTypography.headingSm.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  report == null
                      ? l.cleanerMemoryDescription
                      : l.cleanerMemoryUsed(
                          _size(report.usedBytes),
                          _size(report.totalBytes),
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CbTypography.bodySm.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          CbButton(
            key: const ValueKey<String>('cleaner-memory-refresh'),
            icon: PhosphorIconsLight.arrowClockwise,
            label: l.refresh,
            onPressed: state.isLoading ? null : widget.cubit.refresh,
          ),
        ],
      ),
    );
  }

  Widget _buildReport(
    AppLocalizations l,
    CleanerMemoryState state,
    MemoryReport report,
  ) {
    final c = context.cbColors;
    final apps = _showAll
        ? report.apps
        : report.apps.take(_appsShown).toList(growable: false);
    final largest = report.apps.isEmpty ? 1 : report.apps.first.bytes;
    final secondary = CbTypography.bodySm.copyWith(color: c.textSecondary);
    return ListView(
      padding: const EdgeInsets.all(CbSpacing.lg),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.isLoading)
                  Padding(
                    padding: const EdgeInsets.only(bottom: CbSpacing.md),
                    child: CleanerScanStrip(title: l.cleanerMemoryReading),
                  ),
                if (state.errorMessage case final error?)
                  _Note(
                    icon: PhosphorIconsLight.warningCircle,
                    color: c.status.danger,
                    text: l.cleanerMemoryFailed(error),
                  ),
                _Usage(report: report),
                const SizedBox(height: CbSpacing.md),
                if (report.isSwapHeavy)
                  _Note(
                    key: const ValueKey<String>('cleaner-memory-swap-note'),
                    icon: PhosphorIconsLight.warningCircle,
                    color: c.status.warning,
                    text: l.cleanerMemorySwapNote(_size(report.swapUsedBytes)),
                  )
                else if (report.pressure != MemoryPressure.normal)
                  _Note(
                    icon: PhosphorIconsLight.warningCircle,
                    color: c.status.warning,
                    text: l.cleanerMemoryPressureNote,
                  ),
                const SizedBox(height: CbSpacing.sm),
                Text(l.cleanerMemoryAppsTitle, style: CbTypography.headingSm),
                const SizedBox(height: CbSpacing.xxs),
                Text(l.cleanerMemoryAppsHint, style: secondary),
                const SizedBox(height: CbSpacing.sm),
                for (final app in apps) ..._buildApp(l, app, largest),
                if (!_showAll && report.apps.length > _appsShown)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: CbButton(
                      key: const ValueKey<String>('cleaner-memory-show-all'),
                      variant: CbButtonVariant.ghost,
                      label: l.cleanerMemoryShowAll(report.apps.length),
                      onPressed: () => setState(() => _showAll = true),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildApp(AppLocalizations l, MemoryApp app, int largest) {
    final c = context.cbColors;
    final open = _expanded.contains(app.id);
    final secondary = CbTypography.bodySm.copyWith(color: c.textSecondary);
    const figures = [FontFeature.tabularFigures()];
    return [
      CbPressable(
        key: ValueKey<String>('cleaner-memory-app-${app.id}'),
        onPressed: () => setState(
          () => open ? _expanded.remove(app.id) : _expanded.add(app.id),
        ),
        builder: (context, press) => Container(
          padding: const EdgeInsets.all(CbSpacing.sm),
          decoration: BoxDecoration(
            color: press.pressed
                ? c.fillPressed
                : press.hovered
                ? c.fillHover
                : null,
            borderRadius: CbRadii.all(CbRadii.md),
            border: press.focused ? CbDecorations.focusRing(c) : null,
          ),
          child: Row(
            children: [
              _buildIcon(app),
              const SizedBox(width: CbSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.isSystem ? l.cleanerMemorySystem : app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CbTypography.body,
                    ),
                    Text(
                      l.cleanerMemoryProcesses(app.processes.length),
                      style: secondary,
                    ),
                    const SizedBox(height: CbSpacing.xs),
                    ClipRRect(
                      borderRadius: CbRadii.all(CbRadii.full),
                      child: Container(
                        height: CbSpacing.xs,
                        color: CbDecorations.controlFill(c),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: (app.bytes / largest).clamp(0.0, 1.0),
                          child: ColoredBox(
                            color: c.accent.base,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: CbSpacing.md),
              SizedBox(
                width: _sizeColumnWidth,
                child: Text(
                  _size(app.bytes),
                  textAlign: TextAlign.right,
                  style: CbTypography.body.copyWith(fontFeatures: figures),
                ),
              ),
              const SizedBox(width: CbSpacing.sm),
              Icon(
                open
                    ? PhosphorIconsLight.caretDown
                    : PhosphorIconsLight.caretRight,
                size: CbSizes.iconSm,
                color: c.iconSubtle,
              ),
            ],
          ),
        ),
      ),
      if (open) ...[
        for (final process in app.processes.take(_processesShown))
          Padding(
            padding: const EdgeInsets.fromLTRB(52, 2, 34, 2),
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: process.path.isEmpty ? process.name : process.path,
                    child: Text(
                      '${process.name} · PID ${process.pid}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: secondary,
                    ),
                  ),
                ),
                const SizedBox(width: CbSpacing.sm),
                Text(
                  _size(process.bytes),
                  style: secondary.copyWith(fontFeatures: figures),
                ),
              ],
            ),
          ),
        if (app.processes.length > _processesShown)
          Padding(
            padding: const EdgeInsets.fromLTRB(52, 2, 34, CbSpacing.xs),
            child: Text(
              l.cleanerMemoryMoreProcesses(
                app.processes.length - _processesShown,
              ),
              style: secondary,
            ),
          ),
      ],
    ];
  }

  Widget _buildIcon(MemoryApp app) {
    const size = 32.0;
    if (widget.showAppIcons &&
        (app.path.endsWith('.app') || app.path.endsWith('.exe'))) {
      return InstalledAppIcon(
        size: size,
        app: InstalledAppInfo(
          id: app.id,
          displayName: app.name,
          source: app.path.endsWith('.app')
              ? InstalledAppSource.macApp
              : InstalledAppSource.executable,
          installLocation: app.path.endsWith('.app') ? app.path : null,
          displayIconPath: app.path,
          executablePaths: [if (app.path.endsWith('.exe')) app.path],
        ),
      );
    }
    final c = context.cbColors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: CbDecorations.controlFill(c),
        borderRadius: CbRadii.all(CbRadii.md),
      ),
      child: Icon(
        app.isSystem ? PhosphorIconsLight.gearSix : PhosphorIconsLight.terminal,
        size: CbSizes.iconMd,
        color: c.icon,
      ),
    );
  }
}

/// The physical memory as one stacked bar with its legend, pressure and swap.
class _Usage extends StatelessWidget {
  final MemoryReport report;

  const _Usage({required this.report});

  @override
  Widget build(BuildContext context) {
    final c = context.cbColors;
    final l = AppLocalizations.of(context)!;
    final (pressure, pressureColor) = switch (report.pressure) {
      MemoryPressure.normal => (
        l.cleanerMemoryPressureNormal,
        c.status.success,
      ),
      MemoryPressure.warning => (
        l.cleanerMemoryPressureWarning,
        c.status.warning,
      ),
      MemoryPressure.critical => (
        l.cleanerMemoryPressureCritical,
        c.status.danger,
      ),
    };
    final parts = [
      (l.cleanerMemoryApps, report.appBytes, c.accent.base),
      (l.cleanerMemoryWired, report.wiredBytes, c.status.info),
      (l.cleanerMemoryCompressed, report.compressedBytes, c.status.warning),
      (l.cleanerMemoryCached, report.cachedBytes, c.status.success),
      (l.cleanerMemoryFree, report.freeBytes, CbDecorations.controlFill(c)),
    ].where((part) => part.$2 > 0).toList();
    return Container(
      padding: const EdgeInsets.all(CbSpacing.lg),
      decoration: CbDecorations.card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.cleanerMemoryUsed(
                    _size(report.usedBytes),
                    _size(report.totalBytes),
                  ),
                  style: CbTypography.headingMd,
                ),
              ),
              const SizedBox(width: CbSpacing.sm),
              Icon(
                PhosphorIconsLight.gauge,
                size: CbSizes.iconMd,
                color: pressureColor,
              ),
              const SizedBox(width: CbSpacing.xs),
              Text(
                pressure,
                key: const ValueKey<String>('cleaner-memory-pressure'),
                style: CbTypography.labelSm.copyWith(color: pressureColor),
              ),
            ],
          ),
          const SizedBox(height: CbSpacing.md),
          ClipRRect(
            borderRadius: CbRadii.all(CbRadii.full),
            child: SizedBox(
              height: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (_, bytes, color) in parts)
                    Expanded(
                      // Megabytes: flex factors must stay small.
                      flex: (bytes >> 20) + 1,
                      child: ColoredBox(color: color),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: CbSpacing.md),
          Wrap(
            spacing: CbSpacing.lg,
            runSpacing: CbSpacing.xs,
            children: [
              for (final (label, bytes, color) in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: CbSpacing.xs),
                    Text('$label ${_size(bytes)}', style: CbTypography.bodySm),
                  ],
                ),
            ],
          ),
          if (report.swapTotalBytes > 0) ...[
            const SizedBox(height: CbSpacing.sm),
            Text(
              l.cleanerMemorySwap(
                _size(report.swapUsedBytes),
                _size(report.swapTotalBytes),
              ),
              style: CbTypography.bodySm.copyWith(color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Note({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: CbSpacing.md),
    padding: const EdgeInsets.all(CbSpacing.md),
    decoration: CbDecorations.tint(context, color),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: CbSizes.iconMd, color: color),
        const SizedBox(width: CbSpacing.sm),
        Expanded(child: Text(text, style: CbTypography.bodySm)),
      ],
    ),
  );
}
