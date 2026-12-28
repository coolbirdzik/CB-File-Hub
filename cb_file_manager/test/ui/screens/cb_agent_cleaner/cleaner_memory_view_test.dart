import 'package:cb_file_manager/bloc/cleaner_memory/cleaner_memory_cubit.dart';
import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/memory/memory_models.dart';
import 'package:cb_file_manager/ui/screens/cb_agent_cleaner/cleaner_memory_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _gb = 1024 * 1024 * 1024;

MemoryReport _report({int swap = 8 * _gb, int apps = 2}) => MemoryReport(
  takenAt: DateTime(2026, 12, 28),
  totalBytes: 16 * _gb,
  appBytes: 6 * _gb,
  wiredBytes: 2 * _gb,
  compressedBytes: 4 * _gb,
  cachedBytes: 3 * _gb,
  freeBytes: _gb,
  swapUsedBytes: swap,
  swapTotalBytes: 10 * _gb,
  pressure: swap > 0 ? MemoryPressure.warning : MemoryPressure.normal,
  apps: [
    for (var i = 0; i < apps; i++)
      MemoryApp(
        id: 'app$i',
        name: 'App $i',
        path: '/Applications/App $i.app',
        processes: [
          MemoryProcess(
            pid: 100 + i,
            name: 'helper$i',
            path: '/x/helper$i',
            bytes: _gb,
          ),
        ],
      ),
  ],
);

void main() {
  Future<CleanerMemoryCubit> pump(
    WidgetTester tester,
    Future<MemoryReport> Function() analyze, {
    Size size = const Size(1000, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = CleanerMemoryCubit(analyze: analyze);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: const [
          AppLocalizationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: CbThemeBuilder.build(
          brightness: Brightness.light,
          accent: const Color(0xFF0078D4),
        ),
        home: Scaffold(body: CleanerMemoryView(cubit: cubit)),
      ),
    );
    return cubit;
  }

  testWidgets('shows the split, the swap warning and an app\'s processes', (
    tester,
  ) async {
    final cubit = await pump(tester, () async => _report());
    await cubit.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Running low'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cleaner-memory-swap-note')),
      findsOneWidget,
    );
    expect(find.textContaining('helper0'), findsNothing);
    await tester.tap(find.text('App 0'));
    await tester.pumpAndSettle();
    expect(find.text('helper0 · PID 100'), findsOneWidget);
    expect(find.text('1 process'), findsNWidgets(2));
  });

  testWidgets('animates only while reading', (tester) async {
    await pump(tester, () async => _report());
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a long list folds, also in a narrow pane', (tester) async {
    final cubit = await pump(
      tester,
      () async => _report(swap: 0, apps: 25),
      size: const Size(380, 4000),
    );
    await cubit.refresh();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('cleaner-memory-swap-note')),
      findsNothing,
    );
    expect(find.text('App 24'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('cleaner-memory-show-all')));
    await tester.pumpAndSettle();
    expect(find.text('App 24'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed refresh keeps the last snapshot', (tester) async {
    var fail = false;
    final cubit = await pump(
      tester,
      () async => fail ? throw StateError('no top') : _report(),
    );
    await cubit.refresh();
    fail = true;
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cleaner-memory-refresh')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no top'), findsOneWidget);
    expect(find.text('App 0'), findsOneWidget);
  });
}
