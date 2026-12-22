// Shared definitions for CB File Hub's VR mode (cb_file_hub.exe --vr), which
// plays a video in a PC VR headset over Quest Link / Air Link.
// See docs/features/13-meta-quest.md, "PC VR mode".

#pragma once

#include <charconv>
#include <string>

namespace cbvr {

// Reported to the app, which turns them into messages
// (lib/services/quest/link_vr_player.dart keeps the same values).
enum ExitCode : int {
  kExitOk = 0,
  kExitError = 1,
  kExitNoRuntime = 2,     // no OpenXR runtime, or it lacks OpenGL support
  kExitNoHeadset = 3,     // the runtime never reported a headset
  kExitVideoFailed = 4,   // libmpv is missing or could not open the source
  kExitGraphics = 5,      // OpenGL or swapchain set-up failed
  kExitBadArguments = 6,
};

// Must match QuestVrProjection / QuestVrStereo in quest_platform.dart.
enum Projection : int { kFlat = 0, kEquirect180 = 1, kEquirect360 = 2 };
enum Stereo : int { kMono = 0, kSideBySide = 1, kTopBottom = 2 };

struct PlaybackSettings {
  int volume = 100;
  bool muted = false;
  int speed = 100;
  bool loop = false;
  int audio_id = 0;  // 0 lets mpv choose the default track.
  int filters[3]{};

  bool Parse(const std::string& encoded) {
    const char* p = encoded.data();
    const char* end = p + encoded.size();
    int values[8]{};
    for (int i = 0; i < 8; ++i) {
      if (i && (p == end || *p++ != ',')) return false;
      const auto result = std::from_chars(p, end, values[i]);
      if (result.ec != std::errc{}) return false;
      p = result.ptr;
    }
    if (p != end || values[0] < 0 || values[0] > 100 || values[1] < 0 || values[1] > 1 ||
        values[2] < 25 || values[2] > 200 || values[3] < 0 || values[3] > 1 ||
        values[4] < 0 || values[4] > 65535) return false;
    for (int i = 5; i < 8; ++i) {
      if (values[i] < -100 || values[i] > 100) return false;
    }
    *this = {values[0], values[1] != 0, values[2], values[3] != 0, values[4],
             {values[5], values[6], values[7]}};
    return true;
  }
};

struct Options {
  std::wstring source;  // file path or URL
  PlaybackSettings playback;
  bool detect_stereo = false;
  int projection = kFlat;
  int stereo = kMono;
  long long position_ms = 0;
  std::wstring title;
  std::wstring text_waiting;   // shown until the headset is found
  std::wstring text_playing;   // shown while the session runs
  std::wstring log_path;
  int wait_seconds = 180;      // how long to wait for the headset
  int probe_seconds = 0;       // > 0: decode without a headset, then exit
  int probe_max_image = 0;     // emulate a square per-eye runtime limit
  int probe_scene = -1;        // >= 0: draw that environment to a picture, then exit
  // With probe_scene: a fragment shader file to draw instead of the built-in
  // one, so scenes can be worked on without rebuilding the app.
  std::wstring scene_shader;
  // With probe_scene: draw the controller ray (0 for clean preview pictures).
  bool probe_beam = true;
  // Draw the floating menu (xr_menu.h) to pictures, then exit; with
  // menu_labels, a UTF-8 file holding a `labels` bridge line to draw.
  bool probe_menu = false;
  std::wstring menu_labels;
  int environment = 0;        // Environment (layout.h) behind the screens
  // Panel mode: the app window to show, and the app's loopback bridge.
  long long window = 0;
  int bridge_port = 0;
  std::wstring token;
};

// Parses the command line; false on missing or invalid values.
bool ParseOptions(int argc, wchar_t** argv, Options* out);

void OpenLog(const std::wstring& path);
void Log(const char* format, ...);
std::string Utf8(const std::wstring& text);
std::wstring Wide(const std::string& text);

}  // namespace cbvr
