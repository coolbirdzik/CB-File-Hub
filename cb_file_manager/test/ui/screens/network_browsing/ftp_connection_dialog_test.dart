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
