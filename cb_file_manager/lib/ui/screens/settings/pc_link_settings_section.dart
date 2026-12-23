import 'package:cb_file_manager/helpers/files/directory_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../config/translation_helper.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../services/pc_link/adb_reverse_manager.dart';
import '../../../services/pc_link/pc_link_host.dart';
import '../../components/common/app_toast.dart';

/// Settings › PC Link: share folders with a headset over the USB cable.
class PcLinkSettingsSection extends StatefulWidget {
  const PcLinkSettingsSection({super.key, this.host});

  final PcLinkHost? host;

  @override
  State<PcLinkSettingsSection> createState() => _PcLinkSettingsSectionState();
}

class _PcLinkSettingsSectionState extends State<PcLinkSettingsSection> {
  late final PcLinkHost _host = widget.host ?? PcLinkHost.instance;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _host.load();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) AppToast.error(context, '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addFolder() async {
    final path = await pickDirectoryPath(
      dialogTitle: context.tr.pcLinkAddFolder,
    );
    if (path != null && path.isNotEmpty) {
      await _run(() => _host.addFolder(path));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _host,
      builder: (context, _) {
        final l10n = context.tr;
        final theme = Theme.of(context);
        final settings = _host.settings;
        if (settings == null) {
          final error = _host.error;
          return Padding(
            padding: const EdgeInsets.all(12),
            child: error == null
                ? const LinearProgressIndicator()
                : SelectableText(
                    error,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
          );
        }
        final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.pcLinkDescription),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.pcLinkEnable),
                value: settings.enabled,
                onChanged: _busy
                    ? null
                    : (value) => _run(() => _host.setEnabled(value)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.pcLinkWifi),
                subtitle: Text(
                  _host.lanAddresses.isNotEmpty && _host.lanPort != null
                      ? '${l10n.pcLinkWifiHint}\n${l10n.pcLinkWifiAddresses(_host.lanAddresses.map((a) => '$a:${_host.lanPort}').join(', '))}'
                      : l10n.pcLinkWifiHint,
                ),
                value: settings.lan,
                onChanged: _busy
                    ? null
                    : (value) => _run(() => _host.setLan(value)),
              ),
              if (_host.lanError case final error?)
                SelectableText(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              if (_host.error case final error?)
                SelectableText(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              const SizedBox(height: 8),
              Text(l10n.pcLinkSharedFolders, style: theme.textTheme.titleSmall),
              if (settings.folders.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(l10n.pcLinkNoFolders, style: muted),
                ),
              for (final share in _host.shares)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(PhosphorIconsLight.folder),
                  title: Text(share.name),
                  subtitle: Text(share.path, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    tooltip: l10n.remove,
                    icon: const Icon(PhosphorIconsLight.x),
                    onPressed: _busy
                        ? null
                        : () => _run(() => _host.removeFolder(share.path)),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: CbButton(
                  onPressed: _busy ? null : _addFolder,
                  label: l10n.pcLinkAddFolder,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    '${l10n.pcLinkPin}: ',
                    style: theme.textTheme.titleSmall,
                  ),
                  SelectableText(
                    settings.pin,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(width: 12),
                  CbButton(
                    variant: CbButtonVariant.ghost,
                    onPressed: _busy ? null : () => _run(_host.regeneratePin),
                    label: l10n.pcLinkNewPin,
                  ),
                ],
              ),
              if (settings.enabled) ...[
                const SizedBox(height: 12),
                _AdbStatusView(
                  status: _host.adbStatus,
                  onRefresh: _busy ? null : () => _run(_host.refreshDevices),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AdbStatusView extends StatelessWidget {
  const _AdbStatusView({required this.status, this.onRefresh});

  final AdbLinkStatus status;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = Theme.of(context);
    if (!status.searched) return const LinearProgressIndicator();
    if (status.adbPath == null) {
      return Text(
        l10n.pcLinkAdbMissing,
        style: TextStyle(color: theme.colorScheme.error),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.pcLinkDevices,
                style: theme.textTheme.titleSmall,
              ),
            ),
            IconButton(
              tooltip: l10n.refresh,
              icon: const Icon(PhosphorIconsLight.arrowClockwise),
              onPressed: onRefresh,
            ),
          ],
        ),
        if (status.devices.isEmpty)
          Text(
            l10n.pcLinkNoDevices,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        for (final device in status.devices)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              status.linked.contains(device.serial)
                  ? PhosphorIconsLight.plugsConnected
                  : PhosphorIconsLight.plugs,
              color: status.linked.contains(device.serial)
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            title: Text(device.model ?? device.serial),
            subtitle: Text(
              status.linked.contains(device.serial)
                  ? l10n.pcLinkDeviceLinked
                  : device.state == 'unauthorized'
                  ? l10n.pcLinkDeviceUnauthorized
                  : device.state,
            ),
          ),
        if (status.error case final error? when error.isNotEmpty)
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
      ],
    );
  }
}
