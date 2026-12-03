import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../config/languages/app_localizations.dart';
import '../../../../config/translation_helper.dart';
import '../../../../design_system/cb_design_system.dart';
import '../../../../helpers/files/external_app_helper.dart';
import '../../../../services/network_browsing/remote_edit_session.dart';
import '../../../../services/ssh/sftp_transfer.dart';
import '../../../components/common/app_toast.dart';
import '../../../dialogs/open_with_dialog.dart';
import '../../../utils/route.dart';
import 'remote_edit_strings.dart';

/// Remote editor sessions belong to the root navigator of a window, not to
/// the tab that opened a file. Only completed saves request a modal decision.
class RemoteEditCoordinator {
  RemoteEditCoordinator(
    this.navigator, {
    this.openDefault,
    this.requestAttention,
  });

  static final _instances = Expando<RemoteEditCoordinator>();

  static RemoteEditCoordinator of(
    BuildContext context, {
    Future<bool> Function(String path)? openDefault,
    Future<void> Function()? requestAttention,
  }) {
    final navigator = Navigator.of(context, rootNavigator: true);
    return _instances[navigator] ??= RemoteEditCoordinator(
      navigator,
      openDefault: openDefault,
      requestAttention: requestAttention,
    );
  }

  final NavigatorState navigator;
  final Future<bool> Function(String path)? openDefault;
  final Future<void> Function()? requestAttention;
  final _entries = <(TransferFileSystem, String), _EditEntry>{};
  Timer? _timer;
  bool _polling = false;
  bool _promptOpen = false;
  bool _disposed = false;

  bool isEditing(TransferFileSystem fs, String path) =>
      _entries.containsKey((fs, path));

  bool canStop(TransferFileSystem fs, String path) =>
      _entries[(fs, path)]?.session.busy == false;

  Future<void> start(
    BuildContext context,
    RemoteEditSession session, {
    VoidCallback? onUploaded,
  }) async {
    if (_disposed) {
      session.dispose();
      return;
    }
    final key = (session.fs, session.remotePath);
    final existing = _entries[key];
    if (existing != null) {
      if (!identical(session, existing.session)) session.dispose();
      if (!existing.session.busy && existing.session.localFile != null) {
        await _launchEditor(existing);
        if (existing.session.paused) _announceResult(existing);
      }
      return;
    }
    final entry = _EditEntry(
      session,
      AppToast.capture(context),
      InheritedTheme.capture(from: context, to: navigator.context),
      RemoteEditStrings.of(context),
      context.tr,
      onUploaded,
    );
    _entries[key] = entry;
    await session.start();
    if (!_active(entry)) return;
    if (session.localFile == null) {
      _announceResult(entry, retry: false);
      _remove(entry);
      return;
    }
    _timer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(pollNow()),
    );
    await _launchEditor(entry);
  }

  bool _active(_EditEntry entry) =>
      !_disposed &&
      navigator.mounted &&
      identical(_entries[(entry.session.fs, entry.session.remotePath)], entry);

  void stop(TransferFileSystem fs, String path) {
    final entry = _entries[(fs, path)];
    if (entry == null || entry.session.busy) return;
    final local = entry.session.localFile;
    if (local != null) {
      entry.toast.info('${entry.strings.stoppedCopy}: ${local.path}');
    }
    _remove(entry);
  }

  void _remove(_EditEntry entry) {
    _entries.remove((entry.session.fs, entry.session.remotePath));
    entry.session.dispose();
    if (_entries.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> pollNow() async {
    if (_disposed || _polling) return;
    if (!navigator.mounted) {
      dispose();
      return;
    }
    _polling = true;
    try {
      for (final entry in _entries.values.toList()) {
        if (!_active(entry)) continue;
        final oldStatus = entry.session.status;
        await entry.session.poll();
        if (_active(entry) &&
            entry.session.paused &&
            oldStatus != entry.session.status) {
          _announceResult(entry);
        }
      }
    } finally {
      _polling = false;
    }
    unawaited(_presentNextPrompt());
  }

  Future<void> _presentNextPrompt() async {
    if (_disposed || _promptOpen || !navigator.mounted) return;
    final entry = _entries.values
        .where((e) => e.session.awaitingConfirmation && !e.session.busy)
        .firstOrNull;
    if (entry == null) return;
    _promptOpen = true;
    final session = entry.session;
    try {
      final decision = RouteUtils.showAcrylicDialog<bool>(
        context: navigator.context,
        barrierDismissible: false,
        builder: (context) => entry.themes.wrap(
          CbDialog(
            title: entry.strings.changedTitle,
            subtitle: session.remotePath,
            icon: PhosphorIconsLight.warningCircle,
            content: Text(entry.strings.confirmUpload),
            actions: [
              CbButton(
                label: entry.strings.no,
                onPressed: () => Navigator.pop(context, false),
              ),
              CbButton(
                label: entry.strings.yes,
                variant: CbButtonVariant.primary,
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ),
      );
      unawaited(_requestAttention());
      final upload = await decision;
      if (!_active(entry)) return;
      if (upload == true) {
        await session.confirmPending();
        if (_active(entry)) _announceResult(entry);
      } else {
        session.skipPending();
      }
    } catch (error) {
      if (_active(entry)) entry.toast.error(error.toString());
    } finally {
      _promptOpen = false;
    }
  }

  Future<void> _requestAttention() async {
    try {
      if (requestAttention != null) {
        await requestAttention!();
        return;
      }
      if (await windowManager.isMinimized()) await windowManager.restore();
      await windowManager.focus();
    } catch (_) {
      // The prompt remains in the application if the OS denies focus.
    }
  }

  void _announceResult(_EditEntry entry, {bool retry = true}) {
    final session = entry.session;
    if (session.status == RemoteEditStatus.synced) {
      entry.toast.success('${entry.strings.synced}: ${session.remotePath}');
      entry.onUploaded?.call();
    } else if (session.paused) {
      final message = session.status == RemoteEditStatus.conflict
          ? entry.strings.conflict
          : '${entry.tr.errorTitle}: ${session.error}';
      final local = session.localFile;
      entry.toast.show(
        local == null ? message : '$message\n${local.path}',
        icon: PhosphorIconsLight.warningCircle,
        accentColor: entry.toast.colorScheme.error,
        duration: const Duration(seconds: 8),
        actionLabel: retry && local != null ? entry.tr.retry : null,
        onAction: retry && local != null
            ? () async {
                if (!_active(entry)) return;
                await session.poll(retry: true);
                if (_active(entry)) _announceResult(entry);
              }
            : null,
      );
    }
  }

  Future<void> _launchEditor(_EditEntry entry) async {
    final file = entry.session.localFile;
    if (!_active(entry) || file == null) return;
    // Shell-open only known document types. Source scripts and unknown types
    // use the explicit application chooser instead of executing a handler.
    const safeDefault = {
      '.txt',
      '.md',
      '.log',
      '.csv',
      '.json',
      '.jsonl',
      '.yaml',
      '.yml',
      '.toml',
      '.ini',
      '.cfg',
      '.conf',
      '.xml',
      '.css',
      '.sql',
      '.doc',
      '.docx',
      '.xls',
      '.xlsx',
      '.ppt',
      '.pptx',
      '.pdf',
      '.odt',
      '.ods',
      '.odp',
      '.rtf',
      '.png',
      '.jpg',
      '.jpeg',
    };
    if (safeDefault.contains(p.extension(file.path).toLowerCase())) {
      try {
        final opened =
            await (openDefault?.call(file.path) ??
                (Platform.isWindows
                    ? ExternalAppHelper.openWithSystemDefault(file.path)
                    : OpenFilex.open(
                        file.path,
                      ).then((result) => result.type == ResultType.done)));
        if (opened) return;
      } catch (_) {}
    }
    if (!navigator.mounted || !_active(entry)) return;
    final dialogContext = navigator.context;
    if (!dialogContext.mounted) return;
    try {
      await RouteUtils.showAcrylicDialog<void>(
        context: dialogContext,
        builder: (_) => entry.themes.wrap(OpenWithDialog(filePath: file.path)),
      );
    } catch (error) {
      if (_active(entry)) entry.toast.error(error.toString());
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    for (final entry in _entries.values) {
      entry.session.dispose();
    }
    _entries.clear();
  }
}

class _EditEntry {
  const _EditEntry(
    this.session,
    this.toast,
    this.themes,
    this.strings,
    this.tr,
    this.onUploaded,
  );

  final RemoteEditSession session;
  final AppToastPresenter toast;
  final CapturedThemes themes;
  final RemoteEditStrings strings;
  final AppLocalizations tr;
  final VoidCallback? onUploaded;
}
