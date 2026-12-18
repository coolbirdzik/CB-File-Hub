import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../config/translation_helper.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../services/network_browsing/network_service_registry.dart';
import '../../../services/network_browsing/pc_link_service.dart';
import '../../../services/network_credentials_service.dart';
import '../../../services/pc_link/pc_link_discovery.dart';
import '../../../services/pc_link/pc_link_protocol.dart';
import '../../components/common/app_toast.dart';

/// "Computer (PC Link)" rows on the Network screen: a PC tunnelled over the
/// USB cable and the PCs that answer discovery on the local network. Tapping
/// one connects with the PC's PIN, asked once and then saved.
class PcLinkTile extends StatefulWidget {
  const PcLinkTile({super.key, required this.onOpen});

  /// Opens the connected PC's `#network/PC/...` root in the current tab.
  final void Function(String path, String tabName) onOpen;

  @override
  State<PcLinkTile> createState() => _PcLinkTileState();
}

class _PcLinkTileState extends State<PcLinkTile> {
  static const _usbHost = '127.0.0.1';
  static const _usbInterval = Duration(seconds: 3);
  static const _lanInterval = Duration(seconds: 6);

  Timer? _usbTimer;
  Timer? _lanTimer;
  PcLinkEndpoint? _usb;
  List<PcLinkEndpoint> _lan = const [];
  bool _usbProbed = false;
  bool _lanProbed = false;
  bool _probingUsb = false;
  bool _probingLan = false;
  String? _connectingId;

  @override
  void initState() {
    super.initState();
    unawaited(_probeUsb());
    unawaited(_probeLan());
    _usbTimer = Timer.periodic(_usbInterval, (_) => unawaited(_probeUsb()));
    _lanTimer = Timer.periodic(_lanInterval, (_) => unawaited(_probeLan()));
  }

  @override
  void dispose() {
    _usbTimer?.cancel();
    _lanTimer?.cancel();
    super.dispose();
  }

  Future<void> _probeUsb() async {
    if (_probingUsb) return;
    _probingUsb = true;
    PcLinkEndpoint? usb;
    try {
      final info = await PcLinkService.probe(host: _usbHost);
      usb = PcLinkEndpoint(info: info, host: _usbHost, port: pcLinkDevicePort);
    } on PcLinkException {
      usb = null;
    } finally {
      _probingUsb = false;
    }
    if (!mounted) return;
    if (!_usbProbed || !_same(usb, _usb)) {
      setState(() {
        _usbProbed = true;
        _usb = usb;
      });
    }
  }

  Future<void> _probeLan() async {
    if (_probingLan) return;
    _probingLan = true;
    var lan = const <PcLinkEndpoint>[];
    try {
      lan = await discoverPcLinkHosts();
    } catch (_) {
      // No network: nothing found.
    } finally {
      _probingLan = false;
    }
    if (!mounted) return;
    final changed =
        lan.length != _lan.length ||
        !lan.every((e) => _lan.any((old) => _same(e, old)));
    if (!_lanProbed || changed) {
      setState(() {
        _lanProbed = true;
        _lan = lan;
      });
    }
  }

  static bool _same(PcLinkEndpoint? a, PcLinkEndpoint? b) =>
      a?.info.id == b?.info.id &&
      a?.info.name == b?.info.name &&
      a?.host == b?.host &&
      a?.port == b?.port;

  /// USB first; a PC reachable both ways is listed once, by cable.
  List<PcLinkEndpoint> get _endpoints => [
    ?_usb,
    ..._lan.where((e) => e.info.id != _usb?.info.id),
  ];

  /// The PIN last used with this PC, over either connection.
  String? _savedPin(String serverId) {
    final saved =
        NetworkCredentialsService()
            .getCredentialsByServiceType('PC')
            .where((c) => c.username == serverId)
            .toList()
          ..sort((a, b) => b.lastConnected.compareTo(a.lastConnected));
    return saved.isEmpty ? null : saved.first.password;
  }

  Future<void> _open(PcLinkEndpoint endpoint) async {
    if (_connectingId != null) return;
    final info = endpoint.info;
    setState(() => _connectingId = info.id);
    try {
      var pin = _savedPin(info.id);
      String? error;
      while (mounted) {
        if (pin == null || pin.isEmpty) {
          pin = await _askPin(error);
          if (pin == null) return;
        }
        final result = await NetworkServiceRegistry().connect(
          serviceName: 'PC',
          host: endpoint.host,
          username: info.id,
          password: pin,
          port: endpoint.port,
        );
        if (!mounted) return;
        if (result.success && result.connectedPath != null) {
          await NetworkCredentialsService().saveCredentials(
            serviceType: 'PC',
            host: endpoint.host,
            username: info.id,
            password: pin,
            port: endpoint.port,
          );
          if (!mounted) return;
          widget.onOpen(
            result.connectedPath!,
            '${info.name} (${endpoint.isUsb ? 'USB' : 'Wi‑Fi'})',
          );
          return;
        }
        final failure = result.errorMessage;
        if (failure == PcLinkConnectFailure.wrongPin.name) {
          error = context.tr.pcLinkWrongPin;
          pin = null;
        } else if (failure == PcLinkConnectFailure.locked.name) {
          error = context.tr.pcLinkLocked;
          pin = null;
        } else {
          AppToast.error(
            context,
            '${context.tr.pcLinkConnectFailed}: ${failure ?? ''}',
          );
          return;
        }
      }
    } finally {
      if (mounted) setState(() => _connectingId = null);
    }
  }

  Future<String?> _askPin(String? error) => showDialog<String>(
    context: context,
    builder: (context) => _PinDialog(error: error),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    final theme = Theme.of(context);
    final endpoints = _endpoints;
    if (endpoints.isEmpty) {
      return ListTile(
        leading: Icon(
          PhosphorIconsLight.desktopTower,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        title: Text(l10n.pcLinkTitle),
        subtitle: Text(
          _usbProbed && _lanProbed ? l10n.pcLinkNotFound : l10n.pcLinkSearching,
        ),
        onTap: () => AppToast.info(context, l10n.pcLinkNotFound),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final endpoint in endpoints)
          ListTile(
            leading: Icon(
              PhosphorIconsLight.desktopTower,
              color: theme.colorScheme.primary,
            ),
            title: Text(endpoint.info.name),
            subtitle: Text(
              '${l10n.pcLinkTitle} · ${endpoint.isUsb ? l10n.pcLinkViaUsb : l10n.pcLinkViaWifi(endpoint.host)}',
            ),
            trailing: _connectingId == endpoint.info.id
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(PhosphorIconsLight.caretRight),
            onTap: () => _open(endpoint),
          ),
      ],
    );
  }
}

class _PinDialog extends StatefulWidget {
  const _PinDialog({this.error});
  final String? error;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _controller.text.trim();
    if (pin.length == 6) Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.tr;
    return AlertDialog(
      title: Text(l10n.pcLinkEnterPin),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(fontSize: 24, letterSpacing: 8),
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          hintText: '000000',
          errorText: widget.error,
          counterText: '',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        CbButton(
          variant: CbButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
          label: l10n.cancel,
        ),
        CbButton(
          variant: CbButtonVariant.primary,
          onPressed: _submit,
          label: l10n.connect,
        ),
      ],
    );
  }
}
