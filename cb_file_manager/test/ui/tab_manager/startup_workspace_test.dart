import 'package:cb_file_manager/core/service_locator.dart';
import 'package:cb_file_manager/services/tab_activity/tab_activity_manager.dart';
import 'package:cb_file_manager/services/torrent/torrent_launch_request.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_manager.dart';
import 'package:cb_file_manager/ui/tab_manager/core/tab_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the initial state has all tabs and the saved focus without add events',
    () async {
      final activity = TabActivityManager();
      locator.registerSingleton<TabActivityManager>(activity);
      addTearDown(() async {
        await locator.unregister<TabActivityManager>();
        activity.dispose();
      });
      final paths = List.generate(100, (index) => '/folder/$index');
      final initial = TabScreen.initialTabState((
        paths: paths,
        activePath: paths[72],
        drawerPinned: true,
      ));
      final tabs = TabManagerBloc(initialState: initial);
      final events = <TabManagerState>[];
      tabs.stream.listen(events.add);
      expect(tabs.state.tabs.map((tab) => tab.path), paths);
      expect(
        tabs.state.tabs.map((tab) => tab.id).toSet(),
        hasLength(paths.length),
      );
      expect(tabs.state.activeTab?.path, paths[72]);
      expect(activity.focusedTabId, tabs.state.activeTabId);
      expect(
        activity.stateOf(tabs.state.tabs.last.id),
        TabActivityState.backgroundActive,
      );
      await tabs.close();
      expect(events, isEmpty);
    },
  );

  test(
    'restoring does not replay torrent requests or collapse duplicate paths',
    () async {
      final source = TorrentLaunchRequest.pathFor(
        'magnet:?xt=urn:btih:${'1' * 40}',
      );
      final state = TabScreen.initialTabState((
        paths: ['#home', source, '#home'],
        activePath: '#home',
        drawerPinned: false,
      ));
      final tabs = TabManagerBloc(initialState: state);
      addTearDown(tabs.close);
      expect(tabs.state.activeTabId, state.tabs.last.id);
      expect(state.tabs[1].path, '#torrents');
      expect(state.tabs[1].pendingTorrentSources, isEmpty);
      final switched = tabs.stream.first;
      tabs.add(OpenTorrentLibrary(activate: true));
      expect((await switched).activeTabId, state.tabs[1].id);
      expect(tabs.state.tabs, hasLength(3));
    },
  );

  test(
    'an empty phone starts on Home and desktop keeps its empty workspace',
    () {
      const empty = (paths: <String>[], activePath: null, drawerPinned: false);
      expect(TabScreen.initialTabState(empty).tabs, isEmpty);
      final phone = TabScreen.initialTabState(empty, homeWhenEmpty: true);
      expect(phone.activeTab?.path, '#home');
      expect(phone.activeTabId, phone.tabs.single.id);
    },
  );
}
