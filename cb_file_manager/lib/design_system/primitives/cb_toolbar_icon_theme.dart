import 'package:material_ui/material_ui.dart';

import '../cb_tokens.dart';
import '../tokens/cb_geometry_tokens.dart';
import 'cb_decorations.dart';

/// Gives desktop command bars a uniform target while letting other icon
/// buttons keep the size appropriate to their layout.
class CbToolbarIconTheme extends StatelessWidget {
  const CbToolbarIconTheme({super.key, required this.child});

  final Widget child;

  static ButtonStyle desktopStyle(CbTokens tokens) {
    final c = tokens.colors;
    return ButtonStyle(
      iconColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) ? c.textDisabled : c.icon,
      ),
      iconSize: const WidgetStatePropertyAll(CbSizes.iconMd),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.transparent;
        if (states.contains(WidgetState.selected)) {
          return _selectionFill(tokens, states);
        }
        if (states.contains(WidgetState.pressed)) return c.surfacePressed;
        if (states.contains(WidgetState.hovered)) return c.surfaceHover;
        return Colors.transparent;
      }),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: CbRadii.buttonAll),
      ),
      padding: const WidgetStatePropertyAll(EdgeInsets.all(CbSpacing.xs)),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: c.focusRing)
            : BorderSide.none,
      ),
    );
  }

  /// Popup menu triggers have no selected property. Paint their active fill
  /// using the same state recipe as a toggle button.
  static ButtonStyle activeMenuStyle(BuildContext context) {
    final tokens = context.cb;
    return ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.transparent
            : _selectionFill(tokens, states),
      ),
    );
  }

  static Color _selectionFill(CbTokens tokens, Set<WidgetState> states) =>
      CbDecorations.selectionFill(
        tokens,
        hovered:
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed),
      );

  @override
  Widget build(BuildContext context) {
    final tokens = context.cb;
    return IconTheme.merge(
      data: IconThemeData(color: tokens.colors.icon, size: CbSizes.iconMd),
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: desktopStyle(tokens).copyWith(
            fixedSize: const WidgetStatePropertyAll(
              Size.square(CbSizes.controlLg),
            ),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        child: child,
      ),
    );
  }
}
