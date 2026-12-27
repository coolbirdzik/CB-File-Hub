cmake_minimum_required(VERSION 3.16)
project(cb_subtitles LANGUAGES C CXX)
include(FetchContent)

# This executable is a separate inference process, not a Flutter plugin.
# Keep native inference optimized even during a Flutter Debug build, while
# retaining symbols for diagnosing worker crashes. Set directory-local flags
# before adding whisper/GGML so the worker and every linked static library use
# the same runtime and optimization level. The Flutter runner is unaffected.
if(MSVC)
  set(CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_RELEASE} /Zi")
  set(CMAKE_CXX_FLAGS_DEBUG "${CMAKE_CXX_FLAGS_RELEASE} /Zi")
  set(CMAKE_MSVC_RUNTIME_LIBRARY MultiThreadedDLL)
else()
  set(CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_RELEASE} -g")
  set(CMAKE_CXX_FLAGS_DEBUG "${CMAKE_CXX_FLAGS_RELEASE} -g")
endif()

set(CMAKE_POLICY_DEFAULT_CMP0077 NEW)
if(POLICY CMP0169)
  cmake_policy(SET CMP0169 OLD)
endif()

# Scope these settings to this helper: the app's other plugins keep their own
# linkage and GPU runtimes. No ggml library is loaded into the Flutter process.
set(BUILD_SHARED_LIBS OFF)
set(WHISPER_BUILD_TESTS OFF)
set(WHISPER_BUILD_EXAMPLES OFF)
set(GGML_NATIVE OFF)
set(GGML_OPENMP OFF)
set(GGML_METAL_EMBED_LIBRARY ON)
option(CB_SUBTITLE_VULKAN "Accelerate subtitle inference with Vulkan" ${WIN32})
if(CB_SUBTITLE_VULKAN AND WIN32)
  # Build-only tools live in an ignored workspace cache. The downloader treats
  # the SDK as an archive; it never installs an SDK or modifies the machine.
  # Keep this outside build/: release builds run flutter clean before CMake.
  set(CB_SUBTITLE_VULKAN_TOOLS "${CMAKE_CURRENT_LIST_DIR}/../../cb_file_manager/windows/subtitle-vulkan"
    CACHE PATH "Pinned subtitle Vulkan build tools")
  find_package(Python3 REQUIRED COMPONENTS Interpreter)
  execute_process(COMMAND "${Python3_EXECUTABLE}"
    "${CMAKE_CURRENT_LIST_DIR}/../../scripts/fetch_subtitle_vulkan.py"
    --destination "${CB_SUBTITLE_VULKAN_TOOLS}"
    --cmake "${CMAKE_COMMAND}"
    RESULT_VARIABLE CB_VULKAN_FETCH_RESULT
    OUTPUT_VARIABLE CB_VULKAN_FETCH_OUTPUT ERROR_VARIABLE CB_VULKAN_FETCH_ERROR
    TIMEOUT 900)
  if(NOT CB_VULKAN_FETCH_RESULT EQUAL 0)
    message(FATAL_ERROR "Cannot prepare subtitle Vulkan build tools: ${CB_VULKAN_FETCH_ERROR}\nSet CB_SUBTITLE_VULKAN=OFF for a CPU-only build.")
  endif()
  set(ENV{VULKAN_SDK} "${CB_SUBTITLE_VULKAN_TOOLS}")
  set(Vulkan_INCLUDE_DIR "${CB_SUBTITLE_VULKAN_TOOLS}/Include" CACHE PATH "Vulkan headers" FORCE)
  set(Vulkan_LIBRARY "${CB_SUBTITLE_VULKAN_TOOLS}/Lib/vulkan-1.lib" CACHE FILEPATH "Vulkan loader" FORCE)
  set(Vulkan_GLSLC_EXECUTABLE "${CB_SUBTITLE_VULKAN_TOOLS}/Bin/glslc.exe" CACHE FILEPATH "Vulkan shader compiler" FORCE)
endif()
set(GGML_VULKAN ${CB_SUBTITLE_VULKAN})
FetchContent_Declare(whisper
  URL https://codeload.github.com/ggml-org/whisper.cpp/zip/d1be6fde11ac6e0407606b4e42fe72d34add8037
  URL_HASH SHA256=6be93b881acb415c5a25d0ef85bb6a488099de0296e072e22a66d50f20ec40b9)
FetchContent_GetProperties(whisper)
if(NOT whisper_POPULATED)
  FetchContent_Populate(whisper)
endif()
if(WIN32 AND CB_SUBTITLE_VULKAN)
  # The upstream ExternalProject default exceeds MAX_PATH inside Flutter's
  # nested build directory. Keep only the shader compiler's build path short.
  set(CB_VK_CMAKE "${whisper_SOURCE_DIR}/ggml/src/ggml-vulkan/CMakeLists.txt")
  file(READ "${CB_VK_CMAKE}" CB_VK_SOURCE)
  string(REPLACE "        vulkan-shaders-gen\n        SOURCE_DIR"
    "        vulkan-shaders-gen\n        PREFIX \"\${CMAKE_BINARY_DIR}/vk\"\n        BINARY_DIR \"\${CMAKE_BINARY_DIR}/vk/b\"\n        SOURCE_DIR"
    CB_VK_PATCHED "${CB_VK_SOURCE}")
  # That shared vk/b build caches one CMAKE_INSTALL_PREFIX (the configuration
  # configured last), so switching Debug/Release installed the generator into
  # the other configuration's folder and every shader rule failed (MSB8066).
  # Install into the folder the shader rules read for the current config.
  string(REPLACE "--install . --config $<CONFIG>\n"
    "--install . --config $<CONFIG> --prefix \"\${CMAKE_BINARY_DIR}/$<CONFIG>\"\n"
    CB_VK_PATCHED "${CB_VK_PATCHED}")
  if(NOT CB_VK_PATCHED STREQUAL CB_VK_SOURCE)
    file(WRITE "${CB_VK_CMAKE}" "${CB_VK_PATCHED}")
  endif()
endif()
# Whisper still declares CMake 3.5. Apply a supported policy floor to this
# third-party subtree without changing downloaded sources or other app plugins.
if(NOT DEFINED CMAKE_POLICY_VERSION_MINIMUM OR CMAKE_POLICY_VERSION_MINIMUM VERSION_LESS 3.10)
  set(CMAKE_POLICY_VERSION_MINIMUM 3.10)
endif()
add_subdirectory("${whisper_SOURCE_DIR}" "${whisper_BINARY_DIR}" EXCLUDE_FROM_ALL)
set(CB_JSON_HEADER "${CMAKE_CURRENT_BINARY_DIR}/json.hpp")
file(DOWNLOAD https://raw.githubusercontent.com/nlohmann/json/v3.12.0/single_include/nlohmann/json.hpp
  "${CB_JSON_HEADER}" EXPECTED_HASH SHA256=aaf127c04cb31c406e5b04a63f1ae89369fccde6d8fa7cdda1ed4f32dfc5de63 TLS_VERIFY ON TIMEOUT 120)
# Silero VAD weights (MIT) for whisper.cpp: chunks without speech skip the
# encoder. Pinned to an ggml-org/whisper-vad revision and its LFS SHA-256.
set(CB_SUBTITLE_VAD_MODEL "${CMAKE_CURRENT_BINARY_DIR}/ggml-silero-v6.2.0.bin")
file(DOWNLOAD https://huggingface.co/ggml-org/whisper-vad/resolve/9ffd54a1e1ee413ddf265af9913beaf518d1639b/ggml-silero-v6.2.0.bin
  "${CB_SUBTITLE_VAD_MODEL}" EXPECTED_HASH SHA256=2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987 TLS_VERIFY ON TIMEOUT 120)
add_executable(cb-subtitle-worker worker.cpp)
include(firered.cmake)
if(WIN32 AND CMAKE_SIZEOF_VOID_P EQUAL 8 AND NOT CMAKE_SYSTEM_PROCESSOR MATCHES "^(ARM64|arm64|aarch64)$" AND NOT CMAKE_GENERATOR_PLATFORM MATCHES "ARM64")
  set(TEN_VAD_URL "https://raw.githubusercontent.com/TEN-framework/ten-vad/d3bf5b1719f89e81c91d42c9bdc6b23fa5cf6a76")
  function(cb_ten_vad_file source name digest)
    file(DOWNLOAD "${TEN_VAD_URL}/${source}" "${CMAKE_CURRENT_BINARY_DIR}/${name}"
      EXPECTED_HASH "SHA256=${digest}" TLS_VERIFY ON TIMEOUT 120)
  endfunction()
  cb_ten_vad_file(lib/Windows/x64/ten_vad.dll ten_vad.dll 38937f5604fa93a7941db7b9326992b792fa3731ebf9353973b3234457c6064b)
  cb_ten_vad_file(include/ten_vad.h ten_vad.h 21409e22b80a104d1eeeb11527812baeaf96f9a59819e2e2fb3b3d462c609f7f)
  cb_ten_vad_file(LICENSE LICENSE-ten-vad.txt 03d862b922867b8c3406a0c17791e256ed3d76f197d88c1996c4aebfb79f688e)
  cb_ten_vad_file(NOTICES NOTICES-ten-vad.txt 83a1d666450e06c846be76efcdd311294c28d07417bed0cb119d6400ba3cdc3b)
  target_compile_definitions(cb-subtitle-worker PRIVATE CB_TEN_VAD)
  add_custom_command(TARGET cb-subtitle-worker POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different "${CMAKE_CURRENT_BINARY_DIR}/ten_vad.dll"
      "$<TARGET_FILE_DIR:cb-subtitle-worker>" VERBATIM)
endif()
option(CB_SUBTITLE_TEST_HOOKS "Enable deterministic native component-test hooks" OFF)
if(CB_SUBTITLE_TEST_HOOKS)
  target_compile_definitions(cb-subtitle-worker PRIVATE CB_SUBTITLE_TEST_HOOKS)
endif()
target_compile_features(cb-subtitle-worker PRIVATE cxx_std_17)
target_include_directories(cb-subtitle-worker PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
target_link_libraries(cb-subtitle-worker PRIVATE whisper)
if(WIN32)
  if(NOT CB_SUBTITLE_FFMPEG_DIR)
    set(CB_SUBTITLE_FFMPEG_DIR "${COOLBIRD_FFMPEG_DIR}")
  endif()
  file(TO_CMAKE_PATH "${CB_SUBTITLE_FFMPEG_DIR}" CB_SUBTITLE_FFMPEG_DIR)
  target_include_directories(cb-subtitle-worker PRIVATE "${CB_SUBTITLE_FFMPEG_DIR}/include")
  target_link_directories(cb-subtitle-worker PRIVATE "${CB_SUBTITLE_FFMPEG_DIR}/lib")
  target_link_libraries(cb-subtitle-worker PRIVATE avformat avcodec avutil swresample)
  target_compile_definitions(cb-subtitle-worker PRIVATE NOMINMAX _CRT_SECURE_NO_WARNINGS)
else()
  find_package(PkgConfig REQUIRED)
  pkg_check_modules(SUBTITLE_AV REQUIRED IMPORTED_TARGET libavformat libavcodec libavutil libswresample)
  # CMake de-duplicates link options word by word, so a repeated `-framework`
  # would leave `-framework A B C` and the linker reads B and C as files.
  get_target_property(CB_AV_LINK_OPTIONS PkgConfig::SUBTITLE_AV INTERFACE_LINK_OPTIONS)
  if(CB_AV_LINK_OPTIONS)
    string(REPLACE "-framework;" "SHELL:-framework " CB_AV_LINK_OPTIONS "${CB_AV_LINK_OPTIONS}")
    set_target_properties(PkgConfig::SUBTITLE_AV PROPERTIES INTERFACE_LINK_OPTIONS "${CB_AV_LINK_OPTIONS}")
  endif()
  target_link_libraries(cb-subtitle-worker PRIVATE PkgConfig::SUBTITLE_AV)
endif()
set_target_properties(cb-subtitle-worker PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/bin")
if(NOT DEFINED CB_SUBTITLE_INSTALL_DIR)
  set(CB_SUBTITLE_INSTALL_DIR subtitles)
endif()
install(TARGETS cb-subtitle-worker RUNTIME DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_BINARY_DIR}/LICENSE-FireRedVAD" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" COMPONENT Runtime)
if(DEFINED TEN_VAD_URL)
  install(FILES "${CMAKE_CURRENT_BINARY_DIR}/ten_vad.dll"
    "${CMAKE_CURRENT_BINARY_DIR}/LICENSE-ten-vad.txt"
    "${CMAKE_CURRENT_BINARY_DIR}/NOTICES-ten-vad.txt"
    DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" COMPONENT Runtime)
endif()
install(FILES "${whisper_SOURCE_DIR}/LICENSE" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" RENAME LICENSE-whisper COMPONENT Runtime)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/THIRD_PARTY_NOTICES.md" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" COMPONENT Runtime)
install(FILES "${CB_SUBTITLE_VAD_MODEL}" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" COMPONENT Runtime)
if(WIN32)
  # Keep each SDK's GGML and Vulkan loader in its own process directory.
  set(CB_NEMO_SPEECH_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../cb_file_manager/windows/nemo-speech"
    CACHE PATH "Pinned NeMo-Speech.cpp ASR runtime")
  if(CB_SUBTITLE_VULKAN)
    set(CB_NEMO_BACKEND vulkan)
  else()
    set(CB_NEMO_BACKEND cpu)
  endif()
  set(CB_NEMO_SPEECH_DIR "${CB_NEMO_SPEECH_ROOT}/${CB_NEMO_BACKEND}")
  find_package(Python3 REQUIRED COMPONENTS Interpreter)
  execute_process(COMMAND "${Python3_EXECUTABLE}"
    "${CMAKE_CURRENT_LIST_DIR}/../../scripts/fetch_nemo_speech_runtime.py"
    --destination "${CB_NEMO_SPEECH_DIR}" --backend "${CB_NEMO_BACKEND}" RESULT_VARIABLE CB_NEMO_RESULT
    TIMEOUT 300)
  if(NOT CB_NEMO_RESULT EQUAL 0)
    message(FATAL_ERROR "Cannot prepare pinned NeMo-Speech.cpp runtime: ${CB_NEMO_RESULT}")
  endif()
  add_executable(cb-subtitle-nemo-worker worker.cpp)
  target_compile_features(cb-subtitle-nemo-worker PRIVATE cxx_std_17)
  target_compile_definitions(cb-subtitle-nemo-worker PRIVATE CB_SUBTITLE_NEMO NOMINMAX _CRT_SECURE_NO_WARNINGS)
  target_include_directories(cb-subtitle-nemo-worker PRIVATE "${CMAKE_CURRENT_BINARY_DIR}" "${CB_SUBTITLE_FFMPEG_DIR}/include" "${CB_NEMO_SPEECH_DIR}/include")
  target_link_directories(cb-subtitle-nemo-worker PRIVATE "${CB_SUBTITLE_FFMPEG_DIR}/lib" "${CB_NEMO_SPEECH_DIR}/lib")
  target_link_libraries(cb-subtitle-nemo-worker PRIVATE nemo_speech_asr_c avformat avcodec avutil swresample)
  set_target_properties(cb-subtitle-nemo-worker PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/nemo/bin")
  install(TARGETS cb-subtitle-nemo-worker RUNTIME DESTINATION "${CB_SUBTITLE_INSTALL_DIR}/nemo" COMPONENT Runtime)
  install(DIRECTORY "${CB_NEMO_SPEECH_DIR}/bin/" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}/nemo" COMPONENT Runtime FILES_MATCHING PATTERN "*.dll")
  install(DIRECTORY "${CB_NEMO_SPEECH_DIR}/share/licenses/nemo-speech/" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}/nemo/licenses" COMPONENT Runtime)
  if(CB_SUBTITLE_VULKAN)
    # Keep the real loader isolated from Flutter/ANGLE's app-root DLL. The
    # loader is also available on machines where inference falls back to CPU.
    install(FILES "${CB_SUBTITLE_VULKAN_TOOLS}/Bin/vulkan-1.dll"
      "${CB_SUBTITLE_VULKAN_TOOLS}/LICENSE-VulkanRT.txt"
      DESTINATION "${CB_SUBTITLE_INSTALL_DIR}" COMPONENT Runtime)
    install(FILES "${CB_SUBTITLE_VULKAN_TOOLS}/Bin/vulkan-1.dll" DESTINATION "${CB_SUBTITLE_INSTALL_DIR}/nemo" COMPONENT Runtime)
  endif()
  # FFmpeg is shared at the app root. SubtitleWorker adds that directory to
  # this child's DLL search path while keeping the real Vulkan loader here.
endif()
