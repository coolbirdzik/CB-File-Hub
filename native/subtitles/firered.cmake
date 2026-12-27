# Use upstream's own audio frontend and original FP32 VAD checkpoint. No
# PyTorch, ONNX Runtime or per-architecture dynamic library is needed.
find_package(Python3 REQUIRED COMPONENTS Interpreter)
FetchContent_Declare(firered
  URL https://codeload.github.com/FireRedTeam/FireRedVAD/zip/c30ec49e8cc69642b0ee65362eba11b9d11c6e54
  URL_HASH SHA256=80e1da66d501a7b90669cf52cdded08129b526ab95e4a4d56a9cb688d7b1464f)
FetchContent_MakeAvailable(firered)
set(fr_base "https://huggingface.co/FireRedTeam/FireRedVAD/resolve/7990aaccc6b7aec1e527743bd30201f2c4a03b8c/VAD")
set(fr_checkpoint "${CMAKE_CURRENT_BINARY_DIR}/firered.pth.tar")
set(fr_norm "${CMAKE_CURRENT_BINARY_DIR}/firered.ark")
set(fr_weights "${CMAKE_CURRENT_BINARY_DIR}/firered_weights.inc")
file(DOWNLOAD "${fr_base}/model.pth.tar" "${fr_checkpoint}"
  EXPECTED_HASH SHA256=63f4fb1b00a6b8607c118dd48efc18d5e40d67d99b7bf9aa7a8d61540cf23d71 TLS_VERIFY ON TIMEOUT 120)
file(DOWNLOAD "${fr_base}/cmvn.ark" "${fr_norm}"
  EXPECTED_HASH SHA256=c87f6f13edf0f0ec7535ddfc9cc3387d9268cb234b70182d566c5e2edf3ca473 TLS_VERIFY ON TIMEOUT 120)
add_custom_command(OUTPUT "${fr_weights}"
  COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_LIST_DIR}/pack_firered.py"
    "${fr_checkpoint}" "${fr_norm}" "${fr_weights}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/pack_firered.py" "${fr_checkpoint}" "${fr_norm}" VERBATIM)
target_include_directories(cb-subtitle-worker PRIVATE "${firered_SOURCE_DIR}/runtime/common")
target_sources(cb-subtitle-worker PRIVATE firered.cpp "${fr_weights}"
  "${firered_SOURCE_DIR}/runtime/common/frontend/fft.cc")
configure_file("${firered_SOURCE_DIR}/LICENSE" "${CMAKE_CURRENT_BINARY_DIR}/LICENSE-FireRedVAD" COPYONLY)
