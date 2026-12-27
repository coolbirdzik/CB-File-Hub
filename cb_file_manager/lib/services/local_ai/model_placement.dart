enum ModelDevice {
  unloaded,
  loading,
  warming,
  cpu,
  fallback,
  gpu,
  mixed,
  unknown,
}

/// Residency reported by the runtime, independent of machine utilization.
class ModelPlacement {
  final ModelDevice device;
  final int? gpuLayers, totalLayers;
  final String? accelerator, acceleratorName, encoder;

  const ModelPlacement(
    this.device, {
    this.gpuLayers,
    this.totalLayers,
    this.accelerator,
    this.acceleratorName,
    this.encoder,
  });
}

/// llama.cpp can select a Vulkan device and still offload zero layers.
/// Read the final transfer count and the separate audio encoder backend.
class LlamaLoadReport {
  static final _layers = RegExp(r'\boffloaded (\d+)/(\d+) layers to GPU\b');
  static final _device = RegExp(r'\busing device ([\w:-]+)(?: \(([^)]+)\))?');
  static final _encoder = RegExp(r'mtmd_backends:\s+using ([\w:-]+) backend');
  String _partial = '';
  int? _loaded, _total;
  final _devices = <String, String?>{};
  String? _audio;

  void add(String chunk) {
    final lines = (_partial + chunk).split('\n');
    final tail = lines.removeLast();
    _partial = tail.length > 512 ? tail.substring(tail.length - 512) : tail;
    for (final line in lines) {
      if (_layers.firstMatch(line) case final match?) {
        _loaded = int.tryParse(match[1]!);
        _total = int.tryParse(match[2]!);
      }
      if (_device.firstMatch(line) case final match?) {
        _devices[match[1]!] = match[2];
      }
      if (_encoder.firstMatch(line) case final match?) _audio = match[1];
    }
  }

  ModelPlacement finish({required bool requestedGpu, bool fallback = false}) {
    final count = _loaded, total = _total;
    _partial = '';
    if (count == null || total == null || total <= 0 || count > total) {
      return ModelPlacement(
        requestedGpu
            ? ModelDevice.unknown
            : fallback
            ? ModelDevice.fallback
            : ModelDevice.cpu,
      );
    }
    final encoderCpu = _audio?.toUpperCase() == 'CPU';
    final device = count == 0
        ? (_audio != null && !encoderCpu
              ? ModelDevice.mixed
              : fallback || requestedGpu
              ? ModelDevice.fallback
              : ModelDevice.cpu)
        : count < total || encoderCpu
        ? ModelDevice.mixed
        : ModelDevice.gpu;
    return ModelPlacement(
      device,
      gpuLayers: count,
      totalLayers: total,
      accelerator: count > 0 ? _devices.keys.singleOrNull : null,
      acceleratorName: count > 0 ? _devices.values.singleOrNull : null,
      encoder: _audio,
    );
  }
}
