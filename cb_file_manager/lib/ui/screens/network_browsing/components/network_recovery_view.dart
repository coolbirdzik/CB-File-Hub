import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../config/languages/app_localizations.dart';
import '../../../../design_system/primitives/cb_button.dart';

/// Recovery stays usable even in a short window or with a long server error.
class NetworkRecoveryView extends StatefulWidget {
  final String path;
  final String errorMessage;
  final VoidCallback onRetry;
  final VoidCallback onConnections;
  final VoidCallback onHome;

  const NetworkRecoveryView({
    super.key,
    required this.path,
    required this.errorMessage,
    required this.onRetry,
    required this.onConnections,
    required this.onHome,
  });

  /// How long Try again shows it is working. An attempt that fails at once
  /// returns the same screen, which would otherwise look like a dead button.
  static const retryFeedback = Duration(milliseconds: 700);

  @override
  State<NetworkRecoveryView> createState() => _NetworkRecoveryViewState();
}

class _NetworkRecoveryViewState extends State<NetworkRecoveryView> {
  Timer? _retryFeedback;

  @override
  void dispose() {
    _retryFeedback?.cancel();
    super.dispose();
  }

  void _retry() {
    setState(() {
      _retryFeedback = Timer(NetworkRecoveryView.retryFeedback, () {
        if (mounted) setState(() => _retryFeedback = null);
      });
    });
    widget.onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.path;
    final errorMessage = widget.errorMessage;
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                PhosphorIconsLight.wifiSlash,
                size: 36,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.cannotOpenNetworkPath,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(path, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Text(
                l10n.networkErrorPersistsHint,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  CbButton(
                    label: l10n.networkConnections,
                    icon: PhosphorIconsLight.plugs,
                    variant: CbButtonVariant.primary,
                    onPressed: widget.onConnections,
                  ),
                  CbButton(
                    label: l10n.tryAgain,
                    icon: PhosphorIconsLight.arrowClockwise,
                    loading: _retryFeedback != null,
                    onPressed: _retry,
                  ),
                  CbButton(
                    label: l10n.home,
                    icon: PhosphorIconsLight.house,
                    variant: CbButtonVariant.ghost,
                    onPressed: widget.onHome,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                errorMessage,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
