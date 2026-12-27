import 'package:cb_file_manager/ui/components/video/video_player/video_cut_panel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class _DirectoryPicker extends FilePickerPlatform {
  String? selection;
  final initialFolders = <String?>[];

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    initialFolders.add(initialDirectory);
    return selection;
  }
}

void main() {
  final source = p.join('videos', 'my-video.mp4');
  final sourceFolder = p.dirname(p.absolute(source));
  final otherFolder = p.absolute('edited clips');
  late _DirectoryPicker picker;

  setUp(() {
    final previous = FilePickerPlatform.instance;
    picker = _DirectoryPicker();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = previous);
  });

  Future<void> showPanel(WidgetTester tester, String path) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VideoCutPanel(
            source: path,
            duration: const Duration(seconds: 30),
            position: () => Duration.zero,
            onSeek: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'folder is visible before export and cancellation keeps the last choice',
    (tester) async {
      await showPanel(tester, source);
      expect(find.text(sourceFolder), findsOneWidget);
      expect(picker.initialFolders, isEmpty);
      expect(find.byTooltip('Export here'), findsNothing);
      final choose = find.text('Choose another folder');
      picker.selection = otherFolder;
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.text(otherFolder), findsOneWidget);
      picker.selection = null;
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(picker.initialFolders, [sourceFolder, otherFolder]);
      expect(find.text(otherFolder), findsOneWidget);
      await tester.tap(find.byTooltip('Export here'));
      await tester.pumpAndSettle();
      expect(find.text(sourceFolder), findsOneWidget);
      expect(picker.initialFolders, hasLength(2));
    },
  );

  testWidgets(
    'compact picker keeps long paths accessible while adding segments',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 560));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await showPanel(tester, source);
      final longPath = p.join(otherFolder, 'A very long output folder name');
      picker.selection = longPath;
      await tester.tap(find.byTooltip('Choose another folder'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 15; i++) {
        await tester.tap(find.text('Add segment'));
        await tester.pumpAndSettle();
      }
      expect(
        find.byKey(const ValueKey('cut-segment-15')).hitTestable(),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('cut-segment-0')), findsNothing);
      expect(find.byTooltip(longPath), findsOneWidget);
      expect(picker.initialFolders, [sourceFolder]);
      await tester.tap(find.byTooltip('Export here'));
      await tester.pumpAndSettle();
      expect(find.text(sourceFolder), findsOneWidget);
    },
  );

  testWidgets(
    'selecting the source folder uses in-place mode and a new video resets the folder',
    (tester) async {
      await showPanel(tester, source);
      final choose = find.text('Choose another folder');
      picker.selection = sourceFolder;
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Export here'), findsNothing);
      picker.selection = otherFolder;
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.text(otherFolder), findsOneWidget);
      final next = p.join('more', 'next.mp4');
      await showPanel(tester, next);
      expect(find.text(p.dirname(p.absolute(next))), findsOneWidget);
      expect(find.byTooltip('Export here'), findsNothing);
    },
  );
}
