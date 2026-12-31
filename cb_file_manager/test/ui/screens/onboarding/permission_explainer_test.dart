import 'package:cb_file_manager/config/languages/app_localizations.dart';
import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/config/languages/chinese_localizations.dart';
import 'package:cb_file_manager/config/languages/english_localizations.dart';
import 'package:cb_file_manager/config/languages/turkish_localizations.dart';
import 'package:cb_file_manager/config/languages/vietnamese_localizations.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/permission_state_service.dart';
import 'package:cb_file_manager/ui/screens/permissions/permission_explainer_screen.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Permissions implements PermissionStateService {
  bool files = false;
  bool notifications = false;
  int fileRequests = 0;

  @override
  Future<bool> hasFileAccess() async => files;

  @override
  Future<bool> requestFileAccess(AppLocalizations l10n) async {
    fileRequests++;
    return files;
  }

  @override
  Future<bool> hasNotificationsPermission() async => notifications;

  @override
  Future<bool> requestNotifications() async => notifications = true;

  @override
  Future<bool> hasStorageOrPhotosPermission() async => files;

  @override
  Future<bool> requestStorageOrPhotos() async => files;
}

void main() {
  late _Permissions permissions;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    permissions = _Permissions();
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CbThemeBuilder.build(
          brightness: Brightness.light,
          accent: Colors.teal,
        ),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => PermissionExplainerScreen.showIfNeeded(
                context,
                service: permissions,
              ),
              child: const Text('Start'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
  }

  Future<void> restart(WidgetTester tester) async {
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
  }

  final page = find.byType(PermissionExplainerScreen);
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  final macos = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('stays away once files are accessible', (tester) async {
    permissions.files = true;
    await start(tester);
    expect(page, findsNothing);
  }, variant: TargetPlatformVariant.all());

  testWidgets('Android asks for files, never for APK installs', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);

    expect(find.text('All files access'), findsOneWidget);
    expect(find.text('Notifications (Optional)'), findsOneWidget);
    expect(find.textContaining('Install'), findsNothing);

    permissions.files = true;
    await tester.tap(find.text('Grant Permission').first);
    await tester.pumpAndSettle();
    expect(permissions.fileRequests, 1);
    // Optional notifications do not hold the user back.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(page, findsNothing);
  }, variant: android);

  testWidgets('Android asks again on the next start', (tester) async {
    await start(tester);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    await restart(tester);
    expect(page, findsOneWidget);
  }, variant: android);

  testWidgets('macOS offers only Full Disk Access', (tester) async {
    await start(tester);
    expect(find.text('Full Disk Access (recommended)'), findsOneWidget);
    expect(find.text('Notifications (Optional)'), findsNothing);
    await tester.tap(find.text('Open System Settings'));
    await tester.pumpAndSettle();
    expect(permissions.fileRequests, 1);

    // Granted in System Settings while the app was in the background.
    permissions.files = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Granted'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Losing the access later is worth asking about again.
    permissions.files = false;
    await restart(tester);
    expect(page, findsOneWidget);
  }, variant: macos);

  testWidgets('macOS remembers "Not now"', (tester) async {
    await start(tester);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    await restart(tester);
    expect(page, findsNothing);
  }, variant: macos);

  test(
    'every language names the buttons System Settings may show in English',
    () {
      for (final AppLocalizations l10n in [
        EnglishLocalizations(),
        VietnameseLocalizations(),
        ChineseLocalizations(),
        TurkishLocalizations(),
      ]) {
        final steps = l10n.fullDiskAccessGuideSteps;
        expect(steps, hasLength(5), reason: '${l10n.runtimeType}');
        final buttons = [
          'Full Disk Access',
          '+',
          'Bypass System Protections',
          'Turn On Full Disk Access',
          'Quit Now',
        ];
        for (final (index, button) in buttons.indexed) {
          expect(steps[index], contains(button), reason: '${l10n.runtimeType}');
        }
      }
    },
  );
}
