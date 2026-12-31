import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/languages/app_localizations.dart';
import '../../../config/translation_helper.dart';
import '../../../design_system/cb_design_system.dart';
import '../../../services/permission_state_service.dart';

/// Asks for the access browsing needs. Permissions only one feature uses, such
/// as installing APKs, are left to the system prompt when that feature runs.
class PermissionExplainerScreen extends StatefulWidget {
  static const skippedKey = 'permission_onboarding_skipped_v1';

  final PermissionStateService? service;

  const PermissionExplainerScreen({super.key, this.service});

  static Future<void> showIfNeeded(
    BuildContext context, {
    PermissionStateService? service,
  }) async {
    final permissions = service ?? PermissionStateService.instance;
    if (await permissions.hasFileAccess()) return;
    // macOS opens most folders without Full Disk Access, so "Not now" is a
    // lasting answer there. Settings can still bring this page back.
    final canSkipForGood = defaultTargetPlatform == TargetPlatform.macOS;
    final preferences = await SharedPreferences.getInstance();
    if (canSkipForGood && preferences.getBool(skippedKey) == true) return;
    if (!context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PermissionExplainerScreen(service: service),
      ),
    );
    if (canSkipForGood && !await permissions.hasFileAccess()) {
      await preferences.setBool(skippedKey, true);
    }
  }

  @override
  State<PermissionExplainerScreen> createState() =>
      _PermissionExplainerScreenState();
}

class _PermissionExplainerScreenState extends State<PermissionExplainerScreen>
    with WidgetsBindingObserver {
  late final _service = widget.service ?? PermissionStateService.instance;
  // Null until the first check finishes.
  bool? _hasFileAccess;
  bool _hasNotifications = false;

  final bool _isMacos = defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Access granted in a settings app only shows up once the user is back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final files = await _service.hasFileAccess();
    // permission_handler has no macOS implementation.
    final notifications =
        !_isMacos && await _service.hasNotificationsPermission();
    if (!mounted) return;
    setState(() {
      _hasFileAccess = files;
      _hasNotifications = notifications;
    });
  }

  Future<void> _requestFileAccess() async {
    await _service.requestFileAccess(context.tr);
    await _refresh();
  }

  Future<void> _requestNotifications() async {
    await _service.requestNotifications();
    await _refresh();
  }

  Widget _fileAccessTile(AppLocalizations l10n, bool granted) {
    final (title, description) = switch (defaultTargetPlatform) {
      TargetPlatform.macOS => (
        l10n.fullDiskAccessPermission,
        l10n.fullDiskAccessDescription,
      ),
      TargetPlatform.iOS => (
        l10n.storagePhotosPermission,
        l10n.storagePhotosDescription,
      ),
      _ => (l10n.allFilesAccessPermission, l10n.allFilesAccessDescription),
    };
    return _PermissionTile(
      title: title,
      description: description,
      granted: granted,
      requestVariant: CbButtonVariant.primary,
      requestLabel: _isMacos ? l10n.openSystemSettings : l10n.grantPermission,
      onRequest: _requestFileAccess,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.tr;
    final hasFileAccess = _hasFileAccess;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor.withValues(alpha: 1),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: hasFileAccess == null
                ? const Center(child: CbLoadingText())
                : Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Icon(
                                  PhosphorIconsLight.shieldCheck,
                                  size: 48,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  l10n.permissionOnboardingTitle,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  l10n.permissionsDescription,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyLarge,
                                ),
                                const SizedBox(height: 24),
                                _fileAccessTile(l10n, hasFileAccess),
                                if (!_isMacos) ...[
                                  const SizedBox(height: 12),
                                  _PermissionTile(
                                    title: l10n.notificationsPermission,
                                    description: l10n.notificationsDescription,
                                    granted: _hasNotifications,
                                    requestVariant: CbButtonVariant.secondary,
                                    requestLabel: l10n.grantPermission,
                                    onRequest: _requestNotifications,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        child: CbButton(
                          label: hasFileAccess
                              ? l10n.themeOnboardingContinue
                              : l10n.defaultFileManagerOnboardingLater,
                          variant: hasFileAccess
                              ? CbButtonVariant.primary
                              : CbButtonVariant.secondary,
                          size: CbButtonSize.lg,
                          expand: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final String title;
  final String description;
  final bool granted;
  final String requestLabel;
  final CbButtonVariant requestVariant;
  final VoidCallback onRequest;

  const _PermissionTile({
    required this.title,
    required this.description,
    required this.granted,
    required this.requestLabel,
    required this.requestVariant,
    required this.onRequest,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: CbRadii.lgAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(description, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            if (granted)
              Row(
                children: [
                  Icon(
                    PhosphorIconsLight.checkCircle,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(context.tr.granted),
                ],
              )
            else
              CbButton(
                label: requestLabel,
                variant: requestVariant,
                onPressed: onRequest,
              ),
          ],
        ),
      ),
    );
  }
}
