import 'dart:convert';
import 'dart:io';

import 'package:cb_file_manager/services/disk_cleaner/xcode/simulator_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _gb = 1024 * 1024 * 1024;
const _mb = 1024 * 1024;
const _rt = 'com.apple.CoreSimulator.SimRuntime';

Map<String, Object?> _device(
  String udid,
  String name, {
  required bool available,
  String state = 'Shutdown',
  int bytes = 16 * _mb,
}) => {
  if (!available)
    'availabilityError':
        'runtime profile not found using “System” match policy',
  'dataPath': '/Users/me/Library/Developer/CoreSimulator/Devices/$udid/data',
  'dataPathSize': bytes,
  'udid': udid,
  'isAvailable': available,
  'state': state,
  'name': name,
};

Map<String, Object?> _image(
  String id,
  String runtime,
  String version,
  String build, {
  String state = 'Ready',
  int bytes = 8 * _gb,
  String? lastUsedAt,
  String? unusable,
  String? asset,
}) => {
  'build': build,
  'deletable': true,
  'identifier': id,
  'kind': 'Patchable Cryptex Disk Image',
  'runtimeIdentifier': '$_rt.$runtime',
  'sizeBytes': bytes,
  'state': state,
  'version': version,
  'path': '/System/Library/AssetsV2/runtime/${asset ?? id}.asset/AssetData',
  'lastUsedAt': ?lastUsedAt,
  'unusableErrorMessage': ?unusable,
};

/// The shape `simctl` printed on a Mac with Xcode 26 and iOS 27 betas.
String _list({String booted = 'Shutdown'}) => jsonEncode({
  'runtimes': [
    {
      'isAvailable': true,
      'version': '26.5',
      'buildversion': '23F77',
      'identifier': '$_rt.iOS-26-5',
      'platform': 'iOS',
      'name': 'iOS 26.5',
    },
  ],
  'devices': {
    '$_rt.iOS-26-5': [
      _device('A1', 'Store Capture iPhone', available: true, bytes: 4 * _gb),
      _device('A2', 'iPhone 17', available: true, state: booted),
    ],
    '$_rt.iOS-27-0': [
      _device('B1', 'iPhone 18 Pro', available: false, bytes: 6 * _gb),
    ],
    '$_rt.iOS-18-3': [
      _device('C1', 'iPhone 16 Pro Max', available: false, bytes: 15 * _mb),
    ],
  },
});

String _images() => jsonEncode({
  'R1': _image('R1', 'iOS-27-2', '27.2', '24B8117', asset: 'shared'),
  // An unusable copy on the same asset as R1, as macOS left one behind.
  'R2': _image(
    'R2',
    'iOS-27-2',
    '27.2',
    '24B8117',
    state: 'Unusable',
    unusable: 'Cryptex Mount Preferred',
    asset: 'shared',
  ),
  'R3': _image('R3', 'iOS-27-0', '27.0', '24A434', bytes: 7 * _gb),
  'R4': _image(
    'R4',
    'iOS-26-5',
    '26.5',
    '23F77',
    lastUsedAt: '2026-12-09T05:33:05Z',
  ),
});

void main() {
  test('sorts runtimes and simulators by what deleting them means', () {
    final report = SimulatorReport.parse(_list(), _images());
    final reasons = {for (final item in report.items) item.id: item.reason};
    expect(reasons, {
      'R1': SimulatorReason.unsupportedRuntime,
      'R2': SimulatorReason.unusableRuntime,
      'R3': SimulatorReason.unsupportedRuntime,
      'R4': SimulatorReason.installedRuntime,
      // Its runtime image is still here: another Xcode may run it.
      'B1': SimulatorReason.unsupportedDevice,
      // Nothing can ever boot it again.
      'C1': SimulatorReason.orphanDevice,
    });
    // Only what can never be used again starts checked.
    expect(
      report.items.where((i) => i.reason.selectedByDefault).map((i) => i.id),
      unorderedEquals(['R2', 'C1']),
    );
    final r2 = report.items.singleWhere((i) => i.id == 'R2');
    expect(r2.name, 'iOS 27.2');
    expect(r2.detail, '24B8117');
    expect(r2.message, 'Cryptex Mount Preferred');
    final b1 = report.items.singleWhere((i) => i.id == 'B1');
    expect(b1.name, 'iPhone 18 Pro');
    expect(b1.detail, 'iOS 27.0');
    expect(b1.bytes, 6 * _gb);
    expect(
      report.items.singleWhere((i) => i.id == 'R4').lastUsedAt,
      DateTime.utc(2026, 12, 9, 5, 33, 5),
    );
    // Simulators the installed Xcode runs are only counted.
    expect(report.items.map((i) => i.id), isNot(contains('A1')));
    expect(report.deviceBytes, 4 * _gb + 16 * _mb + 6 * _gb + 15 * _mb);
    // Runtimes first, each list largest first.
    expect(report.items.first.kind, SimulatorItemKind.runtime);
    expect(report.items.last.id, 'C1');
  });

  test('never offers a booted simulator or the runtime it runs on', () {
    final report = SimulatorReport.parse(_list(booted: 'Booted'), _images());
    expect(report.items.map((i) => i.id), isNot(contains('A2')));
    expect(report.items.map((i) => i.id), isNot(contains('R4')));
  });

  test('without Xcode simctl is reported as not installed', () async {
    final tool = SimulatorTool(
      run: (args, timeout) async => ProcessResult(
        1,
        72,
        '',
        'xcrun: error: unable to find utility "simctl", not a developer '
            'tool or in PATH',
      ),
    );
    expect((await tool.load()).status, SimulatorStatus.notInstalled);
  });

  test('deletes through simctl only what a fresh read still offers', () async {
    final calls = <List<String>>[];
    var booted = 'Shutdown';
    final tool = SimulatorTool(
      run: (args, timeout) async {
        calls.add(args);
        if (args.first == 'list') {
          return ProcessResult(1, 0, _list(booted: booted), '');
        }
        if (args.take(2).join(' ') == 'runtime list') {
          return ProcessResult(1, 0, _images(), '');
        }
        return ProcessResult(1, 0, '', '');
      },
    );
    // R4 is picked, then its simulator boots before the clean.
    booted = 'Booted';
    final result = await tool.delete({
      'runtime:R2',
      'runtime:R4',
      'device:B1',
      'device:C1',
    });
    final deletes = calls.where(
      (c) => c.first == 'delete' || (c.length > 1 && c[1] == 'delete'),
    );
    expect(deletes, [
      ['delete', 'B1', 'C1'],
      // R1 still uses its asset.
      ['runtime', 'delete', 'R2', '--keep-asset'],
    ]);
    expect(result.deleted, {'device:B1', 'device:C1', 'runtime:R2'});
    expect(result.errors, isEmpty);
  });

  test('a failed delete is reported and not counted', () async {
    final tool = SimulatorTool(
      run: (args, timeout) async {
        if (args.first == 'list') return ProcessResult(1, 0, _list(), '');
        if (args.take(2).join(' ') == 'runtime list') {
          return ProcessResult(1, 0, _images(), '');
        }
        return ProcessResult(1, 1, '', 'Permission denied');
      },
    );
    final result = await tool.delete({'runtime:R2'});
    expect(result.deleted, isEmpty);
    expect(result.errors, ['Permission denied']);
  });

  test('runtime names from identifiers', () {
    expect(SimulatorReport.runtimeName('$_rt.watchOS-11-2'), 'watchOS 11.2');
    expect(SimulatorReport.platformOf('$_rt.xrOS-2-0'), 'xrOS');
  });

  test(
    'a runtime sharing its asset frees nothing and keeps the asset',
    () async {
      final report = SimulatorReport.parse(_list(), _images());
      expect(report.items.singleWhere((i) => i.id == 'R2').bytes, 0);
      expect(report.items.singleWhere((i) => i.id == 'R1').bytes, 0);
      expect(report.items.singleWhere((i) => i.id == 'R3').bytes, 7 * _gb);

      Future<List<List<String>>> deletes(Set<String> keys) async {
        final calls = <List<String>>[];
        await SimulatorTool(
          run: (args, timeout) async {
            calls.add(args);
            return switch (args) {
              ['list', ...] => ProcessResult(1, 0, _list(), ''),
              ['runtime', 'list', ...] => ProcessResult(1, 0, _images(), ''),
              _ => ProcessResult(1, 0, '', ''),
            };
          },
        ).delete(keys);
        return [
          for (final c in calls)
            if (c.contains('delete')) c,
        ];
      }

      // Alone, the unusable copy goes and the working runtime keeps its asset.
      expect(await deletes({'runtime:R2'}), [
        ['runtime', 'delete', 'R2', '--keep-asset'],
      ]);
      // Both: the asset goes with the last of them.
      final both = await deletes({'runtime:R1', 'runtime:R2'});
      expect(both.first.last, '--keep-asset');
      expect(both.last.last, isNot('--keep-asset'));
      // A runtime of its own takes its asset along.
      expect(await deletes({'runtime:R3'}), [
        ['runtime', 'delete', 'R3'],
      ]);
    },
  );

  test('an output shape it does not know reads as failed', () async {
    final tool = SimulatorTool(
      run: (args, timeout) async => ProcessResult(
        1,
        0,
        args.first == 'list' ? '{"devices": [], "runtimes": {}}' : '{}',
        '',
      ),
    );
    final report = await tool.load();
    expect(report.status, SimulatorStatus.failed);
    expect(report.items, isEmpty);
  });
}
