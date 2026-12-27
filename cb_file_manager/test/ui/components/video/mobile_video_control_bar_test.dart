import 'package:cb_file_manager/ui/components/video/video_player/video_player_advanced_menu.dart';
import 'package:cb_file_manager/ui/components/video/video_player/video_player_control_buttons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

void main() {
  for (final width in [368.7, 296.0, 640.0]) {
    testWidgets('mobile playlist controls fit and respond at width $width', (
      tester,
    ) async {
      final taps = <IconData>[];
      Widget button(IconData icon, {bool play = false}) =>
          VideoPlayerControlButton(
            icon: icon,
            size: play ? 40 : 24,
            padding: play ? 10 : 8,
            tooltip: icon.toString(),
            onPressed: () => taps.add(icon),
          );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: MobileVideoControlBar(
                playback: [
                  button(PhosphorIconsLight.skipBack),
                  button(PhosphorIconsLight.play, play: true),
                  button(PhosphorIconsLight.skipForward),
                ],
                actions: [
                  button(PhosphorIconsLight.playlist),
                  button(PhosphorIconsLight.speakerHigh),
                  VideoPlayerAdvancedMenu(
                    onMute: () => taps.add(PhosphorIconsLight.speakerSlash),
                  ),
                  button(PhosphorIconsLight.cornersOut),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(MobileVideoControlBar));
      final play = tester.getCenter(find.byIcon(PhosphorIconsLight.play));
      final menu = tester.getCenter(find.byType(VideoPlayerAdvancedMenu));
      if (width >= 368.7) {
        expect(menu.dy, play.dy);
        expect(bar.height, 60);
      } else {
        expect(menu.dy, greaterThan(play.dy));
      }
      for (final icon in [
        PhosphorIconsLight.skipBack,
        PhosphorIconsLight.play,
        PhosphorIconsLight.skipForward,
        PhosphorIconsLight.playlist,
        PhosphorIconsLight.speakerHigh,
        PhosphorIconsLight.cornersOut,
      ]) {
        final target = find.byIcon(icon);
        expect(bar.contains(tester.getCenter(target)), isTrue);
        await tester.tap(target);
        expect(taps.last, icon);
      }
      await tester.tap(find.byType(VideoPlayerAdvancedMenu));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithIcon(
          PopupMenuItem<String>,
          PhosphorIconsLight.speakerHigh,
        ),
      );
      await tester.pumpAndSettle();
      expect(taps.last, PhosphorIconsLight.speakerSlash);
      expect(tester.takeException(), isNull);
    });
  }
}
