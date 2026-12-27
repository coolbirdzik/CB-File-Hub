import 'dart:async';
import 'dart:io';

import 'package:cb_file_manager/config/languages/app_localizations_delegate.dart';
import 'package:cb_file_manager/design_system/cb_design_system.dart';
import 'package:cb_file_manager/services/local_ai/model_placement.dart';
import 'package:cb_file_manager/services/media/local_subtitle_session.dart';
import 'package:cb_file_manager/ui/components/video/local_subtitle_overlay.dart';
import 'package:cb_file_manager/services/media/media_kit_playback.dart';
import 'package:cb_file_manager/services/system/system_resources.dart';
import 'package:cb_file_manager/services/system/self_process_sampler.dart';
import 'package:cb_file_manager/ui/components/video/video_player/video_performance_overlay.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Session extends ChangeNotifier implements LocalSubtitleSession {
  @override
  void dispose({bool keepModels = true}) => super.dispose();
  @override
  SubtitleModelStatuses? modelStatuses = (
    speech: (
      name: 'Cohere Transcribe 2 Nano · 450M · Q8_0',
      placement: const ModelPlacement(
        ModelDevice.gpu,
        gpuLayers: 5,
        totalLayers: 5,
        acceleratorName: 'NVIDIA GeForce RTX 5070 Ti',
        accelerator: 'Vulkan0',
        encoder: 'Vulkan0',
      ),
    ),
    translation: (
      name: 'Hy-MT3 1.8B · Q4_K_M',
      placement: const ModelPlacement(
        ModelDevice.gpu,
        gpuLayers: 33,
        totalLayers: 33,
        acceleratorName: 'NVIDIA GeForce RTX 5070 Ti',
        accelerator: 'Vulkan0',
      ),
    ),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player implements PlaybackPlayer {
  var reads = 0;
  Completer<PlaybackFrameStats?>? pending;
  @override
  Future<PlaybackFrameStats?> frameStats() async {
    reads++;
    if (pending != null) return pending!.future;
    return (fps: 23.976, drops: 3, hwdec: 'd3d11va');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'self CPU usage is normalized and discards short or wrapped samples',
    () async {
      var wall = 0, cpu = 0;
      final sample = selfProcessSampler(
        cpuMicros: () => cpu,
        elapsedMicros: () => wall,
      );
      expect((await sample())!.cpu, isNull);
      wall = 2000000;
      cpu = 500000 * Platform.numberOfProcessors;
      final measured = (await sample())!;
      expect(measured.cpu, .25);
      expect(measured.processRamUsed, greaterThan(0));
      cpu = 10;
      wall += 2000000;
      expect((await sample())!.cpu, isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('compact Vietnamese switch and passive toast in $brightness', (
      tester,
    ) async {
      final player = _Player();
      final session = _Session();
      addTearDown(session.dispose);
      var samples = 0, taps = 0;
      var enabled = false;
      await tester.binding.setSurfaceSize(const Size(320, 560));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: brightness,
            extensions: [CbTokens.of(brightness, Colors.blue)],
          ),
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi')],
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => Column(
                children: [
                  VideoPerformanceSwitch(
                    value: enabled,
                    onChanged: (v) => update(() => enabled = v),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            onTap: () => taps++,
                            child: const ColoredBox(color: Colors.black),
                          ),
                        ),
                        if (enabled)
                          Positioned(
                            top: 12,
                            left: 12,
                            right: 12,
                            child: LocalSubtitleScope(
                              session: session,
                              child: VideoPerformanceOverlay(
                                player: player,
                                sampler: () async {
                                  samples++;
                                  return const SystemResourceSample(
                                    cpu: .125,
                                    processRamUsed: 150 << 20,
                                    gpu: .33,
                                    vramUsed: 2 << 30,
                                    ramTotal: 32 << 30,
                                  );
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final toggle = find.text('Hiện thông số hiệu năng');
      expect(toggle, findsOneWidget);
      expect(player.reads, 0);
      expect(samples, 0);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<CbSurface>(find.byType(CbSurface)).level,
        CbSurfaceLevel.overlay,
      );
      for (final text in [
        '≈ 24.0 FPS',
        'DROP 3',
        'D3D11VA',
        'CPU 12.5%',
        'RAM 150 MiB',
        'GPU 33.0%',
        'VRAM 2.00 GiB',
        'NVIDIA GeForce RTX 5070 Ti',
        'Nhận dạng',
        'Dịch',
        'Đã nạp lên GPU · 5/5 lớp · Vulkan0',
        'Mã hóa âm thanh · Vulkan0',
        'Đã nạp lên GPU · 33/33 lớp · Vulkan0',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await tester.tapAt(tester.getCenter(find.text('CPU 12.5%')));
      expect(taps, 1);
      session.modelStatuses = (
        speech: (
          name: 'Cohere Nano',
          placement: const ModelPlacement(ModelDevice.fallback),
        ),
        translation: (
          name: 'Hy-MT3',
          placement: const ModelPlacement(ModelDevice.unloaded),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('CPU dự phòng'), findsOneWidget);
      expect(find.text('Chưa nạp'), findsOneWidget);
      expect(find.textContaining('Vulkan0'), findsNothing);
      expect(player.reads, 3);
      expect(samples, 2);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(player.reads, 3);
      expect(samples, 2);
      expect(find.byType(VideoPerformanceOverlay), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('slow samples do not overlap or update after closing', (
    tester,
  ) async {
    final player = _Player()..pending = Completer<PlaybackFrameStats?>();
    final sample = Completer<SystemResourceSample?>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: VideoPerformanceOverlay(
          player: player,
          sampler: () {
            calls++;
            return sample.future;
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 6));
    expect(player.reads, 1);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    player.pending!.complete(null);
    sample.complete(const SystemResourceSample());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
