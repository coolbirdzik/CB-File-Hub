// CB File Hub's VR mode: plays one video in a PC VR headset through the
// OpenXR runtime (Meta Quest Link / Air Link, or any runtime with OpenGL
// support). The app starts itself with --vr, the source, layout and start
// position; a small desktop window shows the state and stops playback.
// See docs/features/13-meta-quest.md, "PC VR mode".

#include <windows.h>
#include <shellapi.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

#include "bridge.h"
#include "common.h"
#include "environment.h"
#include "layout.h"
#include "gl_context.h"
#include "mpv_video.h"
#include "stereo_detection.h"
#include "video_controls.h"
#include "vr_mode.h"
#include "window_capture.h"
#include "xr_math.h"
#include "xr_menu.h"
#include "xr_session.h"

namespace cbvr {

namespace {

constexpr wchar_t kWindowClass[] = L"CbFileHubVrStatus";
constexpr double kSeekStepSeconds = 10.0;

struct Ui {
  HWND window = nullptr;
  std::wstring text;
  bool close_requested = false;
  bool toggle_play = false;
  bool cycle_stereo = false;
  int seek = 0;
};

Ui g_ui;

LRESULT CALLBACK StatusProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
  switch (message) {
    case WM_PAINT: {
      PAINTSTRUCT paint;
      HDC dc = BeginPaint(window, &paint);
      RECT area;
      GetClientRect(window, &area);
      InflateRect(&area, -16, -16);
      SetBkMode(dc, TRANSPARENT);
      SelectObject(dc, GetStockObject(DEFAULT_GUI_FONT));
      DrawTextW(dc, g_ui.text.c_str(), -1, &area, DT_WORDBREAK);
      EndPaint(window, &paint);
      return 0;
    }
    case WM_KEYDOWN:
      if (wparam == VK_SPACE) g_ui.toggle_play = true;
      if (wparam == VK_LEFT) g_ui.seek = -1;
      if (wparam == VK_RIGHT) g_ui.seek = 1;
      if (wparam == 'S') g_ui.cycle_stereo = true;
      if (wparam == VK_ESCAPE) g_ui.close_requested = true;
      return 0;
    case WM_CLOSE:
      g_ui.close_requested = true;
      return 0;
    default:
      return DefWindowProcW(window, message, wparam, lparam);
  }
}

void CreateStatusWindow(HINSTANCE instance, const Options& options) {
  WNDCLASSW window_class{};
  window_class.lpfnWndProc = StatusProc;
  window_class.hInstance = instance;
  window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
  window_class.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
  window_class.hIcon = LoadIcon(instance, MAKEINTRESOURCE(101));  // IDI_APP_ICON
  window_class.lpszClassName = kWindowClass;
  RegisterClassW(&window_class);
  const std::wstring title =
      options.title.empty() ? L"CB File Hub" : L"CB File Hub - " + options.title;
  g_ui.window = CreateWindowExW(
      0, kWindowClass, title.c_str(),
      WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX, CW_USEDEFAULT,
      CW_USEDEFAULT, 460, 170, nullptr, nullptr, instance, nullptr);
  ShowWindow(g_ui.window, SW_SHOWNORMAL);
}

void SetStatus(const std::wstring& text) {
  g_ui.text = text;
  if (g_ui.window != nullptr) InvalidateRect(g_ui.window, nullptr, TRUE);
}

void PumpMessages() {
  MSG message;
  while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
    TranslateMessage(&message);
    DispatchMessageW(&message);
  }
}

// Sample sparsely past fades, studio logos and 2D intros. Stop on a match
// or an explicit selection. Never read the full frame back from the GPU.
struct StereoDetector {
  static constexpr int kAttempts = 14;
  explicit StereoDetector(bool enabled = false) : remaining(enabled ? kAttempts : 0) {}
  int remaining;
  int previous = kMono;
  std::chrono::steady_clock::time_point next{};

  void Inspect(const GlFunctions& gl, const MpvVideo& video, VideoMode& mode) {
    if (!remaining || !video.framebuffer() || !video.height()) return;
    const auto now = std::chrono::steady_clock::now();
    if (now < next) return;
    --remaining;
    const int attempt = kAttempts - remaining;
    next = now + std::chrono::milliseconds(attempt < 4 ? 450 : attempt < 9 ? 1500 : 5000);
    StereoSample sample;
    GLuint texture = 0, target = 0;
    glGenTextures(1, &texture);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexImage2D(GL_TEXTURE_2D, 0, CBGL_RGBA8, sample.kWidth, sample.kHeight, 0,
                 GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glBindTexture(GL_TEXTURE_2D, 0);
    gl.GenFramebuffers(1, &target);
    gl.BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, target);
    gl.FramebufferTexture2D(CBGL_DRAW_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, texture, 0);
    if (gl.CheckFramebufferStatus(CBGL_DRAW_FRAMEBUFFER) == CBGL_FRAMEBUFFER_COMPLETE) {
      gl.BindFramebuffer(CBGL_READ_FRAMEBUFFER, video.framebuffer());
      gl.BlitFramebuffer(0, 0, video.width(), video.height(), 0, 0, sample.kWidth,
                         sample.kHeight, GL_COLOR_BUFFER_BIT, GL_LINEAR);
      gl.BindFramebuffer(CBGL_READ_FRAMEBUFFER, target);
      glReadPixels(0, 0, sample.kWidth, sample.kHeight, GL_RGBA, GL_UNSIGNED_BYTE, sample.rgba);
      if (sample.Apply(static_cast<float>(video.width()) / video.height(), mode, &previous)) {
        remaining = 0;
        Log("auto layout: projection %d, stereo %d", mode.projection, mode.stereo);
      }
    }
    gl.BindFramebuffer(CBGL_FRAMEBUFFER, 0);
    gl.DeleteFramebuffers(1, &target);
    glDeleteTextures(1, &texture);
  }
};

// Decodes for a while without OpenXR and checks that frames arrive and are
// not black: a self-test for libmpv's OpenGL path on this machine.
int Probe(HINSTANCE instance, const Options& options) {
  GlContext gl;
  if (!gl.Create(instance)) return kExitGraphics;
  MpvVideo video;
  if (!video.Open(gl, options)) return kExitVideoFailed;
  video.SetPaused(false);
  int frames = 0;
  StereoDetector detector(options.detect_stereo);
  VideoMode detected{options.projection, options.stereo};
  const auto bounds = PackedBounds(options.probe_max_image, options.probe_max_image,
                                   VideoMode{options.projection, options.stereo}, true);
  bool caption_seen = false;
  const auto end =
      std::chrono::steady_clock::now() + std::chrono::seconds(options.probe_seconds);
  while (std::chrono::steady_clock::now() < end &&
         video.state() != MpvVideo::State::kFailed) {
    video.PollEvents();
    if (!caption_seen && !video.Caption().empty()) {
      caption_seen = true;
      Log("probe: received text caption");
    }
    if (video.Update(bounds.width, bounds.height)) {
      ++frames;
      detector.Inspect(gl.gl(), video, detected);
    }
    Sleep(2);
  }
  if (video.framebuffer() == 0 || frames == 0) {
    Log("probe: no frames");
    return kExitVideoFailed;
  }
  // The centre of a packed stereo frame is the seam between the two
  // images, often black in VR180. Check the actual centres of both eyes.
  const int eye_width = video.width() / (detected.stereo == kSideBySide ? 2 : 1);
  const int eye_height = video.height() / (detected.stereo == kTopBottom ? 2 : 1);
  const int size = std::min({64, eye_width, eye_height});
  if (!size) return kExitVideoFailed;
  unsigned char pixels[64 * 64 * 4];
  gl.gl().BindFramebuffer(CBGL_READ_FRAMEBUFFER, video.framebuffer());
  double mean = 255;
  for (int eye = 0; eye < (detected.stereo == kMono ? 1 : 2); ++eye) {
    const int x = (eye_width - size) / 2 + eye * (video.width() - eye_width);
    const int y = (eye_height - size) / 2 + eye * (video.height() - eye_height);
    glReadPixels(x, y, size, size, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    int sum = 0;
    for (int i = 0; i < size * size; i++) {
      sum += pixels[i * 4] + pixels[i * 4 + 1] + pixels[i * 4 + 2];
    }
    const double brightness = static_cast<double>(sum) / (size * size * 3);
    Log("probe: eye %d centre mean %.1f", eye, brightness);
    mean = std::min(mean, brightness);
  }
  gl.gl().BindFramebuffer(CBGL_READ_FRAMEBUFFER, 0);
  Log("probe: %d frames, %dx%d, centre mean %.1f, %.2f / %.2f s, paused %d", frames,
      video.width(), video.height(), mean, video.Position(), video.Duration(), video.Paused());
  return mean > 1.0 ? kExitOk : kExitVideoFailed;
}

// Writes RGBA [pixels] as a 32-bit BMP, for the self-tests.
void WriteBmp(const std::wstring& path, std::vector<unsigned char> pixels, int width,
              int height, bool top_down) {
  FILE* file = nullptr;
  _wfopen_s(&file, path.c_str(), L"wb");
  if (file == nullptr) return;
  BITMAPFILEHEADER header{};
  BITMAPINFOHEADER info{};
  info.biSize = sizeof(info);
  info.biWidth = width;
  info.biHeight = top_down ? -height : height;
  info.biPlanes = 1;
  info.biBitCount = 32;
  header.bfType = 0x4D42;
  header.bfOffBits = sizeof(header) + sizeof(info);
  header.bfSize = header.bfOffBits + static_cast<DWORD>(pixels.size());
  for (size_t i = 0; i < pixels.size(); i += 4) std::swap(pixels[i], pixels[i + 2]);
  fwrite(&header, sizeof(header), 1, file);
  fwrite(&info, sizeof(info), 1, file);
  fwrite(pixels.data(), 1, pixels.size(), file);
  fclose(file);
}

// Captures the window for a while without OpenXR and checks that frames
// arrive and are not black: a self-test for the panel mode's capture path.
int ProbeCapture(HINSTANCE instance, const Options& options) {
  HWND window = reinterpret_cast<HWND>(static_cast<intptr_t>(options.window));
  if (!IsWindow(window)) return kExitBadArguments;
  GlContext gl;
  if (!gl.Create(instance)) return kExitGraphics;
  WindowCapture capture;
  if (!capture.Start(window, gl)) return kExitGraphics;
  int frames = 0;
  const auto end =
      std::chrono::steady_clock::now() + std::chrono::seconds(options.probe_seconds);
  while (std::chrono::steady_clock::now() < end) {
    PumpMessages();
    if (capture.Poll()) frames++;
    Sleep(5);
  }
  if (frames == 0 || capture.width() == 0 || !capture.Lock()) {
    Log("capture probe: no frames");
    return kExitGraphics;
  }
  GLuint fbo = 0;
  gl.gl().GenFramebuffers(1, &fbo);
  gl.gl().BindFramebuffer(CBGL_READ_FRAMEBUFFER, fbo);
  gl.gl().FramebufferTexture2D(CBGL_READ_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0,
                               GL_TEXTURE_2D, capture.texture(), 0);
  const int width = capture.width();
  const int height = capture.height();
  std::vector<unsigned char> pixels(static_cast<size_t>(width) * height * 4);
  glReadPixels(0, 0, width, height, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
  gl.gl().BindFramebuffer(CBGL_READ_FRAMEBUFFER, 0);
  gl.gl().DeleteFramebuffers(1, &fbo);
  capture.Unlock();
  long long sum = 0;
  for (size_t i = 0; i < pixels.size(); i += 4) sum += pixels[i] + pixels[i + 1] + pixels[i + 2];
  const double mean = static_cast<double>(sum) / (static_cast<double>(width) * height * 3);
  const POINT top_left = capture.ToClient(0, 0);
  const POINT bottom_right = capture.ToClient(width, height);
  Log("capture probe: %d frames, %dx%d, mean %.1f, client (%ld,%ld)-(%ld,%ld)",
      frames, width, height, mean, top_left.x, top_left.y, bottom_right.x,
      bottom_right.y);
  // The picture, top row first, next to the log for a look.
  if (!options.log_path.empty()) {
    WriteBmp(options.log_path + L".capture.bmp", pixels, width, height, true);
  }
  return mean > 1.0 ? kExitOk : kExitGraphics;
}

// Draws one environment as a headset eye would see it, looking ahead and
// looking back, into BMPs next to the log: a self-test without a headset.
int ProbeScene(HINSTANCE instance, const Options& options) {
  GlContext gl;
  if (!gl.Create(instance)) return kExitGraphics;
  std::string shader;
  if (!options.scene_shader.empty()) {
    std::ifstream file(options.scene_shader, std::ios::binary);
    if (!file) {
      Log("scene probe: cannot read %s", Utf8(options.scene_shader).c_str());
      return kExitBadArguments;
    }
    std::ostringstream text;
    text << file.rdbuf();
    shader = text.str();
  }
  EnvironmentRenderer renderer;
  if (!renderer.Init(shader)) return kExitGraphics;
  constexpr int kWidth = 1600;
  constexpr int kHeight = 1128;
  GLuint texture = 0;
  glGenTextures(1, &texture);
  glBindTexture(GL_TEXTURE_2D, texture);
  glTexImage2D(GL_TEXTURE_2D, 0, CBGL_SRGB8_ALPHA8, kWidth, kHeight, 0, GL_RGBA,
               GL_UNSIGNED_BYTE, nullptr);
  glBindTexture(GL_TEXTURE_2D, 0);
  GLuint fbo = 0;
  gl.gl().GenFramebuffers(1, &fbo);
  gl.gl().BindFramebuffer(CBGL_FRAMEBUFFER, fbo);
  gl.gl().FramebufferTexture2D(CBGL_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                               texture, 0);
  SceneInfo scene;
  scene.environment = options.probe_scene;
  // As with the cameras on: transparent but for the ray (see the mean alpha).
  scene.passthrough = options.probe_scene == kEnvPassthrough;
  scene.beam = options.probe_beam;
  const auto load_start = std::chrono::steady_clock::now();
  renderer.Preload(scene.environment);
  Log("scene probe %d: textures loaded in %.0f ms", options.probe_scene,
      std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - load_start)
          .count());
  // The screens where RunVideo and RunPanel show them by default.
  const Placement video_screen = Staged(Placement{3.2f, 2.6f, 0.0f, false}, scene.environment, 16.0f / 9.0f);
  const Placement panel_screen = Staged(Placement{2.6f, 1.5f, 0.0f, false}, scene.environment, 16.0f / 9.0f);
  scene.screen_center[1] = video_screen.height;
  scene.screen_center[2] = -video_screen.distance;
  scene.screen_size[0] = video_screen.width;
  scene.screen_size[1] = video_screen.width * 9.0f / 16.0f;
  const float beam_from[3] = {0.2f, -0.4f, -0.3f};
  const float beam_to[3] = {0.4f, 0.1f, -2.6f};
  for (int i = 0; i < 3; i++) {
    scene.beam_from[i] = beam_from[i];
    scene.beam_to[i] = beam_to[i];
  }
  const double kDegrees = 3.14159265358979 / 180.0;
  struct View {
    const wchar_t* suffix;
    float yaw;
    float pitch;
    bool panel;  // the file browser's screen and light instead of a video's
  };
  const View views[] = {{L"", 0.0f, -8.0f, false},
                        {L".back", 180.0f, -8.0f, false},
                        {L".down", 0.0f, -45.0f, false},
                        {L".side", 70.0f, 5.0f, false},
                        {L".panel", 0.0f, -8.0f, true}};
  const SceneInfo video_scene = scene;
  for (const View& view : views) {
    scene = video_scene;
    if (view.panel) {
      // As RunPanel shows the app window: 2.6 m wide, 1.5 m ahead, dimmer.
      scene.screen_center[1] = panel_screen.height;
      scene.screen_center[2] = -panel_screen.distance;
      scene.screen_size[0] = panel_screen.width;
      scene.screen_size[1] = panel_screen.width * 1.46f / 2.6f;
      scene.screen_light = 0.35f;
    }
    // Yaw about Y, then pitch about X.
    const float hy = static_cast<float>(view.yaw * kDegrees / 2);
    const float hp = static_cast<float>(view.pitch * kDegrees / 2);
    const float yaw[4] = {0, std::sin(hy), 0, std::cos(hy)};
    const float pitch[4] = {std::sin(hp), 0, 0, std::cos(hp)};
    const float q[4] = {
        yaw[3] * pitch[0] + yaw[0] * pitch[3] + yaw[1] * pitch[2] - yaw[2] * pitch[1],
        yaw[3] * pitch[1] - yaw[0] * pitch[2] + yaw[1] * pitch[3] + yaw[2] * pitch[0],
        yaw[3] * pitch[2] + yaw[0] * pitch[1] - yaw[1] * pitch[0] + yaw[2] * pitch[3],
        yaw[3] * pitch[3] - yaw[0] * pitch[0] - yaw[1] * pitch[1] - yaw[2] * pitch[2]};
    const float position[3] = {0, 0, 0};
    EyeView eye;
    EyeFromPose(q, position, static_cast<float>(-50 * kDegrees),
                static_cast<float>(50 * kDegrees), static_cast<float>(-40 * kDegrees),
                static_cast<float>(40 * kDegrees), &eye);
    glEnable(CBGL_FRAMEBUFFER_SRGB);
    renderer.Render(kWidth, kHeight, eye, scene);  // warm-up
    glFinish();
    // GPU cost of one eye, to keep the scenes cheap enough for 90 Hz.
    constexpr int kTimedFrames = 5;
    const auto timed = std::chrono::steady_clock::now();
    for (int i = 0; i < kTimedFrames; i++) renderer.Render(kWidth, kHeight, eye, scene);
    glFinish();
    const double ms =
        std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - timed)
            .count() /
        kTimedFrames;
    glDisable(CBGL_FRAMEBUFFER_SRGB);
    std::vector<unsigned char> pixels(static_cast<size_t>(kWidth) * kHeight * 4);
    glReadPixels(0, 0, kWidth, kHeight, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
    long long sum = 0;
    long long alpha = 0;
    for (size_t i = 0; i < pixels.size(); i += 4) {
      sum += pixels[i] + pixels[i + 1] + pixels[i + 2];
      alpha += pixels[i + 3];
    }
    Log("scene probe %d%s: mean %.1f, alpha %.1f, %.2f ms per %dx%d eye", options.probe_scene,
        Utf8(view.suffix).c_str(),
        static_cast<double>(sum) / (static_cast<double>(kWidth) * kHeight * 3),
        static_cast<double>(alpha) / (static_cast<double>(kWidth) * kHeight), ms, kWidth,
        kHeight);
    if (!options.log_path.empty()) {
      WriteBmp(options.log_path + L".scene" + std::to_wstring(options.probe_scene) +
                   view.suffix + L".bmp",
               pixels, kWidth, kHeight, false);
    }
  }
  gl.gl().BindFramebuffer(CBGL_FRAMEBUFFER, 0);
  gl.gl().DeleteFramebuffers(1, &fbo);
  glDeleteTextures(1, &texture);
  return kExitOk;
}

// Draws the floating menu, open and closed, into BMPs next to the log: a
// self-test of its look without a headset.
int ProbeMenu(const Options& options) {
  VrMenu menu;
  if (!menu.Init()) return kExitGraphics;
  if (!options.menu_labels.empty()) {
    std::ifstream file(options.menu_labels, std::ios::binary);
    std::string line;
    std::getline(file, line);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    const auto fields = SplitFields(line);
    if (fields.empty() || fields[0] != "labels") {
      Log("menu probe: no labels line in %s", Utf8(options.menu_labels).c_str());
      return kExitBadArguments;
    }
    menu.SetLabels(fields, 1);
  }
  auto save = [&](const wchar_t* suffix) {
    // WriteBmp takes RGBA; the menu is BGRA.
    std::vector<unsigned char> pixels(static_cast<size_t>(menu.width()) * menu.height() * 4);
    memcpy(pixels.data(), menu.pixels(), pixels.size());
    for (size_t i = 0; i < pixels.size(); i += 4) std::swap(pixels[i], pixels[i + 2]);
    if (!options.log_path.empty()) {
      WriteBmp(options.log_path + suffix, pixels, menu.width(), menu.height(), true);
    }
  };
  MenuState state;
  state.open = true;
  state.environment = std::clamp(options.environment, 0, kEnvCount - 1);
  menu.Prepare(state);
  // The ray on Recenter, to show the hover look.
  for (size_t i = 0; i < menu.items().size(); i++) {
    if (menu.items()[i].action == MenuAction::kRecenter) state.hover = static_cast<int>(i);
  }
  const auto drawn = std::chrono::steady_clock::now();
  menu.Update(state);
  Log("menu probe: %dx%d drawn in %.1f ms", menu.width(), menu.height(),
      std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - drawn).count());
  save(L".menu.bmp");
  state.hover = 1;  // a surroundings tile: redrawn from the cached pictures
  const auto redrawn = std::chrono::steady_clock::now();
  menu.Update(state);
  Log("menu probe: hover redraw in %.1f ms",
      std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - redrawn).count());
  state.video = true;
  state.curved = true;
  state.hover = -1;
  menu.Update(state);
  save(L".menu-video.bmp");
  state = MenuState{};
  menu.Update(state);
  save(L".menu-button.bmp");
  VideoBar bar;
  bar.position = 2567;
  bar.duration = 7210;
  bar.stereo = kSideBySide;
  bar.projection = kEquirect180;
  bar.hover = VideoAction::kPlay;
  bar.labels[0] = L"CC  vi";
  bar.ai = L"AI  Off";
  bar.settings = menu.SettingsLabel();
  bar.labels[1] = L"Audio  en";
  bar.labels[2] = L"1.25\u00D7";
  bar.labels[3] = L"Loop  Off";
  bar.labels[4] = L"More  \u203A";
  std::vector<uint32_t> bgra;
  DrawVideoBar(bar, &bgra);
  if (!options.log_path.empty()) {
    auto save_overlay = [&](const wchar_t* suffix, int width, int height) {
      std::vector<unsigned char> rgba(bgra.size() * 4);
      memcpy(rgba.data(), bgra.data(), rgba.size());
      for (size_t i = 0; i < rgba.size(); i += 4) std::swap(rgba[i], rgba[i + 2]);
      WriteBmp(options.log_path + suffix, rgba, width, height, true);
    };
    save_overlay(L".video-bar.bmp", bar.kWidth, bar.kHeight);
    SeekFeedback seek;
    seek.Step(kSeekStepSeconds, bar.position, bar.duration, SeekFeedback::Clock::now());
    DrawSeekFeedback(seek, &bgra);
    save_overlay(L".seek.bmp", seek.kWidth, seek.kHeight);
    DrawCaption(L"Ph\u1EE5 \u0111\u1EC1 ti\u1EBFng Vi\u1EC7t\nEnglish subtitles", 58, &bgra);
    save_overlay(L".captions.bmp", kCaptionWidth, kCaptionHeight);
  }
  return kExitOk;
}

// The full remote opens at the viewer's current heading, with room below
// for the handle even on a tall window.
constexpr Placement kRemotePlacement{1.28f, 1.12f, -0.16f, false};
// Other hand's stick: width change per second (relative) and metres per
// second at full tilt.
constexpr float kResizeSpeed = 0.9f;
constexpr float kMoveSpeed = 1.5f;
// Double-click with the trigger. A second pull within kNativeDoubleClick of
// the first click's release is sent where the first click was (the app's own
// double-click time is 300 ms; this leaves room for the bridge). A later one,
// up to kDoublePullWindow, is held back and the app is asked to open the
// first click's spot, kOpenAfterClick after that click so the two cannot
// pair up. Near = within this share of the window's width.
constexpr auto kNativeDoubleClick = std::chrono::milliseconds(240);
constexpr auto kDoublePullWindow = std::chrono::milliseconds(700);
constexpr auto kOpenAfterClick = std::chrono::milliseconds(340);
// A second pull held longer than this is a press (a drag), not a click.
constexpr auto kDoublePullHold = std::chrono::milliseconds(350);
constexpr float kDoublePullSlop = 0.035f;
// The floating menu (xr_menu.h) opens this far ahead of the head and this
// far below the eyes, this wide (about 42 degrees).
constexpr float kMenuDistance = 0.8f;
constexpr float kMenuDrop = 0.22f;
constexpr float kMenuWidth = 0.62f;
// The closed menu's button under the file browser screen: this share of the
// screen's distance wide (about 7 degrees), below the move bar.
constexpr float kMenuButtonWidth = 0.12f;
// Holding the menu button this long recenters instead of opening the menu.
constexpr auto kMenuHold = std::chrono::milliseconds(600);
// Size and distance steps of the menu, repeated while the trigger is held.
constexpr float kMenuStep = 1.1f;
constexpr auto kMenuRepeatDelay = std::chrono::milliseconds(450);
constexpr auto kMenuRepeatEvery = std::chrono::milliseconds(120);
// The cursor on the menu, this wide: the beam is part of the surroundings,
// which a 360 degree video hides.
constexpr float kMenuCursorWidth = 0.012f;
constexpr int kMenuCursorPixels = 32;

// A round cursor, white with a dark rim, premultiplied BGRA.
std::vector<uint32_t> CursorPixels() {
  std::vector<uint32_t> pixels(kMenuCursorPixels * kMenuCursorPixels, 0);
  const float centre = kMenuCursorPixels / 2.0f;
  for (int y = 0; y < kMenuCursorPixels; y++) {
    for (int x = 0; x < kMenuCursorPixels; x++) {
      const float d = std::hypot(x + 0.5f - centre, y + 0.5f - centre) / centre;
      const float alpha = std::clamp((1.0f - d) * centre, 0.0f, 1.0f);  // 1 px soft edge
      const float grey = d < 0.62f ? 1.0f : 0.08f;
      const auto a = static_cast<uint32_t>(alpha * 255.0f + 0.5f);
      const auto c = static_cast<uint32_t>(grey * alpha * 255.0f + 0.5f);
      pixels[static_cast<size_t>(y) * kMenuCursorPixels + x] = (a << 24) | (c << 16) | (c << 8) | c;
    }
  }
  return pixels;
}

// Shared by standalone playback and videos launched from the VR file browser.
// The bar stays put while aiming, even if the viewer turns their head.
class PlaybackOverlay {
 public:
  using Clock = std::chrono::steady_clock;

  PlaybackOverlay() = default;
  explicit PlaybackOverlay(const PlaybackSettings& state)
      : speed_(state.speed), loop_(state.loop),
        saved_volume_(state.volume > 0 ? state.volume : 100) {
    std::copy_n(state.filters, 3, filters_);
  }

  void Hide() {
    visible_ = false;
    grab_.active = false;
    drag_.target.reset();
    initial_ = false;
  }

  void ApplyMode(const std::vector<std::string>& fields, VideoMode& mode) {
    if (fields.size() != 6) return;
    detector.remaining = 0;
    mode.projection = std::clamp(atoi(fields[1].c_str()), 0, 2);
    mode.stereo = std::clamp(atoi(fields[2].c_str()), 0, 2);
    mode.swap_eyes = fields[3] == "1";
    mode.aspect = std::clamp(static_cast<float>(atof(fields[4].c_str())), 0.0f, 5.0f);
    mode.stereo_size = std::clamp(atoi(fields[5].c_str()), 0, 2);
    Log("app: mode %d %d swap %d aspect %.2f size %d", mode.projection, mode.stereo,
        mode.swap_eyes ? 1 : 0, mode.aspect, mode.stereo_size);
  }

  // Never reuse a cue across a video change, track switch or seek.
  void CaptionMessage(const std::vector<std::string>& fields) {
    if (fields.size() < 4 || fields[1] != media_id) return;
    ai_phase_ = fields[2];
    const bool available = fields[2] != "off" && fields[2] != "failed" &&
                           fields[2] != "missingModels";
    if (available != ai_available_) use_ai_ = available;
    ai_available_ = available;
    translated_ = Wide(fields[3]);
    for (size_t i = 4; i < fields.size(); ++i) translated_ += L"\n" + Wide(fields[i]);
  }

  void SendClock(Bridge& bridge, const MpvVideo& video, const VideoMode& mode, Clock::time_point now) {
    if (mode_chosen_ && bridge.connected()) {
      mode_chosen_ = false;
      // Unlike periodic status, only this event records a user's choice.
      bridge.Send("mode-chosen\t" + media_id + "\t" + std::to_string(mode.projection) +
                  "\t" + std::to_string(mode.stereo));
    }
    if (toggle_ai_) {
      toggle_ai_ = false;
      bridge.Send("caption-enable\t" + media_id + (ai_phase_ == "off" ? "\t1" : "\t0"));
    }
    if (!bridge.connected() || now < next_clock_ || video.Duration() <= 0) return;
    next_clock_ = now + std::chrono::milliseconds(100);
    char line[192];
    snprintf(line, sizeof(line), "caption-clock\t%s\t%lld\t%lld\t%d\t%d\t%d", media_id.c_str(),
             static_cast<long long>(video.Position() * 1000),
             static_cast<long long>(video.Duration() * 1000), video.AudioOrdinal(), speed_, delay_ms_);
    bridge.Send(line);
  }

  std::string media_id = "0";
  bool settings_requested = false;
  bool follow_captions = true;
  const VrMenu* menu = nullptr;
  StereoDetector detector;

  bool BackPage(Clock::time_point now) {
    if (!VideoBar::BackPage(visible_, page_)) return false;
    last_use_ = now;
    drag_.target.reset();
    grab_.active = false;
    return true;
  }

  void Handle(XrPlayer& xr, MpvVideo& video, VideoMode& mode, const XrInput& input,
              bool enabled, bool remote, Clock::time_point now) {
    if (sleep_minutes_ && now >= sleep_until_) {
      sleep_minutes_ = 0;
      video.SetPaused(true);
    }
    if (input.toggle_play) video.TogglePause();
    if (input.cycle_stereo) {
      detector.remaining = 0;
      mode_chosen_ = true;
      mode.stereo = (mode.stereo + 1) % 3;
    }
    // The full remote handles the stick after its pointer hit test.
    if (!remote && input.seek) video.SeekRelative(input.seek * kSeekStepSeconds);
    if (!remote && input.volume) video.AdjustVolume(input.volume * 5);
    caption_hit_ = false;
    if (xr.recentering()) {
      placed_ = false;
      caption_anchor_ = {};
    }
    if (!enabled || remote || !xr.focused() || xr.recentering()) {
      seek_.until = {};
      caption_anchor_.grab.active = false;
      if (visible_ && xr.focused() && !xr.recentering()) {
        // A menu or remote covers this page. Resume it when that layer
        // closes, without resuming any in-progress seek or drag.
        grab_.active = false;
        drag_.target.reset();
        last_use_ = now;
      } else if (visible_) {
        Hide();
      }
      return;
    }
    const XrVector3f origin{input.ray_origin[0], input.ray_origin[1], input.ray_origin[2]};
    const XrVector3f direction{input.ray_direction[0], input.ray_direction[1], input.ray_direction[2]};
    XrPosef head{};
    const bool tracked = xr.HeadPose(&head);
    if (tracked) {
      caption_anchor_.follow = follow_captions;
      caption_anchor_.Update(head, origin, direction, input.trigger && input.has_ray);
      if (visible_) grab_.Update(pose_, head.position, origin, direction, input.trigger && input.has_ray);
    } else {
      grab_.active = caption_anchor_.grab.active = false;
    }
    // A stick flick or arrow key never summons the interactive bar, even
    // during its initial auto-show or while playback is paused.
    if (input.seek && !drag_.target && !grab_.active) {
      Hide();
      seek_.Step(input.seek * kSeekStepSeconds, video.Position(), video.Duration(), now);
      seek_dirty_ = true;
    }
    const bool shortcut = input.toggle_play || input.cycle_stereo || input.volume;
    // When controls overlap a subtitle, the visible bar wins. A grab already
    // in progress keeps ownership until release, even across a cue change.
    if (tracked && input.has_ray && !grab_.active && !drag_.target &&
        !caption_pixels_.empty() && (!Caption(video).empty() || caption_anchor_.grab.active)) {
      double cx = 0, cy = 0;
      float t = 0;
      const bool over_bar = visible_ && HitQuad(pose_, kWidth, kHeight, VideoBar::kWidth,
                                                VideoBar::kHeight, origin, direction, &cx, &cy, &t);
      const auto& pose = caption_anchor_.pose;
      const bool over_text = !over_bar &&
          HitQuad(pose, kCaptionWidthM, kCaptionHeightM, kCaptionWidth, kCaptionHeight,
                  origin, direction, &cx, &cy, &t) &&
          cx >= 0 && cy >= 0 && cx < kCaptionWidth && cy < kCaptionHeight &&
          (caption_pixels_[static_cast<size_t>(cy) * kCaptionWidth + static_cast<size_t>(cx)] >> 24) != 0;
      if (over_text && input.trigger_pressed) {
        caption_anchor_.grab.Begin(pose, origin, {origin.x + direction.x * t,
                                                 origin.y + direction.y * t,
                                                 origin.z + direction.z * t});
        Hide();
      }
      if (over_text || caption_anchor_.grab.active) {
        caption_hit_ = true;
        hit_ = false;
        hover_ = VideoAction::kNone;
        cursor_ = pose;
        if (caption_anchor_.grab.active) t = caption_anchor_.grab.reach;
        cursor_.position = {origin.x + direction.x * t, origin.y + direction.y * t,
                            origin.z + direction.z * t};
        if (caption_anchor_.grab.active || !shortcut) {
          if (visible_ && !video.Paused() && now - last_use_ >= std::chrono::seconds(4)) Hide();
          return;
        }
        caption_hit_ = false;
      }
    }
    const bool opening = !visible_;
    if (opening && (input.trigger_pressed || shortcut ||
                    (initial_ && video.state() == MpvVideo::State::kPlaying))) {
      if (!placed_) {
        if (!tracked) return;
        pose_ = PoseInFrontOf(head, 1.05f, 0.36f);
        placed_ = true;
      }
      visible_ = true;
      seek_.until = {};
      initial_ = false;
      last_use_ = now;
    }
    if (!visible_) return;
    double x = 0, y = 0;
    float distance = 0;
    hit_ = input.has_ray && HitQuad(pose_, kWidth, kHeight, VideoBar::kWidth, VideoBar::kHeight,
                                    origin, direction, &x, &y, &distance);
    const double duration = video.Duration();
    hover_ = hit_ ? VideoBar::Hit(x, y, duration > 0, page_) : VideoAction::kNone;
    if (hit_) {
      cursor_ = pose_;
      const auto normal = Rotate(pose_.orientation, {0, 0, 1});
      cursor_.position = {origin.x + direction.x * distance + normal.x * 0.003f,
                          origin.y + direction.y * distance + normal.y * 0.003f,
                          origin.z + direction.z * distance + normal.z * 0.003f};
    }
    // Opening the bar must not also press the button under the pointer.
    const bool pressed = !opening && input.trigger_pressed;
    if (pressed) {
      if (!hit_) {
        Hide();
        return;
      }
      switch (hover_) {
        case VideoAction::kSettings:
          if (menu) {
            settings_requested = true;
            return;
          }
          break;
        case VideoAction::kAi:
          if (!ai_phase_.empty()) toggle_ai_ = true;
          break;
        case VideoAction::kCaptionMode:
          follow_captions = !follow_captions;
          break;
        case VideoAction::kMove:
          grab_.Begin(pose_, origin, {origin.x + direction.x * distance,
                                      origin.y + direction.y * distance,
                                      origin.z + direction.z * distance});
          break;
        case VideoAction::kSubtitles:
          if (use_ai_) {
            use_ai_ = false;
            if (!video.HasSubtitle()) video.NextSubtitle();
          } else if (!video.HasSubtitle() && ai_available_) {
            use_ai_ = true;
          } else {
            video.NextSubtitle();
          }
          break;
        case VideoAction::kAudio:
          video.NextAudio();
          translated_.clear();
          break;
        case VideoAction::kSpeed:
          speed_ = speed_ >= 200 ? 25 : (speed_ / 25 + 1) * 25;
          video.SetOption("speed", std::to_string(speed_ / 100.0));
          break;
        case VideoAction::kLoop:
          loop_ = !loop_;
          video.SetOption("loop-file", loop_ ? "inf" : "no");
          break;
        case VideoAction::kMore: page_ = 1; break;
        case VideoAction::kFilters: page_ = 2; break;
        case VideoAction::kReset: page_ = 0; break;
        case VideoAction::kDelayLess:
        case VideoAction::kDelayMore:
          delay_ms_ = std::clamp(delay_ms_ + (hover_ == VideoAction::kDelayLess ? -250 : 250),
                                 -10000, 10000);
          video.SetOption("sub-delay", std::to_string(delay_ms_ / 1000.0));
          break;
        case VideoAction::kSize:
          caption_size_ = caption_size_ >= 80 ? 40 : caption_size_ + 10;
          break;
        case VideoAction::kSleep:
          sleep_minutes_ = (sleep_minutes_ + 15) % 75;
          sleep_until_ = now + std::chrono::minutes(sleep_minutes_);
          break;
        case VideoAction::kBrightness:
        case VideoAction::kContrast:
        case VideoAction::kSaturation: {
          const int index = hover_ == VideoAction::kBrightness ? 0 :
                            hover_ == VideoAction::kContrast ? 1 : 2;
          const char* names[] = {"brightness", "contrast", "saturation"};
          filters_[index] = filters_[index] >= 100 ? -100 : std::min(100, filters_[index] + 10);
          video.SetOption(names[index], std::to_string(filters_[index]));
          break;
        }
        case VideoAction::kSnapshot: video.Snapshot(); break;
        case VideoAction::kBack: video.SeekRelative(-kSeekStepSeconds); break;
        case VideoAction::kForward: video.SeekRelative(kSeekStepSeconds); break;
        case VideoAction::kPlay: video.TogglePause(); break;
        case VideoAction::kProjection:
          detector.remaining = 0;
          mode_chosen_ = true;
          mode.projection = (mode.projection + 1) % 3;
          break;
        case VideoAction::kStereo:
          detector.remaining = 0;
          mode_chosen_ = true;
          mode.stereo = (mode.stereo + 1) % 3;
          break;
        case VideoAction::kSeek: break;  // handled throughout the drag below
        case VideoAction::kMute:
          if (video.Volume()) {
            saved_volume_ = video.Volume();
            video.AdjustVolume(-saved_volume_);
          } else {
            video.AdjustVolume(saved_volume_);
          }
          break;
        case VideoAction::kNone: break;
      }
    }
    if (auto released = drag_.Update(pressed && hover_ == VideoAction::kSeek,
                                     input.trigger, hit_, x, duration)) {
      video.SeekAbsolute(*released);
    }
    if (hit_ || grab_.active || shortcut || drag_.target || video.Paused()) last_use_ = now;
    if (now - last_use_ >= std::chrono::seconds(4)) Hide();
  }

  void Draw(XrPlayer& xr, const MpvVideo& video, const VideoMode& mode,
            const std::vector<uint32_t>& cursor) {
    if (!xr.should_render()) return;
    const auto& caption = caption_anchor_.grab.active ? last_caption_ : Caption(video);
    if (!caption.empty() && caption_anchor_.placed) {
      const bool dirty = caption != last_caption_ || drawn_size_ != caption_size_;
      if (dirty) {
        DrawCaption(caption, caption_size_, &caption_pixels_);
        last_caption_ = caption;
        drawn_size_ = caption_size_;
      }
      xr.AddOverlay(4, caption_pixels_.data(), kCaptionWidth, kCaptionHeight, dirty,
                    caption_anchor_.LayerPose(), kCaptionWidthM, kCaptionHeightM,
                    caption_anchor_.ViewLocked());
    }
    if (caption_hit_) {
      xr.AddOverlay(2, cursor.data(), kMenuCursorPixels, kMenuCursorPixels, false, cursor_,
                    kMenuCursorWidth, kMenuCursorWidth);
    }
    if (!visible_) {
      if (seek_.Visible(Clock::now())) {
        if (seek_dirty_) DrawSeekFeedback(seek_, &seek_pixels_);
        constexpr float width = 0.26f;
        constexpr XrPosef center{{0, 0, 0, 1}, {0, 0, -1.25f}};
        xr.AddOverlay(5, seek_pixels_.data(), seek_.kWidth, seek_.kHeight, seek_dirty_,
                      center, width, width * seek_.kHeight / seek_.kWidth, true);
        seek_dirty_ = false;
      }
      return;
    }
    VideoBar bar;
    bar.position = static_cast<int>(std::max(0.0, drag_.target.value_or(video.Position())));
    bar.duration = static_cast<int>(video.Duration());
    bar.paused = video.Paused();
    bar.volume = video.Volume();
    bar.projection = mode.projection;
    bar.stereo = mode.stereo;
    bar.hover = hover_;
    bar.page = page_;
    bar.follow_captions = follow_captions;
    if (menu) bar.settings = menu->SettingsLabel();
    bar.ai = ai_phase_.empty() ? L"AI  \u2014" : ai_phase_ == "off" ? L"AI  Off"
             : ai_phase_ == "missingModels" ? L"AI  No model"
             : ai_phase_ == "failed" ? L"AI  Error"
             : ai_phase_ == "loading" ? L"AI  Loading" : L"AI  On";
    if (page_ == 0) {
      bar.labels[0] = use_ai_ ? L"CC  AI" : L"CC  " + video.SubtitleLabel();
      bar.labels[1] = L"Audio  " + video.AudioLabel();
      wchar_t speed[16];
      swprintf_s(speed, L"%.2f\u00D7", speed_ / 100.0);
      bar.labels[2] = speed;
      bar.labels[3] = loop_ ? L"Loop  On" : L"Loop  Off";
      bar.labels[4] = L"More  \u203A";
    } else if (page_ == 1) {
      bar.labels[0] = L"CC  \u2212  0.25s";
      bar.labels[1] = std::to_wstring(delay_ms_) + L" ms   +";
      bar.labels[2] = L"Aa  " + std::to_wstring(caption_size_);
      bar.labels[3] = sleep_minutes_ ? std::to_wstring(sleep_minutes_) + L" min" : L"Sleep  Off";
      bar.labels[4] = L"Filters  \u203A";
    } else {
      bar.labels[0] = L"Light  " + std::to_wstring(filters_[0]);
      bar.labels[1] = L"Contrast  " + std::to_wstring(filters_[1]);
      bar.labels[2] = L"Color  " + std::to_wstring(filters_[2]);
      bar.labels[3] = L"Snapshot";
      bar.labels[4] = L"\u2039  Back";
    }
    const bool changed = pixels_.empty() || !(bar == drawn_);
    if (changed) {
      DrawVideoBar(bar, &pixels_);
      drawn_ = bar;
    }
    xr.AddOverlay(3, pixels_.data(), bar.kWidth, bar.kHeight, changed, pose_, kWidth, kHeight);
    if (hit_) {
      // The menu and bar share the same cursor texture.
      xr.AddOverlay(2, cursor.data(), kMenuCursorPixels, kMenuCursorPixels, false, cursor_,
                    kMenuCursorWidth, kMenuCursorWidth);
    }
  }

 private:
  static constexpr float kWidth = 0.88f;
  static constexpr float kHeight = kWidth * VideoBar::kHeight / VideoBar::kWidth;
  static constexpr float kCaptionWidthM = 1.48f;
  static constexpr float kCaptionHeightM = kCaptionWidthM * kCaptionHeight / kCaptionWidth;
  const std::wstring& Caption(const MpvVideo& video) const {
    return use_ai_ ? translated_ : video.Caption();
  }
  CaptionAnchor caption_anchor_;
  bool mode_chosen_ = false;
  bool caption_hit_ = false;
  bool initial_ = true;
  bool visible_ = false;
  bool hit_ = false;
  bool placed_ = false;
  OverlayGrab grab_;
  int page_ = 0;
  int speed_ = 100;
  bool loop_ = false;
  int filters_[3]{};
  int sleep_minutes_ = 0;
  Clock::time_point sleep_until_{};
  Clock::time_point next_clock_{};
  int delay_ms_ = 0;
  int caption_size_ = 60;
  int drawn_size_ = 0;
  bool ai_available_ = false;
  bool use_ai_ = false;
  bool toggle_ai_ = false;
  std::string ai_phase_;
  std::wstring translated_;
  std::wstring last_caption_;
  std::vector<uint32_t> caption_pixels_;
  SeekFeedback seek_;
  bool seek_dirty_ = false;
  std::vector<uint32_t> seek_pixels_;
  TimelineDrag drag_;
  int saved_volume_ = 100;
  Clock::time_point last_use_{};
  XrPosef pose_{};
  XrPosef cursor_{};
  VideoAction hover_ = VideoAction::kNone;
  VideoBar drawn_;
  std::vector<uint32_t> pixels_;
};

// "screen <panel|video> <width> <distance> <height> <curved>" fields from [at].
bool ParsePlacement(const std::vector<std::string>& fields, size_t at, Placement* out) {
  if (fields.size() < at + 4) return false;
  Placement placement;
  placement.width = static_cast<float>(atof(fields[at].c_str()));
  placement.distance = static_cast<float>(atof(fields[at + 1].c_str()));
  placement.height = static_cast<float>(atof(fields[at + 2].c_str()));
  placement.curved = fields[at + 3] == "1";
  if (!(placement.width > 0) || !(placement.distance > 0)) return false;
  *out = placement.Clamped();
  return true;
}

std::string PlacementLine(const char* which, const Placement& placement) {
  char line[128];
  snprintf(line, sizeof(line), "screen\t%s\t%.3f\t%.3f\t%.3f\t%d", which, placement.width,
           placement.distance, placement.height, placement.curved ? 1 : 0);
  return line;
}

// Moves and resizes [target] with the other hand's stick. True while it does.
bool AdjustScreen(const XrInput& input, float seconds, Placement* target) {
  if (input.resize == 0.0f && input.move == 0.0f) return false;
  target->width *= std::exp(input.resize * kResizeSpeed * seconds);
  target->distance += input.move * kMoveSpeed * seconds;  // up pushes it away
  *target = target->Clamped();
  return true;
}

SceneInfo SceneFor(int environment, const Placement& screen, float screen_height,
                   float light, float time) {
  SceneInfo scene;
  scene.environment = environment;
  scene.screen_center[0] = 0.0f;
  scene.screen_center[1] = screen.height;
  scene.screen_center[2] = -screen.distance;
  scene.screen_size[0] = screen.width;
  scene.screen_size[1] = screen_height;
  scene.screen_light = light;
  scene.time = time;
  return scene;
}

// Panel mode: the app's window floats in the headset and the controllers
// drive it. "Play in VR" from the app arrives over the bridge and switches
// this session to the video, with the app window below it as a remote; Y
// returns to the panel. Settings (screen size, surroundings, video mode)
// come from the app; the other hand's stick moves and resizes the screen.
int RunPanel(HINSTANCE instance, const Options& options) {
  const bool direct = !options.source.empty();
  HWND app = reinterpret_cast<HWND>(static_cast<intptr_t>(options.window));
  if (!IsWindow(app)) return kExitBadArguments;
  Bridge bridge;
  if (!bridge.Connect(options.bridge_port, Utf8(options.token))) return kExitError;
  GlContext gl;
  if (!gl.Create(instance)) return kExitGraphics;
  XrPlayer xr;
  if (!xr.CreateInstance()) return kExitNoRuntime;

  if (direct) {
    CreateStatusWindow(instance, options);
    SetStatus(options.text_waiting);
  }
  bridge.Send("state\twaiting");
  std::vector<std::string> lines;
  const auto deadline =
      std::chrono::steady_clock::now() + std::chrono::seconds(options.wait_seconds);
  while (!xr.TryGetSystem()) {
    PumpMessages();
    if (g_ui.close_requested) return kExitOk;
    lines.clear();
    if (!bridge.Receive(&lines)) return kExitOk;  // the app closed
    if (std::chrono::steady_clock::now() > deadline) return kExitNoHeadset;
    Sleep(500);
  }
  // A minimized window cannot be captured.
  if (IsIconic(app)) {
    ShowWindow(app, SW_RESTORE);
    Sleep(400);
  }
  WindowCapture capture;
  bool capturing = false;
  for (int attempt = 0; attempt < 3 && !capturing; attempt++) {
    if (attempt > 0) Sleep(400);
    capturing = capture.Start(app, gl);
  }
  if (!capturing) return kExitGraphics;
  if (!xr.CreateSession(gl)) return kExitGraphics;
  EnvironmentRenderer environment;
  // Without it there are no surroundings, nothing else.
  if (environment.Init() && !(direct && options.projection == kEquirect360)) {
    environment.Preload(options.environment);
  }
  const std::wstring audio_device = xr.AudioOutputDevice();
  VrMenu menu;
  const bool menu_ready = menu.Init();
  const std::vector<uint32_t> cursor_pixels = CursorPixels();
  bool cursor_uploaded = false;
  if (menu_ready) {
    // The first draw scales the surroundings pictures (about 50 ms): now,
    // not in a headset frame.
    MenuState warm_up;
    warm_up.open = true;
    menu.Update(warm_up);
  }
  bool passthrough_told = xr.passthrough_available();
  bridge.Send(passthrough_told ? "passthrough\t1" : "passthrough\t0");

  // Until the app sends the saved place; LinkVrScreen.panelDefault.
  Placement panel_place{2.6f, 1.5f, 0.0f, false};
  Placement video_place{3.2f, 2.6f, 0.0f, false};
  int surroundings = std::clamp(options.environment, 0, kEnvCount - 1);
  std::unique_ptr<MpvVideo> video;
  VideoMode mode;
  bool video_started = false;
  bool auto_paused = false;
  bool controls = false;  // the remote under the video
  bool remote_placed = false;
  XrPosef remote_pose{};
  OverlayGrab remote_grab;
  PlaybackOverlay playback;
  bool follow_captions = true;
  if (direct) {
    video = std::make_unique<MpvVideo>();
    if (!video->Open(gl, options, audio_device)) return kExitVideoFailed;
    mode = VideoMode{options.projection, options.stereo};
    playback = PlaybackOverlay(options.playback);
    playback.detector = StereoDetector(options.detect_stereo);
    playback.menu = &menu;
    bridge.Send("state\tvideo");
  } else {
    bridge.Send("state\tpanel");
  }
  int exit_code = kExitOk;
  bool adjusting = false;
  // A resize handle held with the trigger: the corner follows the ray. Or the
  // move bar: pulling the controller in brings the screen nearer, pushing it
  // out sends it away, and the screen's height follows where the ray points.
  struct Grab {
    bool active = false;
    bool move = false;   // the move bar, not a corner
    float width = 0;     // screen width when grabbed
    float radius = 0;    // the ray's distance from the screen centre then
    Placement start;     // move: the placement when grabbed
    float origin_z = 0;  // move: the controller's z then
    float offset = 0;    // move: screen height minus where the ray met it
  } grab;
  // Where [origin] + t [direction] crosses the plane z = -distance; false
  // when the ray does not point ahead enough.
  auto ray_height = [](const XrVector3f& origin, const XrVector3f& direction, float distance,
                       float* height) {
    if (direction.z > -0.15f) return false;
    *height = origin.y + direction.y * ((-distance - origin.z) / direction.z);
    return true;
  };
  // The floating menu: open or not, where it floats, and the menu button.
  bool menu_open = false;
  bool menu_place_pending = false;  // put it before the head at the next frame
  XrPosef menu_pose{};
  menu_pose.orientation.w = 1.0f;
  menu_pose.position = {0.0f, -kMenuDrop, -kMenuDistance};
  bool menu_button_down = false;
  bool menu_button_held_done = false;  // held long enough: recentered
  std::chrono::steady_clock::time_point menu_button_since{};
  // A trigger pull off the open menu closes it and is not a click anywhere.
  bool swallow_trigger = false;
  int menu_held_item = -1;  // the menu item the trigger went down on
  std::chrono::steady_clock::time_point menu_held_since{};
  std::chrono::steady_clock::time_point menu_last_repeat{};
  auto set_menu_open = [&](bool open) {
    if (open == menu_open || !menu_ready) return;
    menu_open = open;
    menu_place_pending = open;
    menu_held_item = -1;
    Log("menu %s", open ? "opened" : "closed");
  };
  PanelPointer last;
  POINT last_client{0, 0};
  bool entered_held = false;  // trigger held when the ray came onto the window
  bool entered_held_grip = false;
  // Double-clicking with the trigger (see kDoublePullWindow).
  struct LastClick {
    bool valid = false;
    std::chrono::steady_clock::time_point released{};
    POINT at{0, 0};
  } last_click;
  bool press_was_double = false;
  bool swallow_press = false;  // a second pull turned into "open": not sent
  std::chrono::steady_clock::time_point swallow_since{};
  bool pending_open = false;
  std::chrono::steady_clock::time_point open_time{};
  POINT open_point{0, 0};
  char message[160];
  const auto start = std::chrono::steady_clock::now();
  auto last_frame = start;
  auto last_status = start;

  // The pointer leaves the window: finish a press and end hover.
  auto release_pointer = [&] {
    if (!last.hit) return;
    if (last.down || last.secondary) {
      snprintf(message, sizeof(message), "pointer\tup\t%ld\t%ld", last_client.x,
               last_client.y);
      bridge.Send(message);
    }
    bridge.Send("pointer\tleave\t0\t0");
    last = PanelPointer{};
  };
  auto back_to_panel = [&] {
    video.reset();
    controls = false;
    remote_placed = false;
    remote_grab.active = false;
    release_pointer();
    xr.InvalidatePanel();
    if (direct) {
      xr.RequestExit();
    } else {
      bridge.Send("state\tpanel");
    }
  };

  while (true) {
    PumpMessages();
    if (direct && g_ui.close_requested) {
      g_ui.close_requested = false;
      xr.RequestExit();
    }
    if (!xr.PollEvents()) break;
    lines.clear();
    if (!bridge.Receive(&lines)) xr.RequestExit();  // the app closed
    for (const std::string& line : lines) {
      const auto fields = SplitFields(line);
      const std::string& kind = fields[0];
      if (kind == "play" && fields.size() >= 6) {
        Options play = options;
        play.projection = std::clamp(atoi(fields[1].c_str()), 0, 2);
        play.stereo = std::clamp(atoi(fields[2].c_str()), 0, 2);
        play.position_ms = std::max(0LL, _atoi64(fields[3].c_str()));
        play.source = Wide(fields[5]);
        play.playback = {};
        if (fields.size() >= 8 && !fields[7].empty() && !play.playback.Parse(fields[7])) {
          bridge.Send("error\tvideo");
          continue;
        }
        video = std::make_unique<MpvVideo>();
        if (!video->Open(gl, play, audio_device)) {
          video.reset();
          bridge.Send("error\tvideo");
          continue;
        }
        release_pointer();
        mode = VideoMode{play.projection, play.stereo};
        playback = PlaybackOverlay(play.playback);
        playback.follow_captions = follow_captions;
        playback.detector = StereoDetector(fields.size() >= 9 && fields[8] == "1");
        playback.menu = &menu;
        if (fields.size() >= 7) playback.media_id = fields[6];
        video_started = false;
        auto_paused = false;
        controls = false;
        bridge.Send("state\tvideo");
        Log("playing a video, projection %d, stereo %d", mode.projection, mode.stereo);
      } else if (kind == "caption" && video) {
        playback.CaptionMessage(fields);
      } else if (kind == "caption-follow" && fields.size() == 2) {
        playback.follow_captions = follow_captions = fields[1] == "1";
      } else if (kind == "mode") {
        playback.ApplyMode(fields, mode);
      } else if (kind == "screen" && fields.size() >= 6) {
        Placement placement;
        if (ParsePlacement(fields, 2, &placement)) {
          (fields[1] == "video" ? video_place : panel_place) = placement;
          Log("app: %s screen %.2f m wide, %.2f m away, height %.2f, curved %d",
              fields[1].c_str(), placement.width, placement.distance, placement.height,
              placement.curved ? 1 : 0);
        }
      } else if (kind == "env" && fields.size() >= 2) {
        surroundings = std::clamp(atoi(fields[1].c_str()), 0, kEnvCount - 1);
        Log("app: surroundings %d", surroundings);
      } else if (kind == "pause" && fields.size() >= 2 && video) {
        video->SetPaused(fields[1] == "1");
      } else if (kind == "seek" && fields.size() >= 2 && video) {
        video->SeekAbsolute(atof(fields[1].c_str()) / 1000.0);
      } else if (kind == "stop" && video) {
        back_to_panel();
      } else if (kind == "controls" && fields.size() >= 2) {
        controls = fields[1] == "1" && video != nullptr;
      } else if (kind == "recenter") {
        Log("app: recenter");
        xr.Recenter();
        if (menu_open) menu_place_pending = true;
      } else if (kind == "labels") {
        menu.SetLabels(fields, 1);
      } else if (kind == "menu" && fields.size() >= 2) {
        set_menu_open(fields[1] == "1");
      }
    }
    if (video_started && video) {
      const bool focused = xr.running() && xr.focused();
      if (!focused && !auto_paused && !video->Paused()) {
        auto_paused = true;
        video->SetPaused(true);
      } else if (focused && auto_paused) {
        auto_paused = false;
        video->SetPaused(false);
      }
    }
    if (!xr.running()) {
      Sleep(10);
      continue;
    }
    const auto now = std::chrono::steady_clock::now();
    const float seconds = std::min(std::chrono::duration<float>(now - last_frame).count(), 0.1f);
    last_frame = now;
    const float time = std::chrono::duration<float>(now - start).count();
    if (!xr.BeginFrame()) continue;
    // From here on every path reaches EndFrame.
    XrInput input = xr.ReadInput();
    if (direct) {
      input.toggle_play |= g_ui.toggle_play;
      input.cycle_stereo |= g_ui.cycle_stereo;
      if (input.seek == 0) input.seek = g_ui.seek;
      g_ui.toggle_play = g_ui.cycle_stereo = false;
      g_ui.seek = 0;
    }
    // [input] as read; below, [input] loses what the floating menu took.
    const XrInput raw = input;
    // The menu button: a press opens or closes the floating menu, holding it
    // recenters.
    if (raw.menu) {
      menu_button_down = true;
      menu_button_held_done = false;
      menu_button_since = now;
    }
    if (menu_button_down) {
      if (!raw.menu_held) {
        menu_button_down = false;
        if (!menu_button_held_done) set_menu_open(!menu_open);
      } else if (!menu_button_held_done && now - menu_button_since >= kMenuHold) {
        menu_button_held_done = true;
        Log("menu button held: recenter");
        xr.Recenter();
        if (menu_open) menu_place_pending = true;
      }
    }
    // The stick click (next 3D layout while a video plays) opens or closes
    // the app's surroundings picker on the file browser screen.
    if (!video && input.cycle_stereo) {
      Log("stick click: surroundings picker");
      bridge.Send("surroundings");
    }

    // Consume B once in the foreground layer. Flutter knows which dialog
    // or folder is on top. Only Y can end the browser session at its root.
    if (input.back && !menu_open && !input.exit) {
      input.back = input.trigger_pressed = input.grip_pressed = false;
      if (!video || controls) {
        bridge.Send("back");
      } else if (!playback.BackPage(now)) {
        back_to_panel();
      }
    }
    if (video) {
      video->PollEvents();
      if (video->state() == MpvVideo::State::kFailed) {
        if (direct) exit_code = kExitVideoFailed;
        bridge.Send("error\tvideo");
        back_to_panel();
      } else if (input.exit && !menu_open) {  // with the menu open, B/Y closes it
        back_to_panel();
        input.exit = false;  // consume it before handling the file browser
      }
    }
    // The floating menu, or its button under the file browser screen, comes
    // first: where the ray is on it the app does not see the ray.
    const float panel_aspect = capture.width() > 0 && capture.height() > 0
                                   ? static_cast<float>(capture.width()) / capture.height()
                                   : 16.0f / 9.0f;
    const Placement menu_panel = Staged(panel_place, surroundings, panel_aspect);
    const float shown_panel_height =
        capture.width() > 0
            ? menu_panel.width * static_cast<float>(capture.height()) / capture.width()
            : menu_panel.width * 0.56f;
    MenuState menu_state;
    menu_state.open = menu_open;
    menu_state.video = video != nullptr;
    menu_state.environment = surroundings;
    menu_state.curved = (video ? video_place : panel_place).curved;
    menu_state.curved_available = xr.curved_screens();
    // The closed menu shows its button under the file browser screen only.
    const bool menu_shown = menu_ready && (menu_open || !video);
    XrPosef overlay_pose{};
    float overlay_width = 0;
    float overlay_height = 0;
    if (menu_shown) {
      menu.Prepare(menu_state);
      if (menu_open) {
        XrPosef head{};
        if (!xr.recentering() && xr.HeadPose(&head)) {
          if (menu_place_pending) menu_pose = PoseInFrontOf(head, kMenuDistance, kMenuDrop);
          FaceEyes(menu_pose, head.position);
          menu_place_pending = false;
        }
        overlay_pose = menu_pose;
        overlay_width = kMenuWidth;
      } else {
        // Centred under the move bar, facing the eyes.
        overlay_width = kMenuButtonWidth * menu_panel.distance;
        const float button_height = overlay_width * menu.height() / menu.width();
        const float y = menu_panel.height - shown_panel_height / 2.0f -
                        menu_panel.width * kHandleMargin * 2.6f - button_height / 2.0f;
        overlay_pose = FlatScreenPose(Placement{overlay_width, menu_panel.distance, y, false});
      }
      overlay_height = overlay_width * menu.height() / menu.width();
    }
    int menu_hover = -1;
    bool on_menu = false;
    float menu_hit[3] = {0, 0, 0};
    // Not while it waits to be placed: it is not drawn then.
    if (menu_shown && raw.has_ray && !grab.active && !(menu_open && menu_place_pending)) {
      const XrVector3f origin{raw.ray_origin[0], raw.ray_origin[1], raw.ray_origin[2]};
      const XrVector3f direction{raw.ray_direction[0], raw.ray_direction[1],
                                 raw.ray_direction[2]};
      double mx = 0, my = 0;
      float t = 0;
      if (HitQuad(overlay_pose, overlay_width, overlay_height, menu.width(), menu.height(),
                  origin, direction, &mx, &my, &t)) {
        on_menu = true;
        menu_hover = menu.ItemAt(mx, my);
        menu_hit[0] = origin.x + direction.x * t;
        menu_hit[1] = origin.y + direction.y * t;
        menu_hit[2] = origin.z + direction.z * t;
      }
    }
    auto run_menu = [&](const MenuItem& item) {
      Placement& target = video ? video_place : panel_place;
      const char* which = video ? "video" : "panel";
      switch (item.action) {
        case MenuAction::kEnvironment:
          if (item.environment != surroundings) {
            surroundings = item.environment;
            Log("menu: surroundings %d", surroundings);
            bridge.Send("env\t" + std::to_string(surroundings));
          }
          break;
        case MenuAction::kRecenter:
          Log("menu: recenter");
          xr.Recenter();
          menu_place_pending = true;
          break;
        case MenuAction::kSmaller:
        case MenuAction::kBigger:
          target.width *= item.action == MenuAction::kBigger ? kMenuStep : 1.0f / kMenuStep;
          target = target.Clamped();
          bridge.Send(PlacementLine(which, target));
          break;
        case MenuAction::kNearer:
        case MenuAction::kFarther:
          target.distance *= item.action == MenuAction::kFarther ? kMenuStep : 1.0f / kMenuStep;
          target = target.Clamped();
          bridge.Send(PlacementLine(which, target));
          break;
        case MenuAction::kCurved:
          target.curved = !target.curved;
          Log("menu: %s screen %s", which, target.curved ? "curved" : "flat");
          bridge.Send(PlacementLine(which, target));
          break;
        case MenuAction::kSettings:
          // The dialog opens on the file browser screen.
          bridge.Send("settings");
          set_menu_open(false);
          break;
        case MenuAction::kBackToFiles:
          set_menu_open(false);
          if (video) back_to_panel();
          break;
        case MenuAction::kLeave:
          Log("menu: leave VR mode");
          xr.RequestExit();
          break;
        case MenuAction::kClose:
          set_menu_open(false);
          break;
        case MenuAction::kOpen:
          set_menu_open(true);
          break;
        case MenuAction::kNone:
          break;
      }
    };
    // Trigger (or A/X) on an item runs it; size and distance repeat while held.
    if (!raw.trigger) {
      menu_held_item = -1;
      swallow_trigger = false;
    }
    if (on_menu && !swallow_trigger && menu_hover >= 0 &&
        (raw.trigger_pressed || raw.toggle_play)) {
      const MenuItem item = menu.items()[static_cast<size_t>(menu_hover)];
      menu_held_item = raw.trigger ? menu_hover : -1;
      menu_held_since = menu_last_repeat = now;
      run_menu(item);
    } else if (on_menu && menu_held_item >= 0 && menu_hover == menu_held_item &&
               menu_held_item < static_cast<int>(menu.items().size()) &&
               menu.items()[static_cast<size_t>(menu_held_item)].repeats &&
               now - menu_held_since >= kMenuRepeatDelay &&
               now - menu_last_repeat >= kMenuRepeatEvery) {
      menu_last_repeat = now;
      run_menu(menu.items()[static_cast<size_t>(menu_held_item)]);
    } else if (menu_open && !on_menu && raw.trigger_pressed && !grab.active) {
      // A pull away from the open menu closes it, and is not a click.
      set_menu_open(false);
      swallow_trigger = true;
    }
    if (menu_open && (raw.back || raw.exit)) {
      set_menu_open(false);
      input.back = false;
      input.exit = false;
    }
    if (on_menu) {
      input.has_ray = false;
      input.trigger = input.trigger_pressed = input.grip = false;
      input.toggle_play = false;
      input.scroll = 0.0f;
      input.seek = 0;
    }
    if (menu_shown && menu_state.open) {
      input.toggle_play = input.cycle_stereo = input.grip_pressed = false;
      input.volume = input.seek = 0;
      input.trigger_pressed = false;
    }
    if (swallow_trigger) input.trigger = input.trigger_pressed = false;
    // The menu may have opened, closed or changed what it shows. Opened or
    // closed, it is laid out anew and the hovered item means nothing there.
    const bool same_layout = menu_state.open == menu_open && menu_state.video == (video != nullptr);
    menu_state.open = menu_open;
    menu_state.video = video != nullptr;
    menu_state.environment = surroundings;
    menu_state.curved = (video ? video_place : panel_place).curved;
    menu_state.hover = same_layout ? menu_hover : -1;
    menu_state.pressed = same_layout && on_menu && raw.trigger && menu_hover >= 0;

    Placement& screen = video ? video_place : panel_place;
    if (AdjustScreen(input, seconds, &screen)) {
      if (!adjusting) Log("thumbstick moves the %s screen", video ? "video" : "panel");
      adjusting = true;
    } else if (adjusting) {
      adjusting = false;
      Log("%s screen now %.2f m wide, %.2f m away", video ? "video" : "panel", screen.width,
          screen.distance);
      bridge.Send(PlacementLine(video ? "video" : "panel", screen));
    }

    // Dragging a resize handle of the app window.
    const bool curved_panel = panel_place.curved && xr.curved_screens();
    const XrVector3f ray_origin{input.ray_origin[0], input.ray_origin[1], input.ray_origin[2]};
    const XrVector3f ray_direction{input.ray_direction[0], input.ray_direction[1],
                                   input.ray_direction[2]};
    if (grab.active) {
      if (!input.trigger || video) {
        grab.active = false;
        if (grab.move) {
          Log("move bar: panel now %.2f m away, height %.2f", panel_place.distance,
              panel_place.height);
        } else {
          Log("handle: panel now %.2f m wide", panel_place.width);
        }
        bridge.Send(PlacementLine("panel", panel_place));
      } else if (input.has_ray && grab.move) {
        // 30 cm of pull halves the distance, whatever it is.
        const float pulled = ray_origin.z - grab.origin_z;
        panel_place.distance = grab.start.distance * std::exp(-pulled * 2.3f);
        panel_place = panel_place.Clamped();
        // The ray meets the screen where it is shown (the cinema's wall);
        // the placement is that over the cinema's scale.
        const Placement shown = Staged(panel_place, surroundings, panel_aspect);
        float height = 0;
        if (ray_height(ray_origin, ray_direction, shown.distance, &height)) {
          panel_place.height = (height + grab.offset) * panel_place.distance / shown.distance;
        }
        panel_place = panel_place.Clamped();
      } else if (input.has_ray) {
        float x = 0, y = 0, t = 0;
        if (ScreenPoint(Staged(panel_place, surroundings, panel_aspect), curved_panel, ray_origin,
                        ray_direction, &x, &y, &t)) {
          const float radius = std::hypot(x, y);
          if (radius > 0.01f) {
            panel_place.width = grab.width * radius / grab.radius;
            panel_place = panel_place.Clamped();
            // No wider than it is shown: the cinema's frame limits it.
            panel_place.width =
                std::min(panel_place.width,
                         Staged(panel_place, surroundings, panel_aspect).width /
                             StageScale(panel_place, surroundings));
          }
        }
      }
    }

    PanelPointer pointer;
    bool panel_shown = false;
    SceneInfo scene;
    if (video) {
      if (!video_started && xr.focused()) {
        video_started = true;
        video->SetPaused(false);
        if (direct) SetStatus(options.text_playing);
      }
      // Grip toggles the full Flutter remote. The trigger operates the
      // lightweight playback bar without needing window capture.
      if (input.grip_pressed ||
          (!menu_ready && !controls && input.trigger_pressed)) {
        controls = !controls;
        input.trigger_pressed = false;
        bridge.Send(controls ? "controls\t1" : "controls\t0");
      }
      if (controls) input.grip = false;
      playback.Handle(xr, *video, mode, input, menu_ready && !menu_open, controls, now);
      if (follow_captions != playback.follow_captions) {
        follow_captions = playback.follow_captions;
        bridge.Send(follow_captions ? "caption-follow\t1" : "caption-follow\t0");
      }
      if (playback.settings_requested) {
        playback.settings_requested = false;
        controls = true;
        input.trigger_pressed = false;
        bridge.Send("controls\t1");
      }
      const bool changed = xr.UpdateVideo(*video, mode);
      if (changed) playback.detector.Inspect(gl.gl(), *video, mode);
      const Placement shown_video =
          Staged(video_place, surroundings, VideoAspect(*video, mode));
      xr.AddVideo(*video, changed, mode, shown_video);
      if (!controls || xr.recentering()) {
        remote_placed = false;
        remote_grab.active = false;
      }
      if (controls && !menu_open && !xr.recentering()) {
        // Only copy the window when it will be displayed. While pointing
        // at the full remote the stick scrolls its settings list.
        XrPosef head{};
        const XrVector3f origin{input.ray_origin[0], input.ray_origin[1], input.ray_origin[2]};
        const XrVector3f direction{input.ray_direction[0], input.ray_direction[1], input.ray_direction[2]};
        if (xr.HeadPose(&head)) {
          if (!remote_placed) {
            remote_pose = PoseInFrontOf(head, kRemotePlacement.distance, -kRemotePlacement.height);
            remote_placed = true;
            xr.InvalidatePanel();
          }
          remote_grab.Update(remote_pose, head.position, origin, direction,
                             input.trigger && input.has_ray);
        } else {
          remote_grab.active = false;
        }
        if (remote_placed) {
          const bool fresh = capture.Poll();
          Placement size = kRemotePlacement;
          if (capture.height() > 0 && capture.width() > 0) {
            size.width = std::min(size.width, 1.05f * capture.width() / capture.height());
          }
          pointer = xr.AddPanel(capture, fresh, size, input,
                                remote_grab.active ? Handles::kRemoteMoving : Handles::kRemote,
                                &remote_pose);
          if (pointer.bar && input.trigger_pressed) {
            remote_grab.Begin(remote_pose, origin,
                              {pointer.hit_point[0], pointer.hit_point[1], pointer.hit_point[2]});
          }
          if (remote_grab.active) pointer.hit = false;
        }
        if (!pointer.hit && input.seek) video->SeekRelative(input.seek * kSeekStepSeconds);
        if (!pointer.hit && input.volume) video->AdjustVolume(input.volume * 5);
        panel_shown = true;
      }
      if (controls && input.trigger_pressed && !pointer.hit && !pointer.bar && !menu_open) {
        controls = false;
        remote_placed = false;
        bridge.Send("controls\t0");
      }
      playback.SendClock(bridge, *video, mode, now);
      if (menu_ready && !menu_open && !controls) playback.Draw(xr, *video, mode, cursor_pixels);
      if (now - last_status > std::chrono::milliseconds(250)) {
        last_status = now;
        snprintf(message, sizeof(message), "video\t%lld\t%lld\t%d\t%d\t%d",
                 static_cast<long long>(video->Position() * 1000),
                 static_cast<long long>(video->Duration() * 1000), video->Paused() ? 1 : 0,
                 mode.projection, mode.stereo);
        bridge.Send(message);
      }
      scene = SceneFor(surroundings, shown_video,
                       xr.video_screen_height(), 1.0f, time);
    } else if (!direct) {
      // Staged again: a grab may have moved it since the menu's hit test.
      const Placement shown_panel = Staged(panel_place, surroundings, panel_aspect);
      pointer = xr.AddPanel(capture, capture.Poll(), shown_panel, input,
                            !grab.active ? Handles::kShown
                            : grab.move  ? Handles::kMoving
                                         : Handles::kGrabbed);
      panel_shown = true;
      if (!grab.active && pointer.bar && input.trigger_pressed && input.has_ray) {
        grab = Grab{};
        grab.active = true;
        grab.move = true;
        grab.start = panel_place;
        grab.origin_z = ray_origin.z;
        float height = 0;
        grab.offset = ray_height(ray_origin, ray_direction, shown_panel.distance, &height)
                          ? shown_panel.height - height
                          : 0.0f;
        Log("move bar: grabbed at %.2f m away", panel_place.distance);
      } else if (!grab.active && pointer.handle && input.trigger_pressed) {
        float x = 0, y = 0, t = 0;
        if (ScreenPoint(shown_panel, curved_panel, ray_origin, ray_direction, &x, &y, &t) &&
            std::hypot(x, y) > 0.05f) {
          grab = Grab{};
          grab.active = true;
          grab.width = panel_place.width;
          grab.radius = std::hypot(x, y);
          Log("handle: grabbed at %.2f m wide", grab.width);
        }
      }
      // While resizing, the app does not see the ray.
      if (grab.active) pointer.hit = false;
      if (input.exit) xr.RequestExit();
      const float panel_height =
          capture.width() > 0
              ? shown_panel.width * static_cast<float>(capture.height()) / capture.width()
              : shown_panel.width * 0.56f;
      scene = SceneFor(surroundings, shown_panel, panel_height, 0.35f, time);
    }
    if ((panel_shown || menu_open) && raw.has_ray) {
      scene.beam = true;
      for (int i = 0; i < 3; i++) {
        scene.beam_from[i] = raw.ray_origin[i];
        scene.beam_to[i] = on_menu ? menu_hit[i]
                           : pointer.hit || pointer.handle || pointer.bar || grab.active
                               ? pointer.hit_point[i]
                               : raw.ray_origin[i] + raw.ray_direction[i] * 4.0f;
      }
    }
    // The floating menu, over everything else. Re-laid out if an action
    // above opened or closed it.
    if (menu_ready && (menu_open || (!video && !direct))) {
      const Placement& shown_panel = menu_panel;
      const bool menu_changed = menu.Update(menu_state);
      if (menu_open) {
        XrPosef head{};
        if (menu_place_pending && !xr.recentering() && xr.HeadPose(&head)) {
          menu_pose = PoseInFrontOf(head, kMenuDistance, kMenuDrop);
          menu_place_pending = false;
        }
        if (!menu_place_pending) {
          xr.AddOverlay(0, menu.pixels(), menu.width(), menu.height(), menu_changed, menu_pose,
                        kMenuWidth, kMenuWidth * menu.height() / menu.width());
        }
      } else {
        const float width = kMenuButtonWidth * shown_panel.distance;
        const float height = width * menu.height() / menu.width();
        const float y = shown_panel.height - shown_panel_height / 2.0f -
                        shown_panel.width * kHandleMargin * 2.6f - height / 2.0f;
        xr.AddOverlay(1, menu.pixels(), menu.width(), menu.height(), menu_changed,
                      FlatScreenPose(Placement{width, shown_panel.distance, y, false}), width,
                      height);
      }
      // The cursor where the ray meets the menu, a little in front of it.
      if (on_menu && same_layout) {
        XrPosef cursor = overlay_pose;
        const XrVector3f normal = Rotate(overlay_pose.orientation, XrVector3f{0.0f, 0.0f, 1.0f});
        cursor.position = {menu_hit[0] + normal.x * 0.003f, menu_hit[1] + normal.y * 0.003f,
                           menu_hit[2] + normal.z * 0.003f};
        const float size = kMenuCursorWidth * (menu_open ? 1.0f : shown_panel.distance / 1.5f);
        xr.AddOverlay(2, cursor_pixels.data(), kMenuCursorPixels, kMenuCursorPixels,
                      !cursor_uploaded, cursor, size, size);
        cursor_uploaded = true;
      }
    }
    // A 360° video covers everything.
    if (video && mode.projection == kEquirect360) {
      environment.Update(kEnvNone);
    } else {
      xr.AddEnvironment(environment, scene);
    }
    xr.EndFrame();
    if (passthrough_told != xr.passthrough_available()) {
      passthrough_told = !passthrough_told;
      bridge.Send(passthrough_told ? "passthrough\t1" : "passthrough\t0");
    }

    if (pending_open && !swallow_press && now >= open_time) {
      pending_open = false;
      if (!video) {
        snprintf(message, sizeof(message), "open\t%ld\t%ld", open_point.x, open_point.y);
        bridge.Send(message);
      }
    }
    if (!panel_shown || !pointer.hit) {
      release_pointer();
      continue;
    }
    PanelPointer current = pointer;
    // A trigger already held when the ray reaches the window is not a press
    // there: hover until it is released.
    if (!last.hit) entered_held = pointer.down;
    if (!last.hit) entered_held_grip = pointer.secondary;
    if (entered_held) {
      if (pointer.down) {
        current.down = false;
      } else {
        entered_held = false;
      }
    }
    if (entered_held_grip) {
      if (pointer.secondary) {
        current.secondary = false;
      } else {
        entered_held_grip = false;
      }
    }
    // One button at a time: a press holds until it is released.
    if (last.secondary) {
      current.down = false;
    } else if (last.down || current.down) {
      current.secondary = false;
    }
    POINT client = capture.ToClient(pointer.x, pointer.y);
    // A second trigger pull near the first click is a double-click. The app
    // wants the second click within 300 ms and the ray shakes between pulls,
    // so: soon enough, it lands where the first click did; later, up to
    // kDoublePullWindow, it is not sent and the app opens that spot instead
    // (as A/X does).
    if (!video && current.down && !last.down && !swallow_press) {
      const long slop = std::max(24L, static_cast<long>(capture.width() * kDoublePullSlop));
      // ("near" is a macro in windows.h.)
      const bool close_by = last_click.valid && std::labs(client.x - last_click.at.x) <= slop &&
                            std::labs(client.y - last_click.at.y) <= slop;
      const auto since = now - last_click.released;
      if (close_by && since <= kNativeDoubleClick) {
        client = last_click.at;
        press_was_double = true;  // a third pull starts afresh
      } else if (close_by && since <= kDoublePullWindow) {
        swallow_press = true;
        swallow_since = now;
        pending_open = true;
        open_point = last_click.at;
        // Not sooner than the app's double-click time after the first click,
        // or the first click and the opening clicks would pair up.
        open_time = last_click.released + kOpenAfterClick;
        last_click.valid = false;
        Log("double pull after %lld ms: opening", static_cast<long long>(
            std::chrono::duration_cast<std::chrono::milliseconds>(since).count()));
      }
    }
    if (swallow_press) {
      if (!pointer.down) {
        swallow_press = false;  // a quick second click: the open goes ahead
      } else if (now - swallow_since > kDoublePullHold) {
        // Held: the start of a drag, not a double-click. Press now.
        swallow_press = false;
        pending_open = false;
        Log("double pull held: pressing instead");
      } else {
        current.down = false;
      }
    }
    const bool moved = client.x != last_client.x || client.y != last_client.y;
    if (!current.down && last.down) {
      // This click can be the first of a double-click, unless it ended one.
      last_click.valid = !video && !press_was_double;
      last_click.released = now;
      last_click.at = client;
      press_was_double = false;
    }
    if (current.down != last.down) {
      snprintf(message, sizeof(message), "pointer\t%s\t%ld\t%ld",
               current.down ? "down" : "up", client.x, client.y);
      bridge.Send(message);
    } else if (current.secondary != last.secondary) {
      snprintf(message, sizeof(message), "pointer\t%s\t%ld\t%ld\t2",
               current.secondary ? "down" : "up", client.x, client.y);
      bridge.Send(message);
    } else if (moved || !last.hit) {
      snprintf(message, sizeof(message), "pointer\tmove\t%ld\t%ld", client.x, client.y);
      bridge.Send(message);
    }
    // A/X opens what the pointer is on (the app double-clicks it).
    if (!video && input.toggle_play && !current.down && !current.secondary) {
      snprintf(message, sizeof(message), "open\t%ld\t%ld", client.x, client.y);
      bridge.Send(message);
    }
    if (input.scroll != 0.0f) {
      snprintf(message, sizeof(message), "scroll\t%ld\t%ld\t%d", client.x, client.y,
               static_cast<int>(-input.scroll * 15.0f));
      bridge.Send(message);
    }
    last_client = client;
    last = current;
  }
  return exit_code;
}

int Play(HINSTANCE instance, const Options& options) {
  if (options.probe_menu) return ProbeMenu(options);
  if (options.probe_scene >= 0) return ProbeScene(instance, options);
  if (options.probe_seconds > 0) {
    return options.window != 0 ? ProbeCapture(instance, options)
                               : Probe(instance, options);
  }
  if (options.window != 0) return RunPanel(instance, options);
  GlContext gl;
  if (!gl.Create(instance)) return kExitGraphics;
  MpvVideo video;
  XrPlayer xr;
  if (!xr.CreateInstance()) return kExitNoRuntime;

  CreateStatusWindow(instance, options);
  SetStatus(options.text_waiting.empty()
                ? L"Waiting for the headset. Put it on and start Quest Link or Air Link."
                : options.text_waiting);
  const auto deadline =
      std::chrono::steady_clock::now() + std::chrono::seconds(options.wait_seconds);
  while (!xr.TryGetSystem()) {
    PumpMessages();
    if (g_ui.close_requested) return kExitOk;
    if (std::chrono::steady_clock::now() > deadline) {
      Log("no headset after %d s", options.wait_seconds);
      return kExitNoHeadset;
    }
    Sleep(500);
  }

  if (!video.Open(gl, options, xr.AudioOutputDevice())) return kExitVideoFailed;
  Bridge subtitles;
  if (options.bridge_port > 0) subtitles.Connect(options.bridge_port, Utf8(options.token));
  std::vector<std::string> messages;
  if (!xr.CreateSession(gl)) return kExitGraphics;
  EnvironmentRenderer environment;
  if (environment.Init() && options.projection != kEquirect360) {
    environment.Preload(options.environment);
  }

  VideoMode mode{options.projection, options.stereo};
  VrMenu graphics;
  const bool bar_ready = graphics.Init();
  PlaybackOverlay playback(options.playback);
  playback.detector = StereoDetector(options.detect_stereo);
  const auto cursor = CursorPixels();
  Placement screen{3.2f, 2.6f, 0.0f, false};
  bool started = false;
  bool auto_paused = false;  // paused because the headset lost focus
  int exit_code = kExitOk;
  const auto start = std::chrono::steady_clock::now();
  auto last_frame = start;
  while (true) {
    PumpMessages();
    if (g_ui.close_requested) {
      g_ui.close_requested = false;
      xr.RequestExit();
    }
    if (!xr.PollEvents()) break;
    video.PollEvents();
    if (video.state() == MpvVideo::State::kFailed && exit_code == kExitOk) {
      exit_code = kExitVideoFailed;
      xr.RequestExit();
    }
    // Headset taken off or the Meta menu opened: hold playback until back.
    const bool focused = xr.running() && xr.focused();
    if (started && !focused && !auto_paused && !video.Paused()) {
      auto_paused = true;
      video.SetPaused(true);
    } else if (auto_paused && focused) {
      auto_paused = false;
      video.SetPaused(false);
    }
    if (!xr.running()) {
      Sleep(10);
      continue;
    }
    if (xr.focused() && !started) {
      // Only now is the picture really in the headset (the runtime may hold
      // the session back, e.g. for an app from an unknown source).
      started = true;
      video.SetPaused(false);
      SetStatus(options.text_playing.empty()
                    ? L"Playing in the headset. A/X: play or pause, stick: "
                      L"seek, B: back, Y: exit."
                    : options.text_playing);
    }
    const auto now = std::chrono::steady_clock::now();
    const float seconds = std::min(std::chrono::duration<float>(now - last_frame).count(), 0.1f);
    last_frame = now;
    if (!xr.BeginFrame()) continue;
    XrInput input = xr.ReadInput();
    input.toggle_play |= g_ui.toggle_play;
    input.cycle_stereo |= g_ui.cycle_stereo;
    if (input.seek == 0) input.seek = g_ui.seek;
    g_ui.toggle_play = g_ui.cycle_stereo = false;
    g_ui.seek = 0;
    if (input.exit || (input.back && !playback.BackPage(now))) xr.RequestExit();
    if (input.menu) xr.Recenter();
    AdjustScreen(input, seconds, &screen);

    playback.Handle(xr, video, mode, input, bar_ready, false, now);
    if (subtitles.connected()) {
      messages.clear();
      subtitles.Receive(&messages);
      for (const auto& line : messages) {
        const auto fields = SplitFields(line);
        if (fields[0] == "caption") playback.CaptionMessage(fields);
        if (fields[0] == "mode") playback.ApplyMode(fields, mode);
      }
      playback.SendClock(subtitles, video, mode, now);
    }
    const bool changed = xr.UpdateVideo(video, mode);
    if (changed) playback.detector.Inspect(gl.gl(), video, mode);
    const Placement shown = Staged(screen, options.environment, VideoAspect(video, mode));
    xr.AddVideo(video, changed, mode, shown);
    if (bar_ready) playback.Draw(xr, video, mode, cursor);
    if (mode.projection == kEquirect360) {
      environment.Update(kEnvNone);
    } else {
      xr.AddEnvironment(environment,
                        SceneFor(options.environment, shown, xr.video_screen_height(), 1.0f,
                                 std::chrono::duration<float>(now - start).count()));
    }
    xr.EndFrame();
  }
  Log("session ended, exit code %d", exit_code);
  return exit_code;
}

// The OpenXR loader is delay-loaded by the app exe; check it is there before
// the first OpenXR call would fail inside the delay-load helper.
bool LoaderPresent() {
  wchar_t path[MAX_PATH];
  const DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
  std::wstring dir(path, size);
  dir = dir.substr(0, dir.find_last_of(L"\\/") + 1);
  return LoadLibraryW((dir + L"openxr_loader.dll").c_str()) != nullptr;
}

}  // namespace

std::optional<int> TryRunVrMode(HINSTANCE instance, bool* open_app_in_vr) {
  int argc = 0;
  wchar_t** argv = CommandLineToArgvW(GetCommandLineW(), &argc);
  if (argv == nullptr) return std::nullopt;
  if (argc < 2 || std::wstring(argv[1]) != L"--vr") {
    LocalFree(argv);
    return std::nullopt;
  }
  // argv[1] ("--vr") takes the place of the program name for the parser.
  Options options;
  const bool valid = ParseOptions(argc - 1, argv + 1, &options);
  LocalFree(argv);
  // Link keeps the command line of an app that once ran and starts it again
  // from its app list, with arguments that are stale by then (an old video,
  // a closed window or bridge). Only the app's own starts run as given.
  // Checked before the log opens: this process goes on as the app.
  if (options.probe_seconds == 0 && options.probe_scene < 0 && !options.probe_menu &&
      GetEnvironmentVariableW(kStartedByAppVariable, nullptr, 0) == 0) {
    *open_app_in_vr = true;
    return std::nullopt;
  }
  if (options.log_path.empty()) {
    wchar_t temp[MAX_PATH];
    const DWORD size = GetTempPathW(MAX_PATH, temp);
    options.log_path = std::wstring(temp, size) + L"cb_file_hub_vr.log";
  }
  OpenLog(options.log_path);
  if (!valid) {
    Log("invalid arguments");
    return kExitBadArguments;
  }
  Log("VR mode: projection %d, stereo %d, position %lld ms", options.projection,
      options.stereo, options.position_ms);
  if (options.probe_seconds == 0 && options.probe_scene < 0 && !options.probe_menu &&
      !LoaderPresent()) {
    Log("openxr_loader.dll is missing");
    return kExitNoRuntime;
  }
  const int code = Play(instance, options);
  Log("exit %d", code);
  return code;
}

}  // namespace cbvr
