Pod::Spec.new do |s|
  s.name = 'CBWhisper'
  s.version = '1.9.5'
  s.summary = 'CPU-only whisper.cpp for CB File Hub local subtitles'
  s.homepage = 'https://github.com/ggml-org/whisper.cpp'
  s.license = { :type => 'MIT', :file => 'LICENSE' }
  s.resource_bundles = { 'CBWhisperNotices' => ['LICENSE'] }
  s.author = 'ggml contributors'
  s.platform = :ios, '13.0'
  s.source = {
    :http => 'https://codeload.github.com/ggml-org/whisper.cpp/zip/d1be6fde11ac6e0407606b4e42fe72d34add8037',
    :sha256 => '6be93b881acb415c5a25d0ef85bb6a488099de0296e072e22a66d50f20ec40b9',
    :type => :zip, :flatten => true
  }
  # Build the same CPU sources as upstream CMake. Only one architecture
  # implementation of the quantization kernels may be present per slice.
  s.prepare_command = <<-'SH'
    set -eu
    printf '#define WHISPER_VERSION "1.9.5"\n#include "whisper.cpp"\n' > src/cb-whisper.cpp
    cd ggml/src
    sed -e 's/@GGML_VERSION@/1.9.5/g' -e 's/@GGML_BUILD_COMMIT@/d1be6fde/g' ggml-version.h.in > ggml-version.h
    mv ggml.cpp ggml-cxx.cpp
    cd ggml-cpu
    mv ggml-cpu.cpp ggml-cpu-cxx.cpp
    for unit in quants.c repack.cpp; do
      printf '#if defined(__aarch64__)\n#include "arch/arm/%s"\n#else\n#include "arch/x86/%s"\n#endif\n' "$unit" "$unit" > "platform-$unit"
    done
  SH
  s.source_files = 'include/whisper.h', 'src/cb-whisper.cpp', 'src/aneforge/whisper-aneforge.cpp',
                   'ggml/include/{ggml,ggml-cpu,ggml-backend,ggml-alloc}.h',
                   'ggml/src/*.{c,cpp}', 'ggml/src/ggml-cpu/*.{c,cpp}',
                   'ggml/src/ggml-cpu/{amx,tiled}/*.cpp'
  s.preserve_paths = 'ggml/**/*.{h,hpp}', 'src/**/*.{h,hpp}', 'src/whisper.cpp', 'ggml/src/ggml-cpu/arch/{arm,x86}/*'
  s.frameworks = 'Accelerate'
  s.libraries = 'c++'
  s.pod_target_xcconfig = {
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'GCC_OPTIMIZATION_LEVEL' => '3',
    'GCC_PREPROCESSOR_DEFINITIONS' => '$(inherited) GGML_USE_CPU GGML_USE_ACCELERATE',
    'HEADER_SEARCH_PATHS' => '$(inherited) "$(PODS_TARGET_SRCROOT)/include" "$(PODS_TARGET_SRCROOT)/ggml/include" "$(PODS_TARGET_SRCROOT)/ggml/src" "$(PODS_TARGET_SRCROOT)/ggml/src/ggml-cpu"'
  }
end
