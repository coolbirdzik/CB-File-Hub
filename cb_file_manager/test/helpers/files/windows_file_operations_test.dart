import 'dart:async';
import 'dart:io';

import 'package:cb_file_manager/helpers/files/windows_file_operations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cb_file_manager/file_operations');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'elevated delete sends only the supplied paths and elevation flag',
    () async {
      MethodCall? captured;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            captured = call;
            return true;
          });

      const paths = <String>[r'E:\protected\one', r'E:\protected\two'];
      final result = await WindowsFileOperations.deleteItems(
        sources: paths,
        permanent: true,
        silent: true,
        requireElevation: true,
        timeout: const Duration(milliseconds: 1),
      );

      expect(result, isTrue);
      expect(captured?.method, 'deleteItems');
      expect(captured?.arguments, <String, Object>{
        'sources': paths,
        'permanent': true,
        'silent': true,
        'requireElevation': true,
      });
    },
  );

  test(
    'recycle retry preserves its mode and reports per-target access errors',
    () async {
      MethodCall? captured;
      const path = r'C:\protected\cache';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            captured = call;
            return {
              'success': false,
              'items': [
                {'source': path, 'errorCode': 5},
              ],
            };
          });
      final errors = <String, Object>{};
      final result = await WindowsFileOperations.deleteItems(
        sources: [path],
        permanent: false,
        requireElevation: true,
        onError: (path, error) => errors[path] = error,
      );
      expect(result, isFalse);
      expect((captured!.arguments as Map)['permanent'], isFalse);
      expect((captured!.arguments as Map)['requireElevation'], isTrue);
      expect((captured!.arguments as Map)['returnResults'], isTrue);
      expect((errors[path] as FileSystemException).osError!.errorCode, 5);
    },
  );

  group('followed delete', () {
    late Completer<Object?> native;
    late List<MethodCall> deletes;
    late Map<String, Object?>? Function(int poll) progressAt;
    late int polls;

    setUp(() {
      native = Completer<Object?>();
      deletes = [];
      polls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'deleteItems') {
              deletes.add(call);
              return native.future;
            }
            expect(call.method, 'deleteProgress');
            expect(
              call.arguments,
              (deletes.single.arguments as Map)['progressId'],
            );
            return progressAt(polls++);
          });
    });

    Map<String, Object?> counting(int ticks) => {
      'ticks': ticks,
      'total': 0,
      'done': 0,
      'completed': 0,
      'current': '',
    };

    test('outlives its timeout while the Shell keeps reporting', () async {
      progressAt = (poll) {
        if (poll == 5) native.complete(true);
        return counting(poll * 1000);
      };
      final seen = <int>[];
      final clock = Stopwatch()..start();
      final ok = await WindowsFileOperations.deleteItems(
        sources: [r'C:\big'],
        timeout: const Duration(milliseconds: 250),
        onProgress: (progress) => seen.add(progress.counted),
      );
      expect(ok, isTrue);
      expect(clock.elapsed, greaterThan(const Duration(milliseconds: 250)));
      expect(seen, containsAllInOrder([1000, 2000, 3000, 4000]));
      // The native side must not apply the old fixed limit either.
      expect((deletes.single.arguments as Map)['timeoutMs'], isNull);
    });

    test('gives up once the Shell has gone silent', () async {
      progressAt = (_) => counting(7);
      final ok = await WindowsFileOperations.deleteItems(
        sources: [r'C:\hung'],
        timeout: const Duration(milliseconds: 250),
        onProgress: (_) {},
      );
      expect(ok, isFalse);
      native.complete(true);
    });

    test('allows a silent move in proportion to the counting', () async {
      // Counted for about 300 ms, then silent for about 900 ms.
      progressAt = (poll) {
        if (poll == 12) native.complete(true);
        return poll < 2
            ? counting(poll * 1000)
            : {...counting(2000), 'total': 2000, 'current': r'C:\big'};
      };
      final ok = await WindowsFileOperations.deleteItems(
        sources: [r'C:\big'],
        timeout: const Duration(milliseconds: 250),
        onProgress: (_) {},
      );
      expect(ok, isTrue);
    });
  });
}
