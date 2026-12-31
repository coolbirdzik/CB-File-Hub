import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cb_file_manager/design_system/primitives/cb_loading_text.dart';
import 'package:cb_file_manager/design_system/primitives/cb_surface.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/helpers/core/user_preferences.dart';
import 'package:cb_file_manager/helpers/tags/tag_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_color_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_hierarchy_manager.dart';
import 'package:cb_file_manager/helpers/tags/tag_thumbnail_manager.dart';
import 'package:cb_file_manager/models/database/database_manager.dart';
import 'package:cb_file_manager/models/database/sqlite_database_provider.dart';
import 'package:cb_file_manager/ui/controllers/selection_tags_controller.dart';
import 'package:cb_file_manager/ui/tab_manager/components/tag_dialogs.dart';
import 'package:cb_file_manager/ui/widgets/file_properties_pane.dart';
import 'package:cb_file_manager/ui/widgets/file_pane_layout.dart';
import 'package:cb_file_manager/ui/widgets/chips_input.dart';
import 'package:cb_file_manager/ui/widgets/tag_browse_section.dart';
import 'package:cb_file_manager/ui/widgets/tag_editor_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory root;
  late String first;
  late String second;
  late SelectionTagsController controller;
  late Map<String, List<String>> store;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cb_properties_test_');
    first = '${root.path}/first.txt';
    second = '${root.path}/second.txt';
    await File(first).writeAsString('first');
    await File(second).writeAsString('second');
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
    await TagManager.initialize();
    await TagHierarchyManager.instance.initialize();
    await TagThumbnailManager.instance.initialize();
  });

  tearDownAll(() async {
    await DatabaseManager.getInstance().close();
    await SqliteDatabaseProvider.closeSharedDatabase();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });

  setUp(() {
    store = {
      first: ['work'],
      second: ['personal'],
    };
    controller = SelectionTagsController(
      read: (path) async => List.of(store[path]!),
      write: (path, tags) async {
        store[path] = List.of(tags);
        return true;
      },
      changed: (_) {},
      changes: const Stream.empty(),
      createHierarchy: (_, _) async {},
    );
  });
  tearDown(() {
    EditableText.debugDeterministicCursor = false;
    controller.dispose();
  });

  Widget app(Widget child, {Locale? locale, ThemeData? theme}) => MaterialApp(
    locale: locale,
    theme: theme,
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('vi')],
    home: Scaffold(body: child),
  );

  Widget pane({
    List<String> files = const [],
    List<String> folders = const [],
    bool visible = true,
    double height = 260,
    ValueChanged<double>? resize,
    VoidCallback? close,
    Widget? child,
  }) => FilePropertiesPane(
    controller: controller,
    filePaths: files,
    folderPaths: folders,
    visible: visible,
    height: height,
    onHeightChanged: resize ?? (_) {},
    onClose: close ?? () {},
    child: child ?? const Text('file list'),
  );

  Future<void> settle(WidgetTester tester) async {
    // Filesystem and SQLite use real asynchronous I/O, outside fake test time.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    expect(controller.saving, isFalse);
    // When opened, the tag browser spins until its catalog loads from SQLite.
    final loading = find.descendant(
      of: find.byType(TagBrowseSection),
      matching: find.byType(CbLoadingText),
    );
    for (var i = 0; i < 50 && loading.evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await TagManager.getRecentTags();
    });
    await tester.pump();
  }

  test('properties pane height defaults and round trips', () async {
    final prefs = UserPreferences.instance;
    expect(await prefs.getPropertiesPaneHeight(), 260);
    await prefs.setPropertiesPaneHeight(310);
    expect(await prefs.getPropertiesPaneHeight(), 310);
  });

  test('custom pane layout is persisted through user preferences', () async {
    final prefs = UserPreferences.instance;
    expect(await prefs.getFilePaneLayout(), '');
    final layout = FilePaneLayoutNode.defaults.dock(
      FilePane.properties,
      FilePane.preview,
      FilePaneEdge.left,
    );
    expect(await prefs.setFilePaneLayout(layout.encode()), isTrue);
    final restored = FilePaneLayoutNode.decode(await prefs.getFilePaneLayout());
    expect(restored.encode(), layout.encode());
    await prefs.setFilePaneLayout('');
  });

  testWidgets('empty and folder-only selection do not offer file tag input', (
    tester,
  ) async {
    await tester.pumpWidget(app(pane()));
    await settle(tester);
    expect(
      find.text('Select a file to view its properties and tags.'),
      findsOneWidget,
    );
    expect(find.byType(ChipsInput<String>), findsNothing);
    await tester.pumpWidget(app(pane(folders: [root.path])));
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.paths, isEmpty);
    expect(find.byType(ChipsInput<String>), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });

  testWidgets(
    'Properties loads persisted tag colors before the tag library opens',
    (tester) async {
      const savedColor = Color(0xFF17314F);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'tag_colors',
        jsonEncode({'work': savedColor.toARGB32()}),
      );
      await tester.pumpWidget(app(pane(files: [first])));
      await settle(tester);
      expect(TagColorManager.instance.getTagColor('work'), savedColor);
      final chipBackground = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(TagInputChip),
              matching: find.byType(Container),
            ),
          )
          .map((widget) => widget.decoration)
          .whereType<BoxDecoration>()
          .where((decoration) => decoration.color == savedColor);
      expect(chipBackground, hasLength(1));
      expect(tester.widget<Text>(find.text('work')).style!.color, Colors.white);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      await prefs.remove('tag_colors');
      await TagColorManager.instance.initialize();
    },
  );

  testWidgets('mixed selection shows counts and applies tags only to files', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(pane(files: [first, second], folders: [root.path])),
    );
    await settle(tester);
    expect(find.text('work 1/2'), findsOneWidget);
    expect(find.text('personal 1/2'), findsOneWidget);
    expect(find.text('Tags apply only to selected files.'), findsOneWidget);
    expect(controller.paths, hasLength(2));
    await tester.tap(find.text('work 1/2'));
    await settle(tester);
    expect(store[second], ['personal', 'work']);
    expect(find.text('work 2/2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });

  for (final batch in [false, true]) {
    testWidgets(
      'typing keeps the picker stable and Save commits the draft (batch=$batch)',
      (tester) async {
        final paths = batch ? [first, second] : [first];
        await tester.runAsync(() async {
          await TagManager.setTags(first, [], notify: false);
          await TagManager.setTags(second, [], notify: false);
          await TagManager.setTags('seed', [
            'suggest-alpha',
            'suggest-alpine',
          ], notify: false);
        });
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  if (batch) {
                    showBatchAddTagDialog(context, paths);
                  } else {
                    showAddTagToFileDialog(context, first);
                  }
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await settle(tester);
        final picker = find.byType(TagEditorPicker);
        final initial = tester.widget<TagEditorPicker>(picker);
        final input = find.descendant(
          of: find.byType(ChipsInput<String>),
          matching: find.byType(EditableText),
        );
        await tester.enterText(input, 'suggest-al');
        await settle(tester);
        final popup = find.text('Suggested tags');
        final heading = tester.element(popup);
        await tester.enterText(input, 'suggest-alp');
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.element(popup), same(heading));
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.widget<TagEditorPicker>(picker), same(initial));
        await tester.enterText(input, 'unsent-draft');
        await tester.tap(find.text('Save'));
        await settle(tester);
        expect(picker, findsNothing);
        await tester.runAsync(() async {
          final db = DatabaseManager.getInstance();
          for (final path in paths) {
            expect(await db.getTagsForFile(path), ['unsent-draft']);
            await TagManager.setTags(path, [], notify: false);
          }
          await TagManager.setTags('seed', [], notify: false);
        });
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      },
    );
  }

  for (final mode in ['bottom', 'modal', 'batch modal']) {
    testWidgets('tag filters preserve the browser in $mode mode', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(380, 520));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        app(
          mode != 'bottom'
              ? Builder(
                  builder: (context) => TextButton(
                    onPressed: () {
                      if (mode == 'modal') {
                        showAddTagToFileDialog(context, first);
                      } else {
                        showBatchAddTagDialog(context, [first, second]);
                      }
                    },
                    child: const Text('Open tag editor'),
                  ),
                )
              : pane(files: [first]),
          locale: mode == 'bottom' ? const Locale('vi') : null,
          theme: mode == 'bottom' ? ThemeData.dark() : null,
        ),
      );
      await settle(tester);
      if (mode != 'bottom') {
        await tester.tap(find.text('Open tag editor'));
        await settle(tester);
      }

      final picker = find.byType(TagEditorPicker);
      expect(picker, findsOneWidget);
      final recent = find.byKey(const ValueKey('tag-picker-tab-recent'));
      final all = find.byKey(const ValueKey('tag-picker-tab-all'));
      final popular = find.byKey(const ValueKey('tag-picker-tab-popular'));
      final favorites = find.byKey(const ValueKey('tag-picker-tab-favorites'));
      expect(tester.widget<CbSurface>(all).selected, isTrue);
      expect(tester.widget<CbSurface>(recent).selected, isFalse);
      final browser = find.byType(TagBrowseSection);
      final browserState = tester.state(browser);

      for (final filter in [recent, popular, favorites, all]) {
        await tester.ensureVisible(filter);
        await tester.tap(filter);
        await tester.pumpAndSettle();
        expect(tester.widget<CbSurface>(filter).selected, isTrue);
        expect(tester.state(browser), same(browserState));
      }
      if (mode != 'bottom') {
        final originalHeight = tester.getSize(browser).height;
        await tester.tap(find.byTooltip('Maximize'));
        await tester.pumpAndSettle();
        expect(tester.getSize(browser).height, greaterThan(originalHeight));
        expect(tester.state(browser), same(browserState));
        await tester.tap(find.byTooltip('Restore'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    });
  }

  testWidgets('all and recent tags use the available height in modal layout', (
    tester,
  ) async {
    final tags = List.generate(16, (index) => 'Tag $index');
    await tester.runAsync(() => TagManager.setTags('height-seed', tags));
    addTearDown(() => TagManager.setTags('height-seed', [], notify: false));
    await tester.pumpWidget(
      app(
        Center(
          child: SizedBox(
            height: 360,
            child: TagEditorPicker(
              recentTags: Future.value(tags),
              selectedTags: const [],
              onTagSelected: (_) {},
              onTagDeselected: (_) {},
              fillHeight: true,
            ),
          ),
        ),
      ),
    );
    await settle(tester);

    final list = find.byType(ListView);
    final allHeight = tester.getSize(list).height;
    expect(allHeight, greaterThan(240));
    await tester.tap(find.byKey(const ValueKey('tag-picker-tab-recent')));
    await tester.pumpAndSettle();
    expect(tester.getSize(list).height, allHeight);
  });

  testWidgets('tag filters share search and assignment, and stars persist', (
    tester,
  ) async {
    const tags = ['Filter Recent', 'Filter Favorite', 'Filter Other'];
    await tester.runAsync(() async {
      await TagManager.setTags('filter-seed', tags.take(2).toList());
      await TagManager.addStandaloneTag(tags[2]);
    });
    addTearDown(() => TagManager.setTags('filter-seed', [], notify: false));
    addTearDown(() => TagManager.removeStandaloneTag(tags[2]));
    final prefs = await SharedPreferences.getInstance();
    addTearDown(() => prefs.remove('favorite_tag_names'));
    addTearDown(() => prefs.remove('tag_browse_view_mode'));
    final recent = Future.value(['filter recent']);
    final assigned = <String>[];
    Widget picker() => app(
      StatefulBuilder(
        builder: (context, setState) => TagEditorPicker(
          recentTags: recent,
          selectedTags: assigned,
          onTagSelected: (tag) => setState(() => assigned.add(tag)),
          onTagDeselected: (tag) => setState(() => assigned.remove(tag)),
        ),
      ),
    );
    await tester.pumpWidget(picker());
    await settle(tester);

    final favorite = find.text(tags[1]);
    final other = find.text(tags[2]);
    final recentTag = find.text(tags[0]);
    final star = find.byKey(const ValueKey('tag-favorite-filter favorite'));
    final favorites = find.byKey(const ValueKey('tag-picker-tab-favorites'));
    expect(recentTag, findsOneWidget);
    expect(other, findsOneWidget);
    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(assigned, isEmpty);

    await tester.tap(find.byKey(const ValueKey('tag-picker-tab-recent')));
    await tester.pumpAndSettle();
    expect(recentTag, findsOneWidget);
    expect(other, findsNothing);
    expect(favorite, findsNothing);
    await tester.tap(recentTag);
    await tester.pumpAndSettle();
    expect(assigned, [tags[0]]);

    await tester.tap(find.byKey(const ValueKey('tag-picker-tab-popular')));
    await settle(tester);
    expect(recentTag, findsOneWidget);
    expect(favorite, findsOneWidget);
    expect(other, findsNothing);

    await tester.tap(favorites);
    await tester.pumpAndSettle();
    expect(favorite, findsOneWidget);
    expect(recentTag, findsNothing);
    await tester.tap(find.byTooltip('Grid Mode'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    final search = find.byType(TextField);
    await tester.enterText(search, 'Other');
    await tester.pumpAndSettle();
    expect(favorite, findsNothing);
    expect(other, findsNothing);
    await tester.tap(find.byKey(const ValueKey('tag-picker-tab-all')));
    await tester.pumpAndSettle();
    expect(other, findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(picker());
    await settle(tester);
    await tester.tap(favorites);
    await tester.pumpAndSettle();
    expect(favorite, findsOneWidget);
    expect(recentTag, findsNothing);
    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(favorite, findsNothing);
    expect(prefs.getStringList('favorite_tag_names'), isEmpty);
    expect(assigned, [tags[0]]);
  });

  testWidgets(
    'input saves immediately and switching selection discards draft',
    (tester) async {
      var selected = [first];
      late StateSetter update;
      await tester.pumpWidget(
        app(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return pane(files: selected);
            },
          ),
        ),
      );
      await settle(tester);
      final picker = find.byType(TagEditorPicker);
      final initialPicker = tester.widget<TagEditorPicker>(picker);
      final recentSnapshot = initialPicker.recentTags;
      final input = find.descendant(
        of: find.byType(ChipsInput<String>),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(input);
      await tester.enterText(input, 'urgent');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(store[first], ['work', 'urgent']);
      expect(
        identical(
          recentSnapshot,
          tester.widget<TagEditorPicker>(picker).recentTags,
        ),
        isTrue,
      );
      final editable = tester.widget<EditableText>(
        find.descendant(
          of: find.byType(ChipsInput<String>),
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.focusNode.hasFocus, isTrue);
      await tester.enterText(input, 'uncommitted');
      update(() => selected = [second]);
      await settle(tester);
      expect(
        identical(
          recentSnapshot,
          tester.widget<TagEditorPicker>(picker).recentTags,
        ),
        isFalse,
      );
      final state = tester.state<ChipsInputState<String>>(
        find.byType(ChipsInput<String>),
      );
      expect(state.controller.textWithoutReplacements, isEmpty);
      expect(store[second], ['personal']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets(
    'saving a tag keeps the input position, focus and scroll offset stable',
    (tester) async {
      final started = Completer<void>();
      final finish = Completer<void>();
      addTearDown(() {
        if (!finish.isCompleted) finish.complete();
      });
      controller.dispose();
      controller = SelectionTagsController(
        read: (path) async => List.of(store[path]!),
        write: (path, tags) async {
          started.complete();
          await finish.future;
          store[path] = List.of(tags);
          return true;
        },
        changed: (_) {},
        changes: const Stream.empty(),
      );
      await tester.pumpWidget(app(pane(files: [first])));
      await settle(tester);
      final input = find.descendant(
        of: find.byType(ChipsInput<String>),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(input);
      await tester.tap(input);
      await tester.pumpAndSettle();
      final state = tester.state<ChipsInputState<String>>(
        find.byType(ChipsInput<String>),
      );
      final editable = tester.widget<EditableText>(
        find.descendant(of: input, matching: find.byType(EditableText)),
      );
      final scroll = Scrollable.of(tester.element(input)).position;
      final offset = scroll.pixels;
      final top = tester.getTopLeft(input);
      final height = tester.getSize(input).height;
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '\uFFFEnew',
          selection: TextSelection.collapsed(offset: 4),
        ),
      );
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await started.future;
      await tester.pump();
      expect(controller.saving, isTrue);
      expect(state.controller.textWithoutReplacements, isEmpty);
      expect(state.controller.values, ['work', 'new']);
      expect(find.text('new'), findsOneWidget);
      expect(tester.getTopLeft(input), top);
      expect(tester.getSize(input).height, height);
      expect(scroll.pixels, offset);
      expect(editable.focusNode.hasFocus, isTrue);
      expect(
        identical(
          tester.state<ChipsInputState<String>>(
            find.byType(ChipsInput<String>),
          ),
          state,
        ),
        isTrue,
      );
      finish.complete();
      await settle(tester);
      expect(store[first], ['work', 'new']);
      expect(state.controller.values, ['work', 'new']);
      expect(tester.getTopLeft(input), top);
      expect(tester.getSize(input).height, height);
      expect(scroll.pixels, offset);
      expect(editable.focusNode.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets('typing keeps tag suggestions visible during the next debounce', (
    tester,
  ) async {
    const expectedSuggestions = ['suggest-alpha', 'suggest-alpine'];
    expect(
      await tester.runAsync(
        () => TagManager.setTags(first, expectedSuggestions),
      ),
      isTrue,
    );
    await tester.pumpWidget(app(pane(files: [first])));
    await settle(tester);
    final input = find.descendant(
      of: find.byType(ChipsInput<String>),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(input);
    await tester.tap(input);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '\uFFFEsuggest-al',
        selection: TextSelection.collapsed(offset: 11),
      ),
    );
    // Fire the debounce in fake time, then wait for the actual SQLite result.
    // A fixed number of pumps (or pumpAndSettle) cannot wait for real I/O,
    // especially while other test files are loading the machine.
    await tester.pump(const Duration(milliseconds: 100));
    final chipsInput = find.byType(ChipsInput<String>);
    final ioWait = Stopwatch()..start();
    while (ioWait.elapsed < const Duration(seconds: 5) &&
        !expectedSuggestions.every(
          tester.widget<ChipsInput<String>>(chipsInput).suggestions.contains,
        )) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    // Suggestions insert their overlay in a post-frame callback.
    await tester.pump();
    final suggestions = tester
        .widget<ChipsInput<String>>(chipsInput)
        .suggestions;
    expect(suggestions, containsAll(expectedSuggestions));
    final overlayHeading = find.text('Suggested tags');
    expect(overlayHeading, findsOneWidget);
    final headingElement = tester.element(overlayHeading);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '\uFFFEsuggest-alp',
        selection: TextSelection.collapsed(offset: 12),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      tester
          .widget<ChipsInput<String>>(find.byType(ChipsInput<String>))
          .suggestions,
      suggestions,
    );
    expect(overlayHeading, findsOneWidget);
    expect(identical(tester.element(overlayHeading), headingElement), isTrue);
    // An empty draft must still dismiss the popup immediately.
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '\uFFFE',
        selection: TextSelection.collapsed(offset: 1),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(overlayHeading, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => TagManager.setTags(first, []));
    await settle(tester);
  });

  testWidgets(
    'hot reload and docking properties preserve a tag draft and stable layout',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final layout = FilePaneLayoutController();
      addTearDown(layout.dispose);
      var layoutBuilds = 0;
      await tester.pumpWidget(
        app(
          FilePropertiesPane(
            controller: controller,
            filePaths: [first],
            folderPaths: const [],
            visible: true,
            height: 260,
            onHeightChanged: (_) {},
            onClose: () {},
            headerLeading: const FilePaneDragHandle(pane: FilePane.properties),
            paneLayoutBuilder: (context, panel) {
              layoutBuilds++;
              return FilePaneLayout(
                controller: layout,
                files: const Text('file list'),
                preview: const SizedBox(),
                properties: panel,
                previewVisible: true,
                propertiesVisible: true,
                previewWidth: 360,
                propertiesHeight: 260,
              );
            },
            child: const SizedBox(),
          ),
        ),
      );
      await settle(tester);
      final input = find.descendant(
        of: find.byType(ChipsInput<String>),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(input);
      await tester.enterText(input, 'uncommitted');
      final before = tester.state<ChipsInputState<String>>(
        find.byType(ChipsInput<String>),
      );
      final paneBefore = tester.state(find.byType(FilePropertiesPane));
      final reassembly = tester.binding.reassembleApplication();
      await tester.pump();
      await reassembly;
      await settle(tester);
      expect(
        identical(tester.state(find.byType(FilePropertiesPane)), paneBefore),
        isTrue,
      );
      expect(
        identical(
          tester.state<ChipsInputState<String>>(
            find.byType(ChipsInput<String>),
          ),
          before,
        ),
        isTrue,
      );
      expect(before.controller.textWithoutReplacements, 'uncommitted');
      layout.update(
        layout.value.dock(
          FilePane.properties,
          FilePane.files,
          FilePaneEdge.left,
        ),
        persist: false,
      );
      await settle(tester);
      final after = tester.state<ChipsInputState<String>>(
        find.byType(ChipsInput<String>),
      );
      expect(identical(before, after), isTrue);
      expect(after.controller.textWithoutReplacements, 'uncommitted');
      final buildsBeforeSaving = layoutBuilds;
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(store[first], ['work', 'uncommitted']);
      expect(layoutBuilds, buildsBeforeSaving);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets(
    'resize clamps to half, collapse preserves list element and narrow layout fits',
    (tester) async {
      var visible = true;
      var height = 260.0;
      late StateSetter update;
      const listKey = ValueKey('persistent-list');
      await tester.pumpWidget(
        app(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return pane(
                visible: visible,
                height: height,
                resize: (value) => setState(() => height = value),
                close: () => setState(() => visible = false),
                child: ListView(
                  key: listKey,
                  children: List.generate(100, (i) => Text('row $i')),
                ),
              );
            },
          ),
        ),
      );
      await settle(tester);
      final element = tester.element(find.byKey(listKey));
      await tester.drag(
        find.byKey(const ValueKey('properties-pane-resize')),
        const Offset(0, -500),
      );
      await settle(tester);
      expect(height, lessThanOrEqualTo(300));
      await tester.tap(find.byTooltip('Collapse properties and tags'));
      await settle(tester);
      expect(identical(tester.element(find.byKey(listKey)), element), isTrue);
      update(() => visible = true);
      await settle(tester);
      expect(identical(tester.element(find.byKey(listKey)), element), isTrue);
      await tester.binding.setSurfaceSize(const Size(400, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app(pane(files: [first, second])));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );
}
