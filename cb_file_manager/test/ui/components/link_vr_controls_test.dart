import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:cb_file_manager/ui/components/common/link_vr_controls.dart';
import 'package:cb_file_manager/ui/components/common/link_vr_mode_button.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('video window opens one complete VR remote without a tab bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1172, 1040);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final panel = LinkVrPanel.instance;
    addTearDown(() {
      panel.stop();
      panel.setMode(const LinkVrVideoMode());
    });
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: key, home: const SizedBox()),
    );
    panel.debugHandleLine('state\tvideo');
    panel.setMode(const LinkVrVideoMode(stereo: QuestVrStereo.sideBySide));
    LinkVrRemoteScreen.show(key.currentState!);
    LinkVrRemoteScreen.show(key.currentState!);
    await tester.pumpAndSettle();
    expect(
      find.byType(LinkVrRemoteScreen, skipOffstage: false),
      findsOneWidget,
    );
    for (final label in [
      'Subtitles follow your view',
      'Shape',
      '3D',
      '3D frame',
      'Swap eyes',
      'Aspect ratio',
      'Video screen',
      'Size',
      'Distance',
      'Height',
      'Curved screen',
      'Surroundings',
      'Cinema',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Half'));
    await tester.pumpAndSettle();
    expect(panel.mode.stereoSize, LinkVrStereoSize.half);
    await tester.tap(find.text('Swap eyes'));
    await tester.pumpAndSettle();
    expect(panel.mode.swapEyes, isTrue);
    await tester.tap(find.text('21:9'));
    await tester.pumpAndSettle();
    expect(panel.mode.aspect, closeTo(21 / 9, .001));
    panel.debugHandleLine('controls\t1');
    key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Above remote')),
      ),
    );
    await tester.pumpAndSettle();
    panel.debugHandleLine('back');
    await tester.pumpAndSettle();
    expect(find.text('Above remote'), findsNothing);
    expect(panel.controlsShown, isTrue);
    panel.debugHandleLine('back');
    await tester.pumpAndSettle();
    expect(panel.controlsShown, isFalse);
    expect(panel.state, LinkVrPanelState.video);
    panel.stop();
    await tester.pumpAndSettle();
    expect(find.byType(LinkVrRemoteScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // The remote shows in the headset at the app window's size; it must lay
  // out without overflow from a small window up.
  for (final size in const [Size(800, 600), Size(1600, 900)]) {
    testWidgets('remote lays out every mode at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final panel = LinkVrPanel.instance;
      addTearDown(() => panel.setMode(const LinkVrVideoMode()));

      await tester.pumpWidget(const MaterialApp(home: LinkVrRemoteScreen()));
      expect(find.text('Playing in the headset'), findsOneWidget);
      expect(find.text('Aspect ratio'), findsOneWidget);
      expect(find.text('Swap eyes'), findsNothing);

      panel.setMode(
        const LinkVrVideoMode(
          stereo: QuestVrStereo.sideBySide,
          stereoSize: LinkVrStereoSize.half,
        ),
      );
      await tester.pump();
      expect(find.text('Swap eyes'), findsOneWidget);
      expect(find.text('3D frame'), findsOneWidget);

      panel.setMode(
        const LinkVrVideoMode(
          projection: QuestVrProjection.sphere180,
          stereo: QuestVrStereo.topBottom,
        ),
      );
      await tester.pump();
      expect(find.text('3D frame'), findsNothing);
      expect(find.text('Aspect ratio'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('choosing a shape changes the mode', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final panel = LinkVrPanel.instance;
    addTearDown(() => panel.setMode(const LinkVrVideoMode()));

    await tester.pumpWidget(const MaterialApp(home: LinkVrRemoteScreen()));
    for (final icon in [
      PhosphorIconsLight.monitor,
      PhosphorIconsLight.circleHalf,
      PhosphorIconsLight.globe,
      PhosphorIconsLight.rectangle,
      PhosphorIconsLight.columns,
      PhosphorIconsLight.rows,
    ]) {
      expect(find.byIcon(icon), findsWidgets);
    }
    await tester.tap(find.text('360°'));
    await tester.pump();
    expect(panel.mode.projection, QuestVrProjection.sphere360);
    await tester.tap(find.text('Top / bottom'));
    await tester.pump();
    expect(panel.mode.stereo, QuestVrStereo.topBottom);
  });

  testWidgets('settings dialog shows surroundings and screen size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? leave;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async =>
                  leave = await showLinkVrSettingsDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Surroundings'), findsOneWidget);
    expect(find.text('Sunset lake'), findsOneWidget);
    expect(find.text('File browser screen'), findsOneWidget);
    expect(find.text('2.60 m'), findsOneWidget); // LinkVrScreen.panelDefault
    // Not closed from outside: a double pull on the headset button would.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('File browser screen'), findsOneWidget);
    await tester.tap(find.text('Leave VR mode'));
    await tester.pumpAndSettle();
    expect(leave, isTrue);
  });

  group('surroundings picker', () {
    final panel = LinkVrPanel.instance;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      panel.debugHandleLine('state\tpanel');
    });

    tearDown(panel.stop);

    testWidgets('B pops the tab route then one folder, stopping at the root', (
      tester,
    ) async {
      final tabs = TabManagerBloc()..add(AddTab(path: '/first'));
      addTearDown(tabs.close);
      await tester.pump();
      final tab = tabs.state.activeTab!;
      tabs.add(UpdateTabPath(tab.id, '/second'));
      await tester.pump();
      var rootBack = 0;
      await tester.pumpWidget(
        BlocProvider.value(
          value: tabs,
          child: MaterialApp(
            home: PopScope(
              canPop: false,
              onPopInvokedWithResult: (_, _) => rootBack++,
              child: Scaffold(
                body: Column(
                  children: [
                    const LinkVrModeButton(),
                    Expanded(
                      child: Navigator(
                        key: tab.navigatorKey,
                        onGenerateRoute: (_) => MaterialPageRoute<void>(
                          builder: (_) => const Text('Files'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      tab.navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('Preview')),
      );
      await tester.pumpAndSettle();
      panel.debugHandleLine('back');
      await tester.pumpAndSettle();
      expect(find.text('Files'), findsOneWidget);
      expect(tabs.state.activeTab!.path, '/second');
      panel.debugHandleLine('back');
      await tester.pumpAndSettle();
      expect(tabs.state.activeTab!.path, '/first');
      panel.debugHandleLine('back');
      await tester.pumpAndSettle();
      expect(rootBack, 0);
      expect(panel.state, LinkVrPanelState.panel);
    });

    testWidgets('the remote and native caption mode stay in sync', (
      tester,
    ) async {
      panel.debugHandleLine('state\tvideo');
      await tester.pumpWidget(const MaterialApp(home: LinkVrRemoteScreen()));
      await tester.tap(find.text('Subtitles follow your view'));
      await tester.pumpAndSettle();
      expect(panel.settings.followCaptions, isFalse);
      panel.debugHandleLine('caption-follow\tinvalid');
      expect(panel.settings.followCaptions, isFalse);
      panel.debugHandleLine('caption-follow\t1');
      await tester.pump(const Duration(seconds: 1));
      expect(panel.settings.followCaptions, isTrue);
    });

    Future<void> openPicker(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => toggleLinkVrSurroundingsPicker(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // Past the time it ignores taps (a double pull on its button).
      await tester.pump(const Duration(seconds: 1));
    }

    // The picker fills the app window, which shows in the headset at its
    // own size; every tile must fit from a small window up.
    for (final size in const [Size(800, 600), Size(1600, 900)]) {
      testWidgets('shows all surroundings at $size', (tester) async {
        await openPicker(tester, size);
        expect(find.text('Choose surroundings'), findsOneWidget);
        for (final label in ['Black', 'Sunset lake', 'Passthrough']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(
          find.byWidgetPredicate(
            (widget) => widget is Image && widget.image is AssetImage,
          ),
          findsNWidgets(LinkVrEnvironment.values.length),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('says why passthrough is black when it is unavailable', (
      tester,
    ) async {
      final before = panel.settings.environment;
      addTearDown(() {
        panel.setEnvironment(before);
        panel.debugHandleLine('passthrough\t1');
      });
      final hint = find.textContaining('Passthrough is not available');
      panel.setEnvironment(LinkVrEnvironment.passthrough);
      await openPicker(tester, const Size(800, 600));
      expect(hint, findsNothing);
      panel.debugHandleLine('passthrough\t0');
      await tester.pumpAndSettle();
      expect(hint, findsOneWidget);
      expect(tester.takeException(), isNull);
      panel.setEnvironment(LinkVrEnvironment.none);
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
      // Let the settings save run.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('picking a tile changes the surroundings and stays open', (
      tester,
    ) async {
      final before = panel.settings.environment;
      addTearDown(() => panel.setEnvironment(before));
      final target = before == LinkVrEnvironment.sunset
          ? LinkVrEnvironment.beach
          : LinkVrEnvironment.sunset;
      await openPicker(tester, const Size(1280, 800));
      // The tile, not its label: the ink layer lies on top of the label.
      await tester.tap(
        find
            .ancestor(
              of: find.text(
                target == LinkVrEnvironment.sunset ? 'Sunset lake' : 'Beach',
              ),
              matching: find.byType(Semantics),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(panel.settings.environment, target);
      expect(find.text('Choose surroundings'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Choose surroundings'), findsNothing);
      // Let the settings save run.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the stick click toggles it and leaving VR closes it', (
      tester,
    ) async {
      await openPicker(tester, const Size(1280, 800));
      expect(find.text('Choose surroundings'), findsOneWidget);
      toggleLinkVrSurroundingsPicker(
        tester.element(find.text('open', skipOffstage: false)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose surroundings'), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      panel.debugHandleLine('state\tvideo');
      await tester.pumpAndSettle();
      expect(find.text('Choose surroundings'), findsNothing);
    });

    testWidgets('the stick click line opens and closes it from the toolbar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: LinkVrModeButton())),
      );
      await tester.pumpAndSettle();
      panel.debugHandleLine('surroundings');
      await tester.pumpAndSettle();
      expect(find.text('Choose surroundings'), findsOneWidget);
      panel.debugHandleLine('surroundings');
      await tester.pumpAndSettle();
      expect(find.text('Choose surroundings'), findsNothing);
    });

    testWidgets('the VR button menu opens the picker and leaves VR mode', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: LinkVrModeButton())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIconsLight.virtualReality), findsOneWidget);

      await tester.tap(find.byIcon(PhosphorIconsLight.virtualReality));
      await tester.pumpAndSettle();
      expect(find.text('VR settings'), findsOneWidget);
      expect(find.text('Recenter'), findsOneWidget);
      // A double pull's second click must not close the menu.
      expect(panel.suppressOpen, isTrue);
      await tester.tap(find.text('Choose surroundings'));
      await tester.pumpAndSettle();
      expect(panel.suppressOpen, isTrue); // still, for a late `open`
      await tester.pump(const Duration(seconds: 1));
      expect(panel.suppressOpen, isFalse);
      expect(find.text('Choose surroundings'), findsOneWidget); // the title
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(PhosphorIconsLight.virtualReality));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave VR mode'));
      await tester.pumpAndSettle();
      expect(panel.state, LinkVrPanelState.off);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a tap right after opening picks nothing', (tester) async {
      final before = panel.settings.environment;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => toggleLinkVrSurroundingsPicker(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final other = before == LinkVrEnvironment.beach
          ? LinkVrEnvironment.sunset
          : LinkVrEnvironment.beach;
      await tester.tap(
        find
            .ancestor(
              of: find.text(
                other == LinkVrEnvironment.beach ? 'Beach' : 'Sunset lake',
              ),
              matching: find.byType(Semantics),
            )
            .first,
      );
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(panel.settings.environment, before);
      expect(find.text('Choose surroundings'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    });

    test('the bridge line asks for the picker once', () {
      expect(panel.takeSurroundingsRequest(), isFalse);
      panel.debugHandleLine('surroundings');
      expect(panel.takeSurroundingsRequest(), isTrue);
      expect(panel.takeSurroundingsRequest(), isFalse);
    });
  });

  group('floating menu in the headset', () {
    final panel = LinkVrPanel.instance;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      panel.debugHandleLine('state\tpanel');
    });

    tearDown(panel.stop);

    testWidgets('labels follow the order of windows/vr_mode/xr_menu.h', (
      tester,
    ) async {
      late List<String> labels;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              labels = linkVrMenuLabels(context);
              return const SizedBox();
            },
          ),
        ),
      );
      // MenuLabels: ten texts, then the surroundings' names.
      expect(labels, hasLength(10 + LinkVrEnvironment.values.length));
      expect(labels.take(3), ['VR menu', 'Surroundings', 'Recenter']);
      expect(labels[8], 'Leave VR mode');
      expect(labels[10], 'Black');
      expect(labels.last, 'Passthrough');
    });

    test('the labels line keeps one field per label', () {
      final line = LinkVrPanel.menuLabelsLine(['VR\tmenu', 'a\nb', '']);
      expect(line.split('\t'), ['labels', 'VR menu', 'a b', '']);
    });

    test('a surroundings pick in the headset is saved, not sent back', () {
      final before = panel.settings.environment;
      addTearDown(() => panel.setEnvironment(before));
      final target = before == LinkVrEnvironment.space
          ? LinkVrEnvironment.city
          : LinkVrEnvironment.space;
      panel.debugHandleLine('env\t${target.index}');
      expect(panel.settings.environment, target);
      // Out of range or garbage: ignored.
      panel.debugHandleLine('env\t${LinkVrEnvironment.values.length}');
      panel.debugHandleLine('env\tx');
      panel.debugHandleLine('env');
      expect(panel.settings.environment, target);
    });

    testWidgets('"VR settings" in the headset opens the dialog once', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(children: [LinkVrModeButton(), LinkVrModeButton()]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      panel.debugHandleLine('settings');
      await tester.pumpAndSettle();
      expect(find.text('VR settings'), findsOneWidget);
      // Asked again while it shows: still one.
      panel.debugHandleLine('settings');
      await tester.pumpAndSettle();
      expect(find.text('VR settings'), findsOneWidget);
      expect(panel.takeSettingsRequest(), isFalse);
      panel.debugHandleLine('back');
      await tester.pumpAndSettle();
      expect(find.text('VR settings'), findsNothing);
      panel.debugHandleLine('back');
      await tester.pumpAndSettle();
      expect(find.byType(LinkVrModeButton), findsNWidgets(2));
      expect(panel.state, LinkVrPanelState.panel);
      expect(tester.takeException(), isNull);
    });
  });
}
