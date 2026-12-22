import 'package:cb_file_manager/services/quest/link_vr_settings.dart';
import 'package:cb_file_manager/services/quest/quest_platform.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('captions follow by default and keep a saved fixed mode', () {
    final legacy = LinkVrSettings.decode('{"environment":"cinema"}');
    expect(legacy.followCaptions, isTrue);
    expect(legacy.captionFollowLine(), 'caption-follow\t1');
    final fixed = legacy
        .copyWith(followCaptions: false)
        .withScreen(LinkVrScreenKind.video, LinkVrScreen.videoDefault);
    final restored = LinkVrSettings.decode(fixed.encode());
    expect(restored.environment, LinkVrEnvironment.cinema);
    expect(restored.followCaptions, isFalse);
    expect(restored.captionFollowLine(), 'caption-follow\t0');
  });

  group('LinkVrScreen', () {
    test('writes the screen line the VR process reads', () {
      const screen = LinkVrScreen(
        width: 2.5,
        distance: 1.75,
        height: -0.2,
        curved: true,
      );
      expect(
        screen.line(LinkVrScreenKind.video),
        'screen\tvideo\t2.500\t1.750\t-0.200\t1',
      );
    });

    test('reads the screen line the VR process sends', () {
      final parsed = LinkVrScreen.tryParse(
        'screen\tpanel\t3.100\t2.000\t0.000\t0'.split('\t'),
      );
      expect(parsed, isNotNull);
      final (kind, screen) = parsed!;
      expect(kind, LinkVrScreenKind.panel);
      expect(
        screen,
        const LinkVrScreen(width: 3.1, distance: 2, height: 0, curved: false),
      );
    });

    test('rejects broken screen lines and clamps odd values', () {
      expect(LinkVrScreen.tryParse(['screen', 'panel', '2']), isNull);
      expect(
        LinkVrScreen.tryParse('screen\twall\t2\t2\t0\t0'.split('\t')),
        isNull,
      );
      expect(
        LinkVrScreen.tryParse('screen\tpanel\t-1\t2\t0\t0'.split('\t')),
        isNull,
      );
      final (_, huge) = LinkVrScreen.tryParse(
        'screen\tvideo\t99\t0.1\t9\t1'.split('\t'),
      )!;
      expect(huge.width, LinkVrScreen.maxWidth);
      expect(huge.distance, LinkVrScreen.minDistance);
      expect(huge.height, LinkVrScreen.maxHeight);
    });
  });

  test('LinkVrVideoMode writes the mode line', () {
    const mode = LinkVrVideoMode(
      projection: QuestVrProjection.sphere180,
      stereo: QuestVrStereo.sideBySide,
      swapEyes: true,
      aspect: 16 / 9,
      stereoSize: LinkVrStereoSize.full,
    );
    expect(mode.line(), 'mode\t1\t1\t1\t1.7778\t2');
    expect(const LinkVrVideoMode().line(), 'mode\t0\t0\t0\t0.0000\t0');
  });

  test('LinkVrVideoStatus reads the video status line', () {
    final status = LinkVrVideoStatus.tryParse(
      'video\t65000\t3600000\t1\t2\t2'.split('\t'),
    );
    expect(status, isNotNull);
    expect(status!.position, const Duration(seconds: 65));
    expect(status.duration, const Duration(hours: 1));
    expect(status.paused, isTrue);
    expect(status.projection, QuestVrProjection.sphere360);
    expect(status.stereo, QuestVrStereo.topBottom);
    expect(
      LinkVrVideoStatus.tryParse('video\t0\t0\t0\t7\t0'.split('\t')),
      isNull,
    );
  });

  group('LinkVrSettings', () {
    test('environment line uses the layout.h numbers', () {
      expect(
        const LinkVrSettings(
          environment: LinkVrEnvironment.sunset,
        ).environmentLine(),
        'env\t3',
      );
      // windows/vr_mode/layout.h, in the same order.
      expect(LinkVrEnvironment.values.map((e) => e.name), [
        'none',
        'cinema',
        'space',
        'sunset',
        'studio',
        'aurora',
        'city',
        'beach',
        'light',
        'passthrough',
      ]);
    });

    test('round-trips through JSON', () {
      const settings = LinkVrSettings(
        environment: LinkVrEnvironment.space,
        panel: LinkVrScreen(width: 4, distance: 2.2, height: 0.3, curved: true),
        video: LinkVrScreen(width: 8, distance: 5),
      );
      expect(LinkVrSettings.decode(settings.encode()), settings);
    });

    test('falls back to defaults for missing or broken JSON', () {
      expect(LinkVrSettings.decode(null), const LinkVrSettings());
      expect(LinkVrSettings.decode('{oops'), const LinkVrSettings());
      expect(
        LinkVrSettings.decode('{"environment":"moon","panel":{"width":"x"}}'),
        const LinkVrSettings(),
      );
    });

    test('an app window left at the old default gets the new one', () {
      const old = LinkVrSettings(panel: LinkVrScreen.oldPanelDefault);
      expect(
        LinkVrSettings.decode(old.encode()).panel,
        LinkVrScreen.panelDefault,
      );
      // A size the user chose is kept.
      const chosen = LinkVrSettings(
        panel: LinkVrScreen(width: 2.0, distance: 1.8),
      );
      expect(
        LinkVrSettings.decode(chosen.encode()).panel,
        const LinkVrScreen(width: 2.0, distance: 1.8),
      );
    });
  });
}
