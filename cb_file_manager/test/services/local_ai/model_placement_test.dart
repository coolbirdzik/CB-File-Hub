import 'package:cb_file_manager/services/local_ai/model_placement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('actual offload count and audio encoder survive split stderr writes', () {
    final log = LlamaLoadReport()
      ..add('llama_prepare_model_devices: using device Vulkan0 (RTX)\n')
      ..add('load_tensors: offloa')
      ..add(
        'ded 5/5 layers to GPU\r\nload_tensors: CPU_Mapped model buffer size = 17 MiB\n',
      )
      ..add('mtmd_backends: using Vulkan0 backend\n');
    final status = log.finish(requestedGpu: true);
    expect(status.device, ModelDevice.gpu);
    expect(status.accelerator, 'Vulkan0');
    expect(status.acceleratorName, 'RTX');
    expect(status.encoder, 'Vulkan0');
    expect(status.gpuLayers, 5);
    expect(status.totalLayers, 5);
  });

  test('GPU discovery and requested layer count do not prove residency', () {
    final log = LlamaLoadReport()
      ..add(
        'using device Vulkan0 (RTX)\noffloading 31 repeating layers to GPU\n',
      );
    expect(log.finish(requestedGpu: true).device, ModelDevice.unknown);
    log.add('load_tensors: offloaded 0/33 layers to GPU\n');
    final result = log.finish(requestedGpu: true);
    expect(result.device, ModelDevice.fallback);
    expect(result.accelerator, isNull);
    expect(log.finish(requestedGpu: false).device, ModelDevice.cpu);
    expect(
      log.finish(requestedGpu: false, fallback: true).device,
      ModelDevice.fallback,
    );
  });

  test('partial layers or CPU audio encoder count as mixed placement', () {
    for (final sample in [
      'offloaded 12/33 layers to GPU\n',
      'offloaded 5/5 layers to GPU\nmtmd_backends: using CPU backend\n',
      'offloaded 0/5 layers to GPU\nmtmd_backends: using Vulkan0 backend\n',
    ]) {
      final log = LlamaLoadReport()..add(sample);
      expect(log.finish(requestedGpu: true).device, ModelDevice.mixed);
    }
  });
}
