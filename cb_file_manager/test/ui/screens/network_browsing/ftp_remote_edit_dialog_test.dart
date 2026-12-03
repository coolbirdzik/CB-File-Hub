import 'dart:io';

import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/network_browsing/remote_edit_session.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/components/remote_edit_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../services/ssh/memory_transfer_file_system.dart';
import 'network_recovery_test.dart' show host;

void main() {
  testWidgets(
    'editing stays in the background and prompts only on save, even after navigation',
    (tester) async {
      final fs = MemoryTransferFileSystem()..addFile('/config.txt', 'original');
      final session = RemoteEditSession(fs: fs, remotePath: '/config.txt');
      await tester.runAsync(session.start);
      final local = session.localFile!;
      addTearDown(() async {
        expect(
          local.parent.parent.absolute.path,
          Directory.systemTemp.absolute.path,
        );
        expect(
          local.parent.path.split(Platform.pathSeparator).last,
          startsWith('cb-remote-edit-'),
        );
        await local.parent.delete(recursive: true);
      });
      final opened = <String>[];
      RemoteEditCoordinator? coordinator;
      addTearDown(() => coordinator?.dispose());
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              coordinator ??= RemoteEditCoordinator(
                Navigator.of(context, rootNavigator: true),
                openDefault: (path) async {
                  opened.add(path);
                  return true;
                },
                requestAttention: () async {},
              );
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CbButton(
                      label: 'Edit fixture',
                      onPressed: () => coordinator!.start(context, session),
                    ),
                    CbButton(
                      label: 'Browse other page',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const Center(child: Text('Other page')),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          vietnamese: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit fixture'));
      await tester.pumpAndSettle();
      expect(opened, [local.path]);
      expect(find.byType(Dialog), findsNothing);
      expect(coordinator!.isEditing(fs, '/config.txt'), isTrue);
      await tester.tap(find.text('Browse other page'));
      await tester.pumpAndSettle();
      expect(find.text('Other page'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);

      await tester.runAsync(() async {
        await local.writeAsString('first edit', flush: true);
        await coordinator!.pollNow();
        await coordinator!.pollNow();
      });
      await tester.pumpAndSettle();
      expect(
        find.text('Bạn có muốn tải phiên bản đã sửa lên máy chủ FTP không?'),
        findsOneWidget,
      );
      expect(fs.text('/config.txt'), 'original');
      await tester.tap(find.widgetWithText(CbButton, 'Không'));
      for (
        var i = 0;
        i < 100 && session.status != RemoteEditStatus.skipped;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(session.status, RemoteEditStatus.skipped);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Other page'), findsOneWidget);
      expect(fs.text('/config.txt'), 'original');
      expect(await tester.runAsync(local.readAsString), 'first edit');

      await tester.runAsync(() async {
        fs.addFile('/config.txt', 'external');
        await local.writeAsString('local edit', flush: true);
        await coordinator!.pollNow();
        await coordinator!.pollNow();
      });
      await tester.pumpAndSettle();
      expect(
        find.text('Bạn có muốn tải phiên bản đã sửa lên máy chủ FTP không?'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(CbButton, 'Có'));
      for (
        var i = 0;
        i < 100 && session.status != RemoteEditStatus.conflict;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      await tester.pumpAndSettle();
      expect(session.status, RemoteEditStatus.conflict);
      expect(find.textContaining('Không ghi đè'), findsOneWidget);
      expect(fs.text('/config.txt'), 'external');
      coordinator!.stop(fs, '/config.txt');
      expect(coordinator!.isEditing(fs, '/config.txt'), isFalse);
      coordinator!.dispose();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(find.byType(Dialog), findsNothing);
      expect(await tester.runAsync(local.readAsString), 'local edit');
      expect(tester.takeException(), isNull);
    },
  );
}
