import 'dart:io';

import 'package:cb_file_manager/ui/screens/folder_list/folder_list_state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../integration_test/e2e_file_browser_target.dart';
import '../../integration_test/e2e_wait.dart';
import '../support/file_browser_drag_harness.dart';

void main() {
  for (final (mode, size) in const [
    (ViewMode.details, Size(1280, 600)),
    (ViewMode.list, Size(1280, 600)),
    (ViewMode.list, Size(1920, 1080)),
    (ViewMode.grid, Size(1280, 600)),
  ]) {
    testWidgets(
      'semantics probe selects and scrolls browser rows in ${mode.name} at $size',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final key = GlobalKey<FileBrowserDragHarnessState>();
        final folder = p.join('C:', 'semantics-target');
        final file = File(p.join(folder, 'file_0.txt'));
        final wheelSources = <TestBindingEventSource>[];
        await tester.pumpWidget(
          Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                wheelSources.add(tester.binding.pointerEventSource);
              }
            },
            child: FileBrowserDragHarness(
              key: key,
              files: [
                for (final name in axFileNames(size))
                  File(p.join(folder, name)),
              ],
              destination: Directory(p.join(folder, 'sub')),
              mode: mode,
              onMove: (_, _) async {},
              onExternalDrag: (_) {},
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));

        // The old E2E locator finds the text, but in Details the transparent
        // interaction layer deliberately owns pointer input above that text.
        final label = find.text('file_0.txt');
        expect(label, findsOneWidget);
        if (mode == ViewMode.details) {
          expect(label.hitTestable(), findsNothing);
        }
        final viewport = await selectE2EFileBrowserItem(tester, file.path);
        expect(key.currentState!.selection.state.selectedFilePaths, {
          file.path,
        });
        expect(viewport, findsOneWidget);
        final position = tester.state<ScrollableState>(viewport).position;
        expect(position.extentAfter, greaterThanOrEqualTo(400));
        final start = position.pixels;
        await scrollE2EViewportWithWheel(tester, viewport, 100, ticks: 4);
        final forward = position.pixels;
        expect(forward, greaterThan(start));
        await scrollE2EViewportWithWheel(tester, viewport, -100, ticks: 4);
        expect(position.pixels, lessThan(forward));
        expect(wheelSources, List.filled(8, TestBindingEventSource.test));
        expect(viewport, findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
