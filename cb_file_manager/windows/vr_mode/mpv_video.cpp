#include "mpv_video.h"

#include <cctype>
#include <cstdio>
#include <string>

namespace cbvr {
namespace {

template <typename T>
bool Bind(HMODULE module, const char* name, T* out) {
  *out = reinterpret_cast<T>(GetProcAddress(module, name));
  if (*out == nullptr) Log("libmpv lacks %s", name);
  return *out != nullptr;
}

std::wstring ExeDirectory() {
  wchar_t path[MAX_PATH];
  const DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
  std::wstring dir(path, size);
  const size_t slash = dir.find_last_of(L"\\/");
  return slash == std::wstring::npos ? L"." : dir.substr(0, slash);
}

}  // namespace
}  // namespace cbvr

bool mpv::Api::Load() {
  using cbvr::Bind;
  using cbvr::Log;
  using cbvr::ExeDirectory;
  const std::wstring path = ExeDirectory() + L"\\libmpv-2.dll";
  HMODULE module = LoadLibraryW(path.c_str());
  if (module == nullptr) {
    Log("LoadLibrary(libmpv-2.dll) failed: %lu", GetLastError());
    return false;
  }
  return Bind(module, "mpv_create", &create) &&
         Bind(module, "mpv_initialize", &initialize) &&
         Bind(module, "mpv_terminate_destroy", &terminate_destroy) &&
         Bind(module, "mpv_set_option_string", &set_option_string) &&
         Bind(module, "mpv_set_property_string", &set_property_string) &&
         Bind(module, "mpv_get_property", &get_property) &&
         Bind(module, "mpv_command", &command) &&
         Bind(module, "mpv_wait_event", &wait_event) &&
         Bind(module, "mpv_error_string", &error_string) &&
         Bind(module, "mpv_free", &free) &&
         Bind(module, "mpv_render_context_create", &render_context_create) &&
         Bind(module, "mpv_render_context_update", &render_context_update) &&
         Bind(module, "mpv_render_context_render", &render_context_render) &&
         Bind(module, "mpv_render_context_free", &render_context_free);
}

namespace cbvr {

MpvVideo::~MpvVideo() { Close(); }

void MpvVideo::UseAudioDevice(const std::wstring& endpoint_id) {
  if (endpoint_id.empty()) return;
  // Only switch when libmpv lists the device: an unknown one means no sound.
  // The runtime gives a full endpoint id, "{0.0.0.00000000}.{guid}"; libmpv
  // names WASAPI devices "wasapi/{guid}".
  const size_t brace = endpoint_id.find_last_of(L'{');
  const std::string wanted =
      "wasapi/" + Utf8(brace == std::wstring::npos ? endpoint_id
                                                   : endpoint_id.substr(brace));
  char* list = nullptr;
  if (api_.get_property(mpv_, "audio-device-list", mpv::kFormatString, &list) < 0 ||
      list == nullptr) {
    return;
  }
  // Device ids differ only in letter case between APIs; take libmpv's
  // spelling of the matching entry.
  auto lower = [](std::string text) {
    for (char& c : text) c = static_cast<char>(tolower(static_cast<unsigned char>(c)));
    return text;
  };
  const std::string all = list;
  api_.free(list);
  const size_t at = lower(all).find(lower(wanted));
  if (at != std::string::npos) {
    const std::string name = all.substr(at, wanted.size());
    api_.set_property_string(mpv_, "audio-device", name.c_str());
    Log("audio device (from the runtime): %s", name.c_str());
  } else {
    Log("runtime audio device %s not listed; using the default", wanted.c_str());
  }
}

bool MpvVideo::Open(const GlContext& gl, const Options& options,
                    const std::wstring& audio_device) {
  gl_ = &gl.gl();
  if (!api_.Load()) return false;
  mpv_ = api_.create();
  if (mpv_ == nullptr) return false;

  char start[32];
  snprintf(start, sizeof(start), "%.3f", options.position_ms / 1000.0);
  const char* settings[][2] = {
      {"vo", "libmpv"},
      // Copy-back decoding works with any GL context; zero-copy D3D11 into a
      // WGL context is not dependable through libmpv's OpenGL renderer.
      {"hwdec", "auto-copy"},
      {"keep-open", "yes"},
      {"pause", "yes"},  // until the headset session has focus
      {"start", start},
      {"input-default-bindings", "no"},
      {"terminal", "no"},
      // Render returns at once (see Update); keep A/V sync without the wait.
      {"video-timing-offset", "0"},
  };
  for (const auto& setting : settings) {
    const int error = api_.set_option_string(mpv_, setting[0], setting[1]);
    if (error < 0) Log("mpv option %s: %s", setting[0], api_.error_string(error));
  }
  if (api_.initialize(mpv_) < 0) {
    Log("mpv_initialize failed");
    return false;
  }
  UseAudioDevice(audio_device);

  mpv::OpenGlInitParams init{&GlContext::GetProcAddress, nullptr};
  mpv::RenderParam params[] = {
      {mpv::kRenderParamApiType, const_cast<char*>("opengl")},
      {mpv::kRenderParamOpenGlInitParams, &init},
      {mpv::kRenderParamInvalid, nullptr},
  };
  const int error = api_.render_context_create(&render_, mpv_, params);
  if (error < 0) {
    Log("mpv_render_context_create: %s", api_.error_string(error));
    render_ = nullptr;
    return false;
  }

  const std::string source = Utf8(options.source);
  const char* load[] = {"loadfile", source.c_str(), nullptr};
  if (api_.command(mpv_, load) < 0) return false;
  Log("loading %s at %s s", source.c_str(), start);
  return true;
}

void MpvVideo::Close() {
  if (render_ != nullptr) {
    api_.render_context_free(render_);
    render_ = nullptr;
  }
  if (mpv_ != nullptr) {
    api_.terminate_destroy(mpv_);
    mpv_ = nullptr;
  }
  if (fbo_ != 0) gl_->DeleteFramebuffers(1, &fbo_);
  if (texture_ != 0) glDeleteTextures(1, &texture_);
  fbo_ = 0;
  texture_ = 0;
}

void MpvVideo::PollEvents() {
  if (mpv_ == nullptr) return;
  for (;;) {
    mpv::Event* event = api_.wait_event(mpv_, 0);
    if (event == nullptr || event->event_id == mpv::kEventNone) return;
    switch (event->event_id) {
      case mpv::kEventVideoReconfig:
        Resize();
        break;
      case mpv::kEventFileLoaded:
        Log("file loaded");
        break;
      case mpv::kEventEndFile: {
        const auto* end = static_cast<const mpv::EventEndFile*>(event->data);
        if (end != nullptr && end->reason == mpv::kEndError) {
          Log("playback failed: %s", api_.error_string(end->error));
          state_ = State::kFailed;
        }
        break;
      }
      case mpv::kEventShutdown:
        state_ = State::kFailed;
        return;
      default:
        break;
    }
  }
}

void MpvVideo::Resize() {
  int64_t width = 0;
  int64_t height = 0;
  if (api_.get_property(mpv_, "dwidth", mpv::kFormatInt64, &width) < 0 ||
      api_.get_property(mpv_, "dheight", mpv::kFormatInt64, &height) < 0 ||
      width <= 0 || height <= 0) {
    return;
  }
  if (width == width_ && height == height_) return;
  width_ = static_cast<int>(width);
  height_ = static_cast<int>(height);
  Log("video %dx%d", width_, height_);

  if (texture_ == 0) glGenTextures(1, &texture_);
  glBindTexture(GL_TEXTURE_2D, texture_);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexImage2D(GL_TEXTURE_2D, 0, CBGL_RGBA8, width_, height_, 0, GL_RGBA,
               GL_UNSIGNED_BYTE, nullptr);
  glBindTexture(GL_TEXTURE_2D, 0);
  if (fbo_ == 0) gl_->GenFramebuffers(1, &fbo_);
  gl_->BindFramebuffer(CBGL_FRAMEBUFFER, fbo_);
  gl_->FramebufferTexture2D(CBGL_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0,
                            GL_TEXTURE_2D, texture_, 0);
  if (gl_->CheckFramebufferStatus(CBGL_FRAMEBUFFER) !=
      CBGL_FRAMEBUFFER_COMPLETE) {
    Log("video framebuffer incomplete");
  }
  glClearColor(0, 0, 0, 1);
  glClear(GL_COLOR_BUFFER_BIT);
  gl_->BindFramebuffer(CBGL_FRAMEBUFFER, 0);
}

bool MpvVideo::Update() {
  if (render_ == nullptr) return false;
  if ((api_.render_context_update(render_) & mpv::kRenderUpdateFrame) == 0) {
    return false;
  }
  if (fbo_ == 0) Resize();
  if (fbo_ == 0) return false;
  mpv::OpenGlFbo target{static_cast<int>(fbo_), width_, height_, CBGL_RGBA8};
  // Flipped like a window back buffer: row 0 is the bottom of the picture,
  // the usual OpenGL texture orientation.
  int flip = 1;
  // Never stall the headset loop until the frame's display time.
  int block = 0;
  mpv::RenderParam params[] = {
      {mpv::kRenderParamOpenGlFbo, &target},
      {mpv::kRenderParamFlipY, &flip},
      {mpv::kRenderParamBlockForTargetTime, &block},
      {mpv::kRenderParamInvalid, nullptr},
  };
  api_.render_context_render(render_, params);
  if (state_ == State::kLoading) state_ = State::kPlaying;
  return true;
}

void MpvVideo::Command(const char* a, const char* b, const char* c) {
  if (mpv_ == nullptr) return;
  const char* args[] = {a, b, c, nullptr};
  api_.command(mpv_, args);
}

void MpvVideo::SetPaused(bool paused) {
  if (mpv_ != nullptr) api_.set_property_string(mpv_, "pause", paused ? "yes" : "no");
}

void MpvVideo::TogglePause() { Command("cycle", "pause"); }

void MpvVideo::SeekRelative(double seconds) {
  char amount[32];
  snprintf(amount, sizeof(amount), "%.1f", seconds);
  Command("seek", amount, "relative");
}

void MpvVideo::SeekAbsolute(double seconds) {
  char amount[32];
  snprintf(amount, sizeof(amount), "%.3f", seconds < 0 ? 0.0 : seconds);
  Command("seek", amount, "absolute");
}

double MpvVideo::Position() const {
  double value = 0;
  if (mpv_ == nullptr || api_.get_property(mpv_, "time-pos", mpv::kFormatDouble, &value) < 0) {
    return 0;
  }
  return value;
}

double MpvVideo::Duration() const {
  double value = 0;
  if (mpv_ == nullptr || api_.get_property(mpv_, "duration", mpv::kFormatDouble, &value) < 0) {
    return 0;
  }
  return value;
}

bool MpvVideo::Paused() const {
  int value = 0;
  if (mpv_ == nullptr || api_.get_property(mpv_, "pause", mpv::kFormatFlag, &value) < 0) {
    return false;
  }
  return value != 0;
}

}  // namespace cbvr
