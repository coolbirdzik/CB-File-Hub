import 'dart:async';

import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_base.dart';
import 'package:cb_file_manager/services/network_browsing/network_service_registry.dart';
import 'package:cb_file_manager/ui/screens/network_browsing/network_connection_dialog.dart';
import 'package:cb_file_manager/ui/utils/route.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'network_recovery_test.dart' show host;

class _PendingFtpService implements NetworkServiceBase {
  final attempts = <Completer<ConnectionResult>>[];

  @override
  String get serviceName => 'FTP';

  @override
  bool isAvailable() => true;

  @override
  Future<ConnectionResult> connect({
    required String host,
    required String username,
    String? password,
    int? port,
    Map<String, dynamic>? additionalOptions,
  }) {
    final attempt = Completer<ConnectionResult>();
    attempts.add(attempt);
    return attempt.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'desktop connection fields adapt to width and keep errors inline',
    (tester) async {
      final service = _PendingFtpService();
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 800);
      await tester.pumpWidget(
        host(
          NetworkConnectionDialog(
            initialService: 'FTP',
            registry: NetworkServiceRegistry.withServices([service]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      final fields = find.byType(CbTextField);
      expect(
        tester.getTopLeft(find.text('Host')).dx,
        lessThan(tester.getTopLeft(fields.first).dx),
      );
      expect(
        tester.getTopLeft(fields.first).dy,
        tester.getTopLeft(fields.at(1)).dy,
      );
      expect(
        tester.getTopLeft(fields.at(2)).dy,
        lessThan(tester.getTopLeft(fields.at(3)).dy),
      );
      await tester.enterText(fields.at(1), '65536');
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a host'), findsOneWidget);
      expect(find.text('Enter a port from 1 to 65535.'), findsOneWidget);
      expect(service.attempts, isEmpty);
      await tester.enterText(fields.first, 'files.example.test');
      await tester.enterText(fields.at(1), '');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a host'), findsNothing);
      expect(find.text('Enter a port from 1 to 65535.'), findsNothing);
      tester.view.physicalSize = const Size(360, 760);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(fields.first).dy,
        lessThan(tester.getTopLeft(fields.at(1)).dy),
      );
      expect(
        tester.widget<CbTextField>(fields.first).controller!.text,
        'files.example.test',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final withCallback in [false, true]) {
    testWidgets(
      'FTP dialog shows progress and closes on success (callback=$withCallback)',
      (tester) async {
        final service = _PendingFtpService();
        final paths = <String>[];
        await tester.pumpWidget(
          host(
            Builder(
              builder: (context) => Center(
                child: CbButton(
                  label: 'Open FTP',
                  onPressed: () => RouteUtils.showAcrylicDialog(
                    context: context,
                    builder: (_) => NetworkConnectionDialog(
                      initialService: 'FTP',
                      initialHost: 'ftp.example.test',
                      registry: NetworkServiceRegistry.withServices([service]),
                      onConnectionRequested: withCallback
                          ? (path, _) => paths.add(path)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open FTP'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();

        await tester.tap(find.text('Connect'));
        await tester.pump();
        expect(service.attempts, hasLength(1));
        final loading = tester.widget<CbButton>(
          find.widgetWithText(CbButton, 'Connecting'),
        );
        expect(loading.loading, isTrue);
        expect(loading.onPressed, isNull);
        expect(find.byType(NetworkConnectionDialog), findsOneWidget);
        await tester.tap(find.text('Connecting'));
        await tester.pump();
        expect(service.attempts, hasLength(1));

        service.attempts.single.complete(
          ConnectionResult(success: false, errorMessage: 'Login failed'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Login failed'), findsOneWidget);
        expect(find.text('Connect'), findsOneWidget);
        expect(paths, isEmpty);

        await tester.tap(find.text('Connect'));
        await tester.pump();
        expect(service.attempts, hasLength(2));
        expect(find.text('Connecting'), findsOneWidget);
        service.attempts.last.complete(
          ConnectionResult(
            success: true,
            connectedPath: 'ftp://ftp.example.test',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NetworkConnectionDialog), findsNothing);
        expect(
          paths,
          withCallback ? ['#network/FTP/ftp.example.test/'] : isEmpty,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
