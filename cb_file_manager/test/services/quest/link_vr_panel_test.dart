import 'package:cb_file_manager/services/quest/link_vr_panel.dart';
import 'package:cb_file_manager/services/quest/link_vr_detection.dart';
import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/ui/components/common/optimized_interaction_handler.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('untagged playback opts into native eye comparison only in Auto', () {
    List<String> launch(LinkVrDetection? detection) => LinkVrDirectVideo(
      source: 'demo.mp4',
      layout: detection?.layout ?? QuestVrLayout.flat2d,
      detection: detection,
      title: 'demo',
      position: Duration.zero,
      waitingText: '',
      playingText: '',
      showRemote: () {},
    ).arguments(LinkVrEnvironment.none);
    expect(launch(null), isNot(contains('--detect-stereo')));
    expect(
      launch(LinkVrDetection.resolve('demo.mp4')),
      contains('--detect-stereo'),
    );
    expect(
      launch(LinkVrDetection.resolve('180SBS.mp4')),
      isNot(contains('--detect-stereo')),
    );
  });
  test(
    'direct VR keeps its selected layout, source, time and surroundings',
    () {
      final direct = LinkVrDirectVideo(
        source: r'C:\Media\demo 3D.mkv',
        layout: const QuestVrLayout(
          QuestVrProjection.flatScreen,
          QuestVrStereo.sideBySide,
        ),
        title: 'demo',
        position: const Duration(seconds: 68),
        waitingText: 'waiting',
        playingText: 'playing',
        showRemote: () {},
      );
      final args = direct.arguments(LinkVrEnvironment.cinema);
      String value(String key) => args[args.indexOf(key) + 1];
      expect(value('--source'), direct.source);
      expect(value('--position-ms'), '68000');
      expect(value('--projection'), '0');
      expect(value('--stereo'), '1');
      expect(value('--environment'), '1');
    },
  );

  group('LinkVrPointerTranslator', () {
    List<PointerEvent> send(LinkVrPointerTranslator t, String line) =>
        t.translate(line.split('\t'), devicePixelRatio: 2.0, viewId: 0);

    test('a click becomes added, hover, down and up in logical pixels', () {
      final t = LinkVrPointerTranslator(deviceId: 7);
      final hover = send(t, 'pointer\tmove\t200\t100');
      expect(hover.map((e) => e.runtimeType), [
        PointerAddedEvent,
        PointerHoverEvent,
      ]);
      expect(hover.last.position, const Offset(100, 50));
      expect(hover.last.device, 7);

      final down = send(t, 'pointer\tdown\t200\t100').single;
      expect(down, isA<PointerDownEvent>());
      expect(down.buttons, kPrimaryMouseButton);
      // Ray shake within the click slop is held back...
      expect(send(t, 'pointer\tmove\t210\t104'), isEmpty);
      // ...a real drag goes through.
      final drag = send(t, 'pointer\tmove\t260\t100').single;
      expect(drag, isA<PointerMoveEvent>());
      expect(drag.delta, const Offset(30, 0));
      final up = send(t, 'pointer\tup\t260\t100').single;
      expect(up, isA<PointerUpEvent>());
      expect(up.pointer, down.pointer);

      // A second press gets a new pointer id.
      final second = send(t, 'pointer\tdown\t220\t100').single;
      expect(second.pointer, isNot(down.pointer));
    });

    test('a grip press is a right-click', () {
      final t = LinkVrPointerTranslator(deviceId: 7);
      final down = send(t, 'pointer\tdown\t10\t10\t2').last;
      expect(down, isA<PointerDownEvent>());
      expect(down.buttons, kSecondaryMouseButton);
      final drag = send(t, 'pointer\tmove\t100\t10').single;
      expect(drag.buttons, kSecondaryMouseButton);
      expect(send(t, 'pointer\tup\t100\t10\t2').single, isA<PointerUpEvent>());
      expect(
        send(t, 'pointer\tdown\t10\t10').single.buttons,
        kPrimaryMouseButton,
      );
    });

    test('leaving the panel cancels a press and removes the device', () {
      final t = LinkVrPointerTranslator(deviceId: 7);
      send(t, 'pointer\tdown\t10\t10');
      final events = send(t, 'pointer\tleave\t0\t0');
      expect(events.map((e) => e.runtimeType), [
        PointerCancelEvent,
        PointerRemovedEvent,
      ]);
      expect(t.release(), isEmpty);
    });

    test('scroll carries the delta; bad lines are ignored', () {
      final t = LinkVrPointerTranslator(deviceId: 7);
      final events = send(t, 'scroll\t40\t40\t-80');
      expect(events.last, isA<PointerScrollEvent>());
      expect(
        (events.last as PointerScrollEvent).scrollDelta,
        const Offset(0, -80),
      );
      expect(send(t, 'pointer\tmove\tx\t1'), isEmpty);
      expect(send(t, 'pointer\tup\t1\t1'), isEmpty);
      expect(send(t, 'bogus'), isEmpty);
    });
  });

  testWidgets('translated events click and scroll real widgets', (
    tester,
  ) async {
    var taps = 0;
    var pans = 0;
    final scroll = ScrollController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onPanStart: (_) => pans++,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 100, height: 100),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                children: [for (var i = 0; i < 100; i++) Text('$i')],
              ),
            ),
          ],
        ),
      ),
    );
    final view = tester.view;
    final t = LinkVrPointerTranslator(deviceId: 9);
    void send(String line) {
      for (final event in t.translate(
        line.split('\t'),
        devicePixelRatio: view.devicePixelRatio,
        viewId: view.viewId,
      )) {
        // The test binding drops "device" events; the app's binding takes
        // them through handlePointerEvent as LinkVrPanel sends them.
        tester.binding.handlePointerEventForSource(
          event,
          source: TestBindingEventSource.test,
        );
      }
    }

    // (50, 50) logical, in physical pixels as VR mode sends them.
    final x = (50 * view.devicePixelRatio).round();
    send('pointer\tmove\t$x\t$x');
    send('pointer\tdown\t$x\t$x');
    send('pointer\tup\t$x\t$x');
    await tester.pump(const Duration(milliseconds: 500));
    expect(taps, 1);

    // A shaky click inside a drag detector is still a click.
    taps = 0;
    final shaky = x + (4 * view.devicePixelRatio).round();
    send('pointer\tdown\t$x\t$x');
    send('pointer\tmove\t$shaky\t$x');
    send('pointer\tup\t$shaky\t$x');
    await tester.pump(const Duration(milliseconds: 500));
    expect(taps, 1);
    expect(pans, 0);

    final y = (300 * view.devicePixelRatio).round();
    send('scroll\t$x\t$y\t120');
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    send('pointer\tleave\t0\t0');
  });

  test('play line matches windows/vr_mode/bridge.h', () {
    final line = LinkVrPanel.playLine(
      source: r'D:\Movies\a b.mp4',
      layout: const QuestVrLayout(
        QuestVrProjection.sphere180,
        QuestVrStereo.sideBySide,
      ),
      position: const Duration(seconds: -3),
      title: 'Tab\there',
    );
    expect(line.split('\t'), [
      'play',
      '${QuestVrProjection.sphere180.index}',
      '${QuestVrStereo.sideBySide.index}',
      '0',
      'Tab here',
      r'D:\Movies\a b.mp4',
    ]);
  });

  group('A/X opens what the pointer is on', () {
    Future<void> openAt(
      WidgetTester tester,
      LinkVrPointerTranslator t, {
      required bool singleClick,
    }) async {
      final view = tester.view;
      final x = (50 * view.devicePixelRatio).round();
      final done = LinkVrPanel.openAt(
        t,
        'open\t$x\t$x'.split('\t'),
        singleClick: singleClick,
        devicePixelRatio: view.devicePixelRatio,
        viewId: view.viewId,
        dispatch: (event) => tester.binding.handlePointerEventForSource(
          event,
          source: TestBindingEventSource.test,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await done;
      await tester.pump(const Duration(milliseconds: 500));
    }

    Widget box(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 100, height: 100, child: child),
      ),
    );

    testWidgets('double-clicks a double-tap detector once', (tester) async {
      var doubles = 0;
      await tester.pumpWidget(
        box(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () => doubles++,
          ),
        ),
      );
      await openAt(
        tester,
        LinkVrPointerTranslator(deviceId: 11),
        singleClick: false,
      );
      expect(doubles, 1);
    });

    testWidgets('opens a file view item, which double-clicks by time', (
      tester,
    ) async {
      var taps = 0;
      var opens = 0;
      await tester.pumpWidget(
        box(
          OptimizedInteractionLayer(
            onTap: () => taps++,
            onDoubleTap: () => opens++,
            fileBrowserActivation: true,
          ),
        ),
      );
      await openAt(
        tester,
        LinkVrPointerTranslator(deviceId: 12),
        singleClick: false,
      );
      expect(opens, 1);
      expect(taps, 1);
    });

    testWidgets('clicks once with single-click to open', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        box(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
          ),
        ),
      );
      await openAt(
        tester,
        LinkVrPointerTranslator(deviceId: 13),
        singleClick: true,
      );
      expect(taps, 1);
    });

    test('does nothing while the trigger holds a press', () async {
      final t = LinkVrPointerTranslator(deviceId: 14);
      t.translate(
        ['pointer', 'down', '10', '10'],
        devicePixelRatio: 1,
        viewId: 0,
      );
      final events = <PointerEvent>[];
      await LinkVrPanel.openAt(
        t,
        ['open', '10', '10'],
        singleClick: false,
        devicePixelRatio: 1,
        viewId: 0,
        dispatch: events.add,
      );
      expect(events, isEmpty);
    });
  });
}
