import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/services/ai/agent_tool_catalog.dart';
import 'package:cb_file_manager/services/ai/temp_folder_skill.dart';
import 'package:cb_file_manager/services/ai/tool_executor.dart';
import 'package:cb_file_manager/services/disk_cleaner/app_storage/running_processes.dart';
import 'package:cb_file_manager/services/disk_cleaner/temp_folder_analysis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 9, 12);
  late Directory root;
  var measureCalls = 0;

  setUp(() {
    root = Directory.systemTemp.createTempSync('temp_skill_');
    measureCalls = 0;
  });
  tearDown(() => root.deleteSync(recursive: true));

  TempEntryMeasure entry(String name, int ageDays, int mb, {int locked = 0}) =>
      TempEntryMeasure(
        // Owners are read from the segment after `Temp`, as on a real
        // machine; the measure function is faked, so the path need not exist.
        path: 'C:\\Users\\me\\AppData\\Local\\Temp\\$name',
        name: name,
        isDirectory: true,
        bytes: mb * 1024 * 1024,
        files: 3,
        lastActivity: now.subtract(Duration(days: ageDays)),
        lockedFiles: locked,
        probedFiles: 4,
      );

  TempFolderSkill skill() => TempFolderSkill(
    now: () => now,
    tempRoots: () => [root.path],
    processSnapshot: () => const RunningProcesses(
      operatingSystem: 'windows',
      executables: ['dart.exe', 'teraboxhost.exe'],
    ),
    measure: (folder) async {
      measureCalls++;
      return (
        entries: [
          entry('flutter_tools.aaaa1111', 12, 350),
          entry('flutter_tools.bbbb2222', 0, 170),
          entry('TeraBox', 3, 15, locked: 2),
          entry('DockerDesktop', 18, 225),
        ],
        complete: true,
      );
    },
  );

  test('summary lists groups with verdicts and evidence', () async {
    final result = await skill().execute({});
    expect(result['ok'], isTrue);
    expect(result['entries'], 4);
    final verdicts = result['verdicts']! as Map;
    expect((verdicts['CLEAN'] as Map)['count'], 2);
    expect((verdicts['KEEP'] as Map)['count'], 2);
    final groups = (result['groups']! as List).cast<Map<String, Object?>>();
    expect(groups.first['family'], 'flutter_tools.*');
    expect(groups.first['owner'], 'Flutter');
    expect(groups.first['app_running'], isTrue);
    expect(groups.first['reasons'], contains('per_run_folder'));
    final terabox = groups.singleWhere((g) => g['family'] == 'TeraBox');
    expect(terabox['reasons'], contains('open_files'));
    // Honest wording only.
    expect(jsonEncode(result).toLowerCase(), isNot(contains('unused')));
  });

  test('drill-down lists exact CLEAN paths and reuses the cache', () async {
    final tool = skill();
    await tool.execute({});
    final clean = await tool.execute({'verdict': 'clean'});
    final items = (clean['items']! as List).cast<Map<String, Object?>>();
    expect(items.map((i) => i['path']), [
      endsWith('flutter_tools.aaaa1111'),
      endsWith('DockerDesktop'),
    ]);
    expect(items.every((i) => i['verdict'] == 'CLEAN'), isTrue);
    expect(measureCalls, 1);

    final group = await tool.execute({'group': 'g1'});
    expect((group['items']! as List), hasLength(2));

    await tool.execute({'refresh': true});
    expect(measureCalls, 2);
  });

  test('a small page budget pages instead of overflowing', () async {
    final tool = skill();
    final small = await tool.execute({}, maxChars: 1500);
    final groups = small['groups']! as List;
    expect(groups, isNotEmpty);
    expect(groups.length, lessThan(3));
    expect(small['next_offset'], groups.length);
    expect(jsonEncode(small).length, lessThan(2200));

    final rest = await tool.execute({
      'offset': small['next_offset'],
    }, maxChars: 1500);
    expect((rest['groups']! as List), isNotEmpty);
  });

  test('refuses folders outside the temp folder and bad arguments', () async {
    final outside = await skill().execute({'folder': r'C:\Windows'});
    expect(outside['ok'], isFalse);
    final escape = await skill().execute({'folder': '..'});
    expect(escape['ok'], isFalse);
    expect((await skill().execute({'path': 'x'}))['ok'], isFalse);
    expect((await skill().execute({'verdict': 'DELETE'}))['ok'], isFalse);
    expect((await skill().execute({'limit': -1}))['ok'], isFalse);
  });

  test('a subfolder of temp can be analysed', () async {
    Directory('${root.path}${Platform.pathSeparator}claude').createSync();
    String? measured;
    final tool = TempFolderSkill(
      now: () => now,
      tempRoots: () => [root.path],
      processSnapshot: () =>
          const RunningProcesses(operatingSystem: 'windows', executables: []),
      measure: (folder) async {
        measured = folder;
        return (entries: <TempEntryMeasure>[], complete: true);
      },
    );
    final result = await tool.execute({'folder': 'claude'});
    expect(result['ok'], isTrue);
    expect(measured, endsWith('claude'));
  });

  test('registered as a desktop cleaner tool and dispatched', () async {
    AgentToolCatalog.debugIsMobile = false;
    addTearDown(() => AgentToolCatalog.debugIsMobile = null);
    expect(AgentToolCatalog.names, contains(TempFolderSkill.toolName));
    final executor = ToolExecutor(tempFolderSkill: skill());
    executor.beginTurn(currentPath: root.path, isCancelled: () => false);
    final result = await executor.execute(
      const ToolCall(name: 'analyze_temp_folder', arguments: {}),
    );
    expect(result.success, isTrue);
    expect(jsonDecode(result.output)['entries'], 4);

    final guide = await executor.execute(
      const ToolCall(name: 'get_tool_guide', arguments: {'topic': 'temp'}),
    );
    expect(guide.output, contains('analyze_temp_folder'));
    expect(guide.output, contains('Never call an entry "unused"'));

    AgentToolCatalog.debugIsMobile = true;
    expect(AgentToolCatalog.names, isNot(contains(TempFolderSkill.toolName)));
  });
}
