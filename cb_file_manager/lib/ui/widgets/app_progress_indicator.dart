import 'package:cb_file_manager/design_system/primitives/cb_loading_text.dart';

import 'package:material_ui/material_ui.dart';

/// Custom progress indicator widget used throughout the app
/// Provides consistent styling and animations
class AppProgressIndicator extends StatelessWidget {
  final double? height;
  final Color? backgroundColor;
  final Color? valueColor;
  final BorderRadius? borderRadius;
  final bool showGlow;
  final double? value; // Add this to support determinate progress

  const AppProgressIndicator({
    super.key,
    this.height = 3.0,
    this.backgroundColor,
    this.valueColor,
    this.borderRadius,
    this.showGlow = true,
    this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final effectiveBackgroundColor =
        backgroundColor ??
        colorScheme.surfaceContainerHighest.withValues(alpha: 0.3);
    final effectiveValueColor = valueColor ?? colorScheme.primary;
    final effectiveBorderRadius =
        borderRadius ?? BorderRadius.circular(height! / 2);

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: effectiveBackgroundColor,
        borderRadius: effectiveBorderRadius,
      ),
      child: ClipRRect(
        borderRadius: effectiveBorderRadius,
        child: Stack(
          children: [
            LinearProgressIndicator(
              value: value,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation<Color>(effectiveValueColor),
              minHeight: height,
            ),
            if (showGlow)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                decoration: BoxDecoration(
                  borderRadius: effectiveBorderRadius,
                  boxShadow: const [],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Compact loading marker for existing inline activity slots. The text sweep
/// uses the same design-system implementation as full loading labels.
class AppWaveLoader extends StatelessWidget {
  final double size;
  final Color? color;

  const AppWaveLoader({super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CbLoadingText(compact: true, highlightColor: color),
  );
}
