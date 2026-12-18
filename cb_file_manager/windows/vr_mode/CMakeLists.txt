# VR mode of the app exe (cb_file_hub.exe --vr): plays a video in a PC VR
# headset through Quest Link / Air Link. It uses the app's libmpv-2.dll at run
# time and the Khronos OpenXR loader, delay-loaded and shipped next to the app.
# Optional: a failed loader download only leaves VR mode out, the app builds
# as before. See docs/features/13-meta-quest.md, "PC VR mode".

set(CB_OPENXR_VERSION "1.1.65")
set(CB_OPENXR_URL
  "https://github.com/KhronosGroup/OpenXR-SDK-Source/releases/download/release-${CB_OPENXR_VERSION}/openxr_loader_windows-${CB_OPENXR_VERSION}.zip")
set(CB_OPENXR_SHA256 "859d7de35b7a968112db770b09ed8bddeed3cb16fd8ae070643a857676bea6fd")
set(CB_OPENXR_DIR "${CMAKE_BINARY_DIR}/openxr-${CB_OPENXR_VERSION}")
set(CB_OPENXR_DLL "${CB_OPENXR_DIR}/x64/bin/openxr_loader.dll")

if(NOT EXISTS "${CB_OPENXR_DLL}")
  set(_cb_openxr_zip "${CMAKE_BINARY_DIR}/openxr_loader_windows-${CB_OPENXR_VERSION}.zip")
  file(DOWNLOAD "${CB_OPENXR_URL}" "${_cb_openxr_zip}"
    EXPECTED_HASH "SHA256=${CB_OPENXR_SHA256}"
    STATUS _cb_openxr_status
    TLS_VERIFY ON
    INACTIVITY_TIMEOUT 60)
  list(GET _cb_openxr_status 0 _cb_openxr_code)
  if(_cb_openxr_code EQUAL 0)
    file(ARCHIVE_EXTRACT INPUT "${_cb_openxr_zip}" DESTINATION "${CB_OPENXR_DIR}"
      PATTERNS "include/*" "x64/bin/openxr_loader.dll" "x64/lib/openxr_loader.lib"
        "share/doc/openxr/LICENSE")
    file(REMOVE "${_cb_openxr_zip}")
  else()
    file(REMOVE "${_cb_openxr_zip}")
    message(WARNING "OpenXR loader download failed (${_cb_openxr_status}); "
      "building without VR mode.")
  endif()
endif()

if(NOT EXISTS "${CB_OPENXR_DLL}")
  return()
endif()

add_library(cb_vr_mode STATIC
  "bridge.cpp"
  "bridge.h"
  "common.cpp"
  "common.h"
  "environment.cpp"
  "environment.h"
  "gl_context.cpp"
  "gl_context.h"
  "layout.h"
  "mpv_api.h"
  "mpv_video.cpp"
  "mpv_video.h"
  "passthrough.cpp"
  "passthrough.h"
  "scene_textures.cpp"
  "scene_textures.h"
  "vr_mode.cpp"
  "vr_mode.h"
  "window_capture.cpp"
  "window_capture.h"
  "xr_frame.cpp"
  "xr_math.h"
  "xr_menu.cpp"
  "xr_menu.h"
  "xr_panel.cpp"
  "xr_session.cpp"
  "xr_session.h"
)
# Same settings as the app exe it is linked into.
apply_standard_settings(cb_vr_mode)
target_compile_definitions(cb_vr_mode PRIVATE NOMINMAX)
target_include_directories(cb_vr_mode SYSTEM PRIVATE "${CB_OPENXR_DIR}/include")
target_include_directories(cb_vr_mode INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(cb_vr_mode PUBLIC
  "${CB_OPENXR_DIR}/x64/lib/openxr_loader.lib"
  opengl32 user32 gdi32 shell32
  # Panel mode: window capture and the loopback bridge to the app.
  d3d11 dxgi dwmapi ws2_32 windowsapp
  # The floating menu in the headset; the surroundings' textures (WIC).
  gdiplus ole32 windowscodecs)

# The app exe runs VR mode when started with --vr (runner/main.cpp). The
# loader is delay-loaded, so a normal start never touches it.
target_link_libraries(${BINARY_NAME} PRIVATE cb_vr_mode)
target_compile_definitions(${BINARY_NAME} PRIVATE CB_HAS_VR_MODE)
target_link_options(${BINARY_NAME} PRIVATE "/DELAYLOAD:openxr_loader.dll")

install(FILES "${CB_OPENXR_DLL}" DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)
install(FILES "${CB_OPENXR_DIR}/share/doc/openxr/LICENSE"
  DESTINATION "${CMAKE_INSTALL_PREFIX}/licenses/openxr" COMPONENT Runtime)