import 'dart:io';

import 'package:cb_file_manager/ui/tab_manager/core/tab_data.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_icon.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

void main() {
  test('destinations keep their icons across subpages and launch queries', () {
    const cases = {
      '#home': PhosphorIconsLight.house,
      '#drives': PhosphorIconsLight.hardDrives,
      '#gallery/device?album=x': PhosphorIconsLight.image,
      '#video-library/42': PhosphorIconsLight.videoCamera,
      '#subtitle-queue': PhosphorIconsLight.subtitles,
      '#tags': PhosphorIconsLight.tag,
      '#search?tag=work': PhosphorIconsLight.tag,
      '#network/server/photos': PhosphorIconsLight.wifiHigh,
      '#ssh/session/12': PhosphorIconsLight.terminalWindow,
      '#torrents?source=x': PhosphorIconsLight.downloadSimple,
      '#ai-chat?workspace=photos': PhosphorIconsLight.sparkle,
      '#cb-agent-cleaner': PhosphorIconsLight.broom,
      '#backup-sync': PhosphorIconsLight.cloudArrowUp,
      '#trash': PhosphorIconsLight.trash,
      '#settings': PhosphorIconsLight.gear,
      '#archive?file=x.zip': PhosphorIconsLight.fileZip,
      '#other': PhosphorIconsLight.squaresFour,
      r'C:\Downloads\': PhosphorIconsLight.downloadSimple,
      r'C:\Downloads\Work': PhosphorIconsLight.folder,
      '/home/me/Music': PhosphorIconsLight.musicNotes,
      '/home/me/Photos': PhosphorIconsLight.image,
      'smb://server/folder': PhosphorIconsLight.wifiHigh,
      r'\\server\share': PhosphorIconsLight.wifiHigh,
    };
    for (final entry in cases.entries) {
      expect(tabIconForPath(entry.key), entry.value, reason: entry.key);
    }
  });

  Future<void> show(WidgetTester tester, TabData tab) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: TabDestinationIcon(tab)),
    ),
  );

  testWidgets('a pin keeps the destination visible when navigating', (
    tester,
  ) async {
    final tab = TabData(id: '1', name: 'Tab', path: '#home', isPinned: true);
    await show(tester, tab);
    expect(find.byIcon(PhosphorIconsLight.house), findsOneWidget);
    expect(find.byIcon(PhosphorIconsLight.pushPin), findsOneWidget);
    await show(tester, tab.copyWith(path: '#settings'));
    expect(find.byIcon(PhosphorIconsLight.house), findsNothing);
    expect(find.byIcon(PhosphorIconsLight.gear), findsOneWidget);
    expect(find.byIcon(PhosphorIconsLight.pushPin), findsOneWidget);
  });

  testWidgets(
    'Windows resolves a folder once and falls back after navigation',
    (tester) async {
      const channel = MethodChannel('cb_file_manager/app_icon');
      final messenger = tester.binding.defaultBinaryMessenger;
      final requests = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'extractIconFromFile');
        requests.add(call.arguments['exePath'] as String);
        if (requests.length > 1) {
          throw PlatformException(code: 'ICON_EXTRACTION_FAILED');
        }
        return {
          'iconData': Uint8List.fromList([40, 60, 80, 255]),
          'width': 1,
          'height': 1,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final tab = TabData(id: '1', name: 'Tab', path: r'C:\Work');
      await show(tester, tab);
      for (var i = 0; i < 50 && find.byType(RawImage).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(tester.getSize(find.byType(RawImage)), const Size.square(16));
      await show(tester, tab.copyWith(name: 'Renamed'));
      expect(find.byType(RawImage), findsOneWidget);
      expect(requests, [tab.path]);

      await show(tester, tab.copyWith(path: r'D:\Missing'));
      expect(find.byType(RawImage), findsNothing);
      expect(find.byIcon(PhosphorIconsLight.folder), findsOneWidget);
      await show(tester, tab.copyWith(path: r'\\server\share'));
      await show(tester, tab.copyWith(path: '#home'));
      await show(tester, tab.copyWith(icon: PhosphorIconsLight.star));
      expect(find.byIcon(PhosphorIconsLight.star), findsOneWidget);
      expect(requests, [tab.path, r'D:\Missing']);
    },
    skip: !Platform.isWindows,
  );
}
