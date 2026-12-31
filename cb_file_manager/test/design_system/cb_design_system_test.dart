import 'dart:math' as math;

import 'package:cb_file_manager/config/theme_config.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards the properties that define the CoolBird look. These are the things
/// that silently regress when someone reaches for a Material default, so they
/// are asserted rather than left to review.
void main() {
  group('CbThemeBuilder', () {
    test('attaches CbTokens alongside any extra extensions', () {
      final theme = ThemeConfig.getLightTheme();

      expect(theme.extension<CbTokens>(), isNotNull);
      // The toast theme rides along; building the theme must not drop it.
      expect(theme.extension<AppToastThemeProbe>(), isNull);
      expect(theme.extensions.length, greaterThanOrEqualTo(2));
    });

    test('surfaceTint is transparent so M3 never tints elevation', () {
      for (final theme in [
        ThemeConfig.getLightTheme(),
        ThemeConfig.getDarkTheme(),
      ]) {
        expect(theme.colorScheme.surfaceTint, Colors.transparent);
        expect(theme.cardTheme.surfaceTintColor, Colors.transparent);
        expect(theme.appBarTheme.surfaceTintColor, Colors.transparent);
        expect(theme.dialogTheme.surfaceTintColor, Colors.transparent);
      }
    });

    test('mobile keeps hairlines on fields and floating layers', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      BorderSide sideOf(ShapeBorder? shape) =>
          shape is OutlinedBorder ? shape.side : BorderSide.none;

      for (final theme in [
        ThemeConfig.getLightTheme(),
        ThemeConfig.getDarkTheme(),
      ]) {
        final c = theme.cb.colors;
        final hairline = BorderSide(color: CbDecorations.floatingEdge(c));

        // Resting: cards, chips and buttons separate by fill, not outline.
        expect(sideOf(theme.cardTheme.shape), BorderSide.none);
        expect(theme.chipTheme.side, BorderSide.none);
        expect(theme.tabBarTheme.dividerColor, Colors.transparent);
        final outlined = theme.outlinedButtonTheme.style!;
        expect(
          outlined.side?.resolve(const {}),
          anyOf(isNull, BorderSide.none),
        );
        expect(outlined.backgroundColor!.resolve(const {}), c.fill);

        // Floating: one shared 1px edge on dialogs, menus and snackbars.
        expect(sideOf(theme.dialogTheme.shape), hairline);
        expect(sideOf(theme.popupMenuTheme.shape), hairline);
        expect(sideOf(theme.snackBarTheme.shape), hairline);
        expect(theme.menuTheme.style!.side!.resolve(const {}), hairline);

        // Inputs are hairline fields that brighten (neutrally) on focus.
        final inputs = theme.inputDecorationTheme;
        expect(inputs.enabledBorder, isA<OutlineInputBorder>());
        expect(inputs.enabledBorder!.borderSide.color, c.stroke);
        expect(inputs.focusedBorder!.borderSide.color, c.textTertiary);
        expect(inputs.errorBorder!.borderSide.color, c.status.danger);
      }
    });

    for (final platform in [
      TargetPlatform.windows,
      TargetPlatform.macOS,
      TargetPlatform.linux,
    ]) {
      test('$platform reserves form edges for focus and errors', () {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        for (final theme in [
          ThemeConfig.getLightTheme(),
          ThemeConfig.getDarkTheme(),
        ]) {
          final c = theme.cb.colors;
          final inputs = theme.inputDecorationTheme;
          expect(
            (theme.dialogTheme.shape! as OutlinedBorder).side,
            BorderSide.none,
          );
          expect(
            (theme.popupMenuTheme.shape! as OutlinedBorder).side.color,
            c.stroke,
          );
          expect(inputs.enabledBorder!.borderSide.color, Colors.transparent);
          expect(inputs.focusedBorder!.borderSide.color, c.focusRing);
          expect(inputs.focusedErrorBorder!.borderSide.color, c.status.danger);
          final icons = theme.iconButtonTheme.style!;
          expect(icons.iconColor!.resolve({}), c.icon);
          expect(icons.iconColor!.resolve({WidgetState.hovered}), c.icon);
          expect(icons.iconColor!.resolve({WidgetState.selected}), c.icon);
          expect(
            icons.iconColor!.resolve({WidgetState.disabled}),
            c.textDisabled,
          );
          expect(
            icons.side!.resolve({WidgetState.focused})!.color,
            c.focusRing,
          );
          expect(
            icons.backgroundColor!.resolve({WidgetState.selected}),
            CbDecorations.selectionFill(theme.cb),
          );
          expect(theme.popupMenuTheme.iconColor, c.icon);
          expect(theme.popupMenuTheme.iconSize, CbSizes.iconMd);
          expect(CbDecorations.fieldEdge(c, hovered: true), Colors.transparent);
          expect(
            CbDecorations.fieldEdge(c, focused: true, error: true),
            c.status.danger,
          );
          expect(
            CbDecorations.fieldEdge(c, enabled: false, focused: true),
            Colors.transparent,
          );
        }
      });
    }

    testWidgets(
      'desktop custom and Material fields share one focus edge without shifting text',
      (tester) async {
        final theme = ThemeConfig.getDarkTheme();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(body: CbTextField(placeholder: 'File name')),
          ),
        );
        final context = tester.element(find.byType(CbTextField));
        final decoration = const InputDecoration().flat(context, radius: 12);
        final box = find.descendant(
          of: find.byType(CbTextField),
          matching: find.byType(AnimatedContainer),
        );
        Color edge() =>
            ((tester.widget<AnimatedContainer>(box).decoration!
                            as BoxDecoration)
                        .border!
                    as Border)
                .top
                .color;
        final position = tester.getRect(find.byType(EditableText));
        expect(edge(), Colors.transparent);
        expect(decoration.enabledBorder!.borderSide.color, edge());
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        expect(edge(), theme.cb.colors.focusRing);
        expect(decoration.focusedBorder!.borderSide.color, edge());
        expect(tester.getRect(find.byType(EditableText)), position);
        expect(
          tester
              .widget<TextField>(find.byType(TextField))
              .decoration!
              .focusedBorder,
          InputBorder.none,
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    test('selection is neutral: no accent on selected rows, chips, tabs', () {
      for (final theme in [
        ThemeConfig.getLightTheme(),
        ThemeConfig.getDarkTheme(),
      ]) {
        final c = theme.cb.colors;
        expect(theme.listTileTheme.selectedColor, c.textPrimary);
        expect(theme.listTileTheme.selectedTileColor, c.surfaceSelected);
        expect(theme.chipTheme.selectedColor, c.surfaceSelected);
        expect(
          theme.colorScheme.primaryContainer,
          Color.alphaBlend(c.surfaceSelected, c.surface),
        );
        expect(theme.tabBarTheme.labelColor, c.textPrimary);
        final selection = CbDecorations.selectionFill(theme.cb);
        // A grey wash: equal channels, whatever the accent.
        expect(selection.r, closeTo(selection.g, 0.02));
        expect(selection.g, closeTo(selection.b, 0.02));
      }
    });

    test('the surface container ladder steps in tone, never repeats white', () {
      for (final theme in [
        ThemeConfig.getLightTheme(),
        ThemeConfig.getDarkTheme(),
      ]) {
        final s = theme.colorScheme;
        final ladder = [
          s.surfaceContainerLowest,
          s.surfaceContainerLow,
          s.surfaceContainer,
          s.surfaceContainerHigh,
          s.surfaceContainerHighest,
        ];
        // Each step must be distinguishable from the one below it; flat cards
        // painted from this ladder have no outline to fall back on.
        for (var i = 1; i < ladder.length; i++) {
          expect(ladder[i], isNot(ladder[i - 1]), reason: 'step $i');
        }
      }
    });

    test('ink splash is disabled', () {
      final theme = ThemeConfig.getLightTheme();
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.splashColor, Colors.transparent);
      expect(theme.highlightColor, Colors.transparent);
    });

    test('the primary colour is the accent itself, not a tonal derivative', () {
      // `ColorScheme.fromSeed` would shift the seed's hue and chroma; the
      // whole point of the hand-built scheme is that it does not.
      for (final accent in AppAccentColor.values) {
        final expected = ThemeConfig.getAccentSeedColor(accent);
        final theme = ThemeConfig.getLightTheme(accentColor: accent);
        expect(
          theme.colorScheme.primary,
          expected,
          reason: '$accent should reach the theme unmodified',
        );
      }
    });

    test('body text uses the CoolBird 13px ramp, not Material 14px', () {
      final theme = ThemeConfig.getLightTheme();
      expect(theme.textTheme.bodyMedium!.fontSize, 13);
    });

    test('type is the bundled Inter, not a platform font stack', () {
      final theme = ThemeConfig.getLightTheme();
      expect(theme.textTheme.bodyMedium!.fontFamily, CbTypography.uiFamily);
      expect(theme.textTheme.headlineMedium!.fontFamily, CbTypography.uiFamily);
      expect(CbTypography.mono.fontFamily, CbTypography.monoFamily);
    });

    test('accent text colour stays legible on light surfaces', () {
      // Pale accents (yellow, lime) are the risk case: their base colour is
      // unreadable as text on white, so the ramp darkens the text variant.
      for (final accent in AppAccentColor.values) {
        final tokens = ThemeConfig.getLightTheme(accentColor: accent).cb;
        final ratio = _contrastRatio(
          tokens.colors.accent.text,
          tokens.colors.surface,
        );
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '$accent accent text should meet WCAG AA on surface',
        );
      }
    });

    test('filled controls contrast with their own foreground', () {
      for (final accent in AppAccentColor.values) {
        for (final brightness in Brightness.values) {
          final ramp = CbAccentRamp.from(
            ThemeConfig.getAccentSeedColor(accent),
            brightness,
          );
          expect(
            _contrastRatio(ramp.onBase, ramp.base),
            greaterThanOrEqualTo(3.0),
            reason: '$accent/$brightness label on a filled control',
          );
        }
      }
    });

    test('checkboxes and radios are flat fills, never outlined', () {
      const stateSets = <Set<WidgetState>>[
        {},
        {WidgetState.hovered},
        {WidgetState.selected},
        {WidgetState.selected, WidgetState.hovered},
      ];

      for (final theme in [
        ThemeConfig.getLightTheme(),
        ThemeConfig.getDarkTheme(),
      ]) {
        final c = theme.cb.colors;
        final checkbox = theme.checkboxTheme;
        final radio = theme.radioTheme;

        // A plain BorderSide would only cover the unselected state; Material
        // brings back its own ring once the control is on.
        for (final states in stateSets) {
          expect(
            WidgetStateProperty.resolveAs<BorderSide?>(checkbox.side, states),
            BorderSide.none,
            reason: 'checkbox side in $states',
          );
          expect(
            WidgetStateProperty.resolveAs<BorderSide?>(radio.side, states),
            BorderSide.none,
            reason: 'radio side in $states',
          );
        }

        // Off is a visible fill rather than an empty outline; on is the
        // accent disc — the dot on it is the on-accent ink, not the accent.
        expect(
          checkbox.fillColor!.resolve(const {}),
          isNot(Colors.transparent),
        );
        expect(radio.backgroundColor!.resolve(const {}), c.fillPressed);
        expect(
          radio.backgroundColor!.resolve(const {WidgetState.selected}),
          c.accent.base,
        );
        expect(
          radio.fillColor!.resolve(const {WidgetState.selected}),
          c.accent.onBase,
        );
      }
    });
  });

  group('CbDecorations.selectionFill', () {
    // Measured as perceptual distance (ΔE) from the canvas rather than
    // luminance contrast: a pale yellow wash is lighter than the grey hover
    // fill yet far easier to spot, and contrast alone would call it fainter.
    // The old opaque `accent.tintStrong` managed only ~1.5× hover with the
    // default blue, which is what made selected items hard to find.
    test('selection stands at least twice as far off the canvas as hover', () {
      for (final accent in AppAccentColor.values) {
        for (final brightness in Brightness.values) {
          final tokens = CbTokens.of(
            brightness,
            ThemeConfig.getAccentSeedColor(accent),
          );
          final canvas = tokens.colors.canvas;
          double offset(Color fill) =>
              _deltaE(Color.alphaBlend(fill, canvas), canvas);

          final hover = offset(tokens.colors.fillHover);
          final selected = offset(CbDecorations.selectionFill(tokens));
          final selectedHover = offset(
            CbDecorations.selectionFill(tokens, hovered: true),
          );

          expect(
            selected,
            greaterThanOrEqualTo(hover * 2),
            reason: '$accent/$brightness selected vs hovered item',
          );
          expect(
            selectedHover,
            greaterThan(selected),
            reason: '$accent/$brightness hovering a selected item',
          );
        }
      }
    });
  });

  group('CbTokens', () {
    test('lerp interpolates colours and snaps brightness at the midpoint', () {
      final light = CbTokens.of(Brightness.light, const Color(0xFF0078D4));
      final dark = CbTokens.of(Brightness.dark, const Color(0xFF0078D4));

      final mid = light.lerp(dark, 0.5);
      expect(mid.brightness, Brightness.dark);
      expect(
        mid.colors.surface,
        Color.lerp(light.colors.surface, dark.colors.surface, 0.5),
      );

      expect(light.lerp(dark, 0.0).colors.surface, light.colors.surface);
      expect(light.lerp(dark, 1.0).colors.surface, dark.colors.surface);
    });

    testWidgets('context.cb falls back instead of throwing when unwired', (
      tester,
    ) async {
      late CbTokens seen;
      await tester.pumpWidget(
        MaterialApp(
          // Deliberately a bare theme with no CbTokens extension.
          theme: ThemeData(useMaterial3: true),
          home: Builder(
            builder: (context) {
              seen = context.cb;
              return const SizedBox();
            },
          ),
        ),
      );

      expect(seen, same(CbTokens.fallback));
    });
  });

  group('CbButton', () {
    Widget host(Widget child) => MaterialApp(
      theme: ThemeConfig.getLightTheme(),
      home: Scaffold(body: Center(child: child)),
    );

    testWidgets('fires onPressed and honours the token control height', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(CbButton(label: 'Delete', onPressed: () => taps++)),
      );

      await tester.tap(find.text('Delete'));
      expect(taps, 1);

      final size = tester.getSize(find.byType(CbButton));
      expect(size.height, CbSizes.controlMd);
    });

    testWidgets('a null onPressed makes the button inert', (tester) async {
      await tester.pumpWidget(
        host(const CbButton(label: 'Delete', onPressed: null)),
      );

      await tester.tap(find.text('Delete'));
      await tester.pump();
      // Nothing to assert beyond "did not throw and did not call back" — the
      // callback is null, so reaching the tap handler at all would crash.
      expect(find.byType(CbButton), findsOneWidget);
    });

    testWidgets('an optional outline keeps the same button size', (
      tester,
    ) async {
      Widget button({bool outlined = false}) =>
          CbButton(label: 'Manage', onPressed: () {}, outlined: outlined);

      final finder = find.byType(CbButton);
      final animation = find.descendant(
        of: finder,
        matching: find.byType(AnimatedContainer),
      );
      await tester.pumpWidget(host(button()));
      final size = tester.getSize(finder);
      expect(
        tester.widget<AnimatedContainer>(animation).foregroundDecoration,
        isNull,
      );

      await tester.pumpWidget(host(button(outlined: true)));
      await tester.pumpAndSettle();
      final outline =
          tester.widget<AnimatedContainer>(animation).foregroundDecoration
              as BoxDecoration;
      expect(outline.border, isNotNull);
      expect(tester.getSize(finder), size);
    });

    testWidgets('loading blocks presses and shows a spinner', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          CbButton(label: 'Scanning', loading: true, onPressed: () => taps++),
        ),
      );

      await tester.tap(find.text('Scanning'));
      await tester.pump();

      expect(taps, 0);
      expect(find.byType(CbLoadingText), findsOneWidget);
    });

    testWidgets('icon-only buttons are square and expose their tooltip', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          CbButton.icon(icon: Icons.close, tooltip: 'Close', onPressed: () {}),
        ),
      );

      final size = tester.getSize(find.byType(CbButton));
      expect(size.width, size.height);
      expect(find.byTooltip('Close'), findsOneWidget);
    });

    testWidgets('desktop neutral buttons share the toolbar icon color', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        final theme = CbThemeBuilder.build(
          brightness: brightness,
          accent: Colors.teal,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Row(
                children: [
                  IconButton(icon: const Icon(Icons.search), onPressed: () {}),
                  CbButton(
                    label: 'Open',
                    icon: Icons.folder_open,
                    onPressed: () {},
                  ),
                  CbButton.icon(
                    icon: Icons.close,
                    tooltip: 'Close',
                    onPressed: () {},
                  ),
                  CbButton(
                    label: 'Add',
                    icon: Icons.add,
                    variant: CbButtonVariant.primary,
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final glyph in [Icons.search, Icons.folder_open, Icons.close]) {
          final icon = find.byIcon(glyph);
          final widget = tester.widget<Icon>(icon);
          expect(
            widget.color ?? IconTheme.of(tester.element(icon)).color,
            theme.cb.colors.icon,
          );
        }
        expect(
          tester.widget<Icon>(find.byIcon(Icons.add)).color,
          theme.cb.colors.accent.onBase,
        );
      }
    }, variant: const TargetPlatformVariant({TargetPlatform.windows}));
  });

  group('CbExpander', () {
    Widget host(Widget child) => MaterialApp(
      theme: ThemeConfig.getLightTheme(),
      home: Scaffold(body: child),
    );

    testWidgets('discloses its children on tap and builds none collapsed', (
      tester,
    ) async {
      final changes = <bool>[];
      await tester.pumpWidget(
        host(
          CbExpander(
            title: const Text('Theme'),
            onExpansionChanged: changes.add,
            children: const [Text('Inside')],
          ),
        ),
      );
      expect(find.text('Inside'), findsNothing);

      await tester.tap(find.text('Theme'));
      await tester.pumpAndSettle();
      expect(find.text('Inside'), findsOneWidget);

      await tester.tap(find.text('Theme'));
      await tester.pumpAndSettle();
      expect(find.text('Inside'), findsNothing);
      expect(changes, [true, false]);
    });

    testWidgets('follows a stored state its parent passes back in', (
      tester,
    ) async {
      var expanded = false;
      late StateSetter setOuter;
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) {
              setOuter = setState;
              return CbExpander(
                title: const Text('Drives'),
                expanded: expanded,
                children: const [Text('C:')],
              );
            },
          ),
        ),
      );
      expect(find.text('C:'), findsNothing);

      setOuter(() => expanded = true);
      await tester.pumpAndSettle();
      expect(find.text('C:'), findsOneWidget);
    });

    testWidgets('a trailing switch works without toggling the expander', (
      tester,
    ) async {
      bool? switched;
      await tester.pumpWidget(
        host(
          CbExpander(
            title: const Text('Cloud Sync'),
            trailing: Switch(value: false, onChanged: (v) => switched = v),
            children: const [Text('Inside')],
          ),
        ),
      );

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(switched, isTrue);
      expect(find.text('Inside'), findsNothing);
    });
  });

  group('CbSafePageTransitionsBuilder', () {
    const pageKey = Key('page');

    // 24 logical px of status bar, 48 of navigation bar.
    void edgeToEdgePhone(WidgetTester tester) {
      tester.view.devicePixelRatio = 3.0;
      tester.view.padding = const FakeViewPadding(top: 72, bottom: 144);
      addTearDown(tester.view.reset);
    }

    Widget page() => const SizedBox.expand(key: pageKey);

    testWidgets('keeps a phone page clear of the system bars, once', (
      tester,
    ) async {
      edgeToEdgePhone(tester);
      late EdgeInsets innerPadding;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeConfig.getLightTheme(),
          home: Builder(
            builder: (context) {
              innerPadding = MediaQuery.paddingOf(context);
              return page();
            },
          ),
        ),
      );

      final rect = tester.getRect(find.byKey(pageKey));
      expect(rect.top, 24);
      expect(tester.view.physicalSize.height / 3.0 - rect.bottom, 48);
      // Consumed, so a page's own SafeArea does not pad a second time.
      expect(innerPadding, EdgeInsets.zero);
    });

    testWidgets('a full-bleed route is drawn under the bars', (tester) async {
      edgeToEdgePhone(tester);
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeConfig.getLightTheme(),
          navigatorKey: navigatorKey,
          home: const SizedBox.shrink(),
        ),
      );

      navigatorKey.currentState!.push(
        CbFullBleedPageRoute<void>(builder: (_) => page()),
      );
      await tester.pumpAndSettle();

      expect(tester.getRect(find.byKey(pageKey)).top, 0);
    });

    testWidgets('leaves desktop pages alone', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        edgeToEdgePhone(tester);
        await tester.pumpWidget(
          MaterialApp(theme: ThemeConfig.getLightTheme(), home: page()),
        );

        expect(tester.getRect(find.byKey(pageKey)).top, 0);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('CbSurface', () {
    testWidgets('a flat surface casts no shadow; an overlay does', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeConfig.getLightTheme(),
          home: const Scaffold(
            body: Column(
              children: [
                CbSurface(
                  key: Key('flat'),
                  level: CbSurfaceLevel.flat,
                  child: SizedBox(width: 40, height: 40),
                ),
                CbSurface(
                  key: Key('overlay'),
                  level: CbSurfaceLevel.overlay,
                  child: SizedBox(width: 40, height: 40),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      BoxDecoration decorationOf(String key) {
        final container = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(AnimatedContainer),
          ),
        );
        return container.decoration! as BoxDecoration;
      }

      expect(decorationOf('flat').boxShadow, isEmpty);
      expect(decorationOf('overlay').boxShadow, isNotEmpty);
    });
  });
}

/// Relative luminance contrast per WCAG 2.1.
double _contrastRatio(Color foreground, Color background) {
  final a = _relativeLuminance(foreground);
  final b = _relativeLuminance(background);
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}

double _relativeLuminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// CIE76 colour difference: how far apart two colours look, whatever their
/// hue.
double _deltaE(Color a, Color b) {
  final (l1, a1, b1) = _lab(a);
  final (l2, a2, b2) = _lab(b);
  return math.sqrt(
    math.pow(l1 - l2, 2) + math.pow(a1 - a2, 2) + math.pow(b1 - b2, 2),
  );
}

/// CIE L*a*b* (D65) of an sRGB colour.
(double, double, double) _lab(Color color) {
  double linear(double value) => value <= 0.04045
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  final r = linear(color.r);
  final g = linear(color.g);
  final b = linear(color.b);
  final x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047;
  final y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  final z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883;
  double f(double t) =>
      t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
  final fx = f(x);
  final fy = f(y);
  final fz = f(z);
  return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz));
}

/// A probe type that is never registered — used to assert that
/// `extension<T>()` returns null for extensions the theme does not carry.
class AppToastThemeProbe extends ThemeExtension<AppToastThemeProbe> {
  const AppToastThemeProbe();

  @override
  ThemeExtension<AppToastThemeProbe> copyWith() => this;

  @override
  ThemeExtension<AppToastThemeProbe> lerp(
    ThemeExtension<AppToastThemeProbe>? other,
    double t,
  ) => this;
}
