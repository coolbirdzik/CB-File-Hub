import 'dart:async';
import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/services/home_content_service.dart';
import 'package:cb_file_manager/services/media_library_updates.dart';
import 'package:cb_file_manager/ui/screens/home/home_media_card.dart';
import 'package:cb_file_manager/ui/screens/home/home_screen.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/ui/widgets/drawer/cubit/drawer_cubit.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';

class _Content extends HomeContentService {
  Future<bool> Function() visibility = () async =>
      UserPreferences.instance.showRecentFoldersOnHome.value;
  int recentLoads = 0;
  final List<List<String>> previewInputs = [];
  Future<List<String>> Function() recent = () async => [
    r'C:\Photos',
    r'D:\Projects',
  ];
  late final Completer<HomeMediaPreviews> previews = Completer();
  Future<HomeMediaPreviews> Function()? mediaLoader;

  @override
  Future<bool> loadRecentFoldersVisibility() => visibility();

  @override
  Future<List<String>> loadRecentPaths() {
    recentLoads++;
    return recent();
  }

  @override
  Future<HomeMediaPreviews> loadMediaPreviews(List<String> recentPaths) {
    previewInputs.add(List.of(recentPaths));
    return mediaLoader?.call() ?? previews.future;
  }
}

void main() {
  late TabManagerBloc tabs;
  late DrawerCubit drawer;
  late _Content content;

  setUp(() {
    UserPreferences.instance.showRecentFoldersOnHome.value = true;
    tabs = TabManagerBloc();
    drawer = DrawerCubit();
    content = _Content();
  });

  tearDown(() async {
    await tabs.close();
    await drawer.close();
  });

  Future<void> mount(
    WidgetTester tester, {
    double width = 1100,
    bool reduced = false,
    bool settle = true,
    bool vietnamese = false,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tabs.add(AddTab(path: '#home'));
    await tester.pump();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: tabs),
          BlocProvider.value(value: drawer),
        ],
        child: MaterialApp(
          theme: CbThemeBuilder.build(
            brightness: Brightness.light,
            accent: Colors.teal,
          ),
          locale: Locale(vietnamese ? 'vi' : 'en'),
          supportedLocales: const [Locale('en'), Locale('vi')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduced,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: HomeScreen(
            tabId: tabs.state.activeTabId!,
            contentService: content,
          ),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets('Home controls are visible before the entry animation runs', (
    tester,
  ) async {
    await mount(tester, settle: false);
    final sections = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(FadeTransition),
    );
    expect(
      find.byKey(const ValueKey('home-shortcut-settings')),
      findsOneWidget,
    );
    expect(sections, findsWidgets);
    for (final fade in tester.widgetList<FadeTransition>(sections)) {
      expect(fade.opacity.value, greaterThanOrEqualTo(0.8));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    for (final fade in tester.widgetList<FadeTransition>(sections)) {
      expect(fade.opacity.value, 1);
    }
  });

  testWidgets('recent folders work while media previews are still loading', (
    tester,
  ) async {
    await mount(tester);
    expect(content.previews.isCompleted, isFalse);
    expect(find.byType(HomeMediaCard), findsNWidgets(2));
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();
    expect(tabs.state.activeTab!.path, r'D:\Projects');
    expect(tabs.state.activeTab!.name, 'Projects');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'drawer shortcuts open in the Home tab and retain navigation history',
    (tester) async {
      await mount(tester);
      final homeId = tabs.state.activeTabId!;
      final count = tabs.state.tabs.length;
      final destinations = [
        ('network', '#network'),
        ('ssh', '#ssh'),
        ('torrents', '#torrents'),
        ('agent', '#ai-chat'),
        if (Platform.isWindows || Platform.isMacOS || Platform.isLinux)
          ('cleaner', '#cb-agent-cleaner'),
        ('trash', '#trash'),
        ('settings', '#settings'),
      ];
      for (final (id, path) in destinations) {
        final shortcut = find.byKey(ValueKey('home-shortcut-$id'));
        await tester.ensureVisible(shortcut);
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        expect(tabs.state.activeTabId, homeId);
        expect(tabs.state.activeTab!.path, path);
        expect(tabs.state.tabs.length, count);
        tabs.backNavigationToPath(homeId);
        await tester.pumpAndSettle();
        expect(tabs.state.activeTab!.path, '#home');
        expect(tabs.state.activeTab!.forwardHistory, [path]);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'quick access stays with its owning Home tab when another tab is active',
    (tester) async {
      await mount(tester);
      final homeId = tabs.state.activeTabId!;
      tabs.add(AddTab(path: r'C:\Other'));
      await tester.pumpAndSettle();
      final settings = find.byKey(const ValueKey('home-shortcut-settings'));
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(
        tabs.state.tabs.firstWhere((tab) => tab.id == homeId).path,
        '#settings',
      );
      expect(tabs.state.activeTab!.path, r'C:\Other');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('saved hidden preference skips history and its preview inputs', (
    tester,
  ) async {
    UserPreferences.instance.showRecentFoldersOnHome.value = false;
    await mount(tester);
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(find.text('Projects'), findsNothing);
    expect(content.recentLoads, 0);
    expect(content.previewInputs, [isEmpty]);
    expect(find.byType(HomeMediaCard), findsNWidgets(2));
  });

  testWidgets('history stays hidden until the visibility preference resolves', (
    tester,
  ) async {
    final visibility = Completer<bool>();
    content.visibility = () => visibility.future;
    await mount(tester);
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(content.recentLoads, 0);
    visibility.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Projects'), findsNothing);
    expect(content.recentLoads, 0);
  });

  testWidgets(
    'Pinned keeps its semantics when recent folders appear and hide',
    (tester) async {
      final visibility = Completer<bool>();
      content.visibility = () => visibility.future;
      await mount(tester);
      final heading = find.text('Pinned');
      final hint = find.textContaining('Pin your favorite folders');
      final headingId = tester.getSemantics(heading).id;
      final hintId = tester.getSemantics(hint).id;
      final photos = find.byKey(const ValueKey('home-photos'));
      final photoElement = tester.element(photos);

      void expectStableSections() {
        expect(tester.getSemantics(heading).id, headingId);
        expect(tester.getSemantics(hint).id, hintId);
        expect(tester.element(photos), same(photoElement));
      }

      visibility.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Projects'), findsOneWidget);
      expectStableSections();

      content.visibility = () async => false;
      UserPreferences.instance.showRecentFoldersOnHome.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Projects'), findsNothing);
      expectStableSections();
    },
  );

  testWidgets('turning visibility off clears Home and rejects old previews', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('Projects'), findsOneWidget);
    content.mediaLoader = () async => const HomeMediaPreviews();
    UserPreferences.instance.showRecentFoldersOnHome.value = false;
    await tester.pumpAndSettle();
    content.previews.complete(
      const HomeMediaPreviews(images: ['stale-private.jpg']),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(find.text('Projects'), findsNothing);
    expect(content.previewInputs.last, isEmpty);
    expect(
      tester
          .widget<HomeMediaCard>(find.byKey(const ValueKey('home-photos')))
          .previews,
      isEmpty,
    );
    UserPreferences.instance.showRecentFoldersOnHome.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Projects'), findsOneWidget);
  });

  testWidgets('turning visibility off rejects an in-flight history load', (
    tester,
  ) async {
    final recent = Completer<List<String>>();
    content.recent = () => recent.future;
    await mount(tester);
    UserPreferences.instance.showRecentFoldersOnHome.value = false;
    await tester.pumpAndSettle();
    recent.complete([r'C:\Private']);
    await tester.pumpAndSettle();
    expect(find.text('Private'), findsNothing);
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(content.previewInputs, [isEmpty]);
  });

  testWidgets('unreadable privacy setting keeps recent folders hidden', (
    tester,
  ) async {
    content.visibility = () async => throw StateError('storage unavailable');
    await mount(tester);
    expect(find.text('Pick up where you left off'), findsNothing);
    expect(content.recentLoads, 0);
    expect(content.previewInputs, [isEmpty]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'library cards navigate in the Home tab and support keyboard activation',
    (tester) async {
      await mount(tester);
      final homeId = tabs.state.activeTabId;
      tabs.add(AddTab(path: r'C:\Other'));
      await tester.pumpAndSettle();
      final photo = find.byKey(const ValueKey('home-photos'));
      await tester.tap(photo);
      await tester.pumpAndSettle();
      expect(
        tabs.state.tabs.firstWhere((tab) => tab.id == homeId).path,
        '#gallery',
      );
      expect(tabs.state.activeTab!.path, r'C:\Other');

      final video = find.byKey(const ValueKey('home-videos'));
      final node = Focus.of(
        tester.element(
          find
              .descendant(of: video, matching: find.byType(AnimatedScale))
              .first,
        ),
      );
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        tabs.state.tabs.firstWhere((tab) => tab.id == homeId).path,
        '#video',
      );
    },
  );

  testWidgets(
    'narrow Vietnamese layout supports large text and reduced motion',
    (tester) async {
      await mount(
        tester,
        width: 360,
        reduced: true,
        vietnamese: true,
        textScale: 1.5,
      );
      expect(find.text('Tiếp tục từ lần trước'), findsOneWidget);
      expect(find.text('Truy cập nhanh'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-shortcut-settings')),
        findsOneWidget,
      );
      expect(find.byType(FadeTransition), findsNothing);
      final photos = tester.getRect(find.byKey(const ValueKey('home-photos')));
      final videos = tester.getRect(find.byKey(const ValueKey('home-videos')));
      expect(videos.top, greaterThan(photos.bottom));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed history can be retried and empty history has guidance', (
    tester,
  ) async {
    content.recent = () async => throw StateError('unavailable');
    await mount(tester);
    expect(find.text('Recent folders could not be loaded.'), findsOneWidget);
    content.recent = () async => [];
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Folders you visit will appear here.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('late preview completion is safe after leaving Home', (
    tester,
  ) async {
    await mount(tester);
    await tester.pumpWidget(const SizedBox());
    content.previews.complete(const HomeMediaPreviews());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'privacy change clears displayed previews before reload finishes',
    (tester) async {
      content.previews.complete(
        const HomeMediaPreviews(images: ['private.jpg']),
      );
      await mount(tester);
      final photos = find.byKey(const ValueKey('home-photos'));
      expect(tester.widget<HomeMediaCard>(photos).previews, ['private.jpg']);
      final reloaded = Completer<HomeMediaPreviews>();
      content.mediaLoader = () => reloaded.future;
      MediaLibraryUpdates.notifyChanged();
      await tester.pump();
      expect(tester.widget<HomeMediaCard>(photos).previews, isEmpty);
      reloaded.complete(const HomeMediaPreviews());
      await tester.pumpAndSettle();
      expect(tester.widget<HomeMediaCard>(photos).previews, isEmpty);
    },
  );

  testWidgets(
    'privacy change prevents an older preview request from restoring NSFW images',
    (tester) async {
      await mount(tester);
      content.mediaLoader = () async => const HomeMediaPreviews();
      MediaLibraryUpdates.notifyChanged();
      await tester.pumpAndSettle();
      content.previews.complete(
        const HomeMediaPreviews(images: ['stale-private.jpg']),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<HomeMediaCard>(find.byKey(const ValueKey('home-photos')))
            .previews,
        isEmpty,
      );
    },
  );
}
