#include "mpv_video.h"

#include <algorithm>
#include <cctype>
#include <cstring>
#include <shlobj.h>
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
         Bind(module, "mpv_observe_property", &observe_property) &&
         Bind(module, "mpv_command", &command) &&
         Bind(module, "mpv_command_async", &command_async) &&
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
  const auto* vendor = reinterpret_cast<const char*>(glGetString(GL_VENDOR));
  const char* settings[][2] = {
      {"vo", "libmpv"},
      // Prefer CUDA/GL interop to copying 8K frames through system memory.
      {"hwdec", vendor && std::strstr(vendor, "NVIDIA") ? "nvdec,auto-copy" : "auto-copy"},
      {"keep-open", "yes"},
      {"pause", "yes"},  // until the headset session has focus
      {"start", start},
      {"input-default-bindings", "no"},
      // A burnt-in subtitle would be cut in two by SBS or warped on a sphere.
      {"sub-visibility", "no"},
      {"sub-auto", "exact"},
      {"osd-level", "0"},
      {"terminal", "no"},
      // Render returns at once (see Update); keep A/V sync without the wait.
      {"video-timing-offset", "0"},
  };
  for (const auto& setting : settings) {
    const int error = api_.set_option_string(mpv_, setting[0], setting[1]);
    if (error < 0) Log("mpv option %s: %s", setting[0], api_.error_string(error));
  }
  // Configure before opening the file so a muted handoff stays silent.
  const auto& state = options.playback;
  volume_ = state.muted ? 0 : state.volume;
  auto set = [&](const char* key, const std::string& value) {
    const int result = api_.set_option_string(mpv_, key, value.c_str());
    if (result < 0) Log("mpv option %s: %s", key, api_.error_string(result));
  };
  set("volume", std::to_string(volume_));
  if (state.speed != 100) set("speed", std::to_string(state.speed / 100.0));
  if (state.loop) set("loop-file", "inf");
  if (state.audio_id) set("aid", std::to_string(state.audio_id));
  const char* filters[] = {"brightness", "contrast", "saturation"};
  for (int i = 0; i < 3; ++i) {
    if (state.filters[i]) set(filters[i], std::to_string(state.filters[i]));
  }
  if (api_.initialize(mpv_) < 0) {
    Log("mpv_initialize failed");
    return false;
  }
  UseAudioDevice(audio_device);
  // No synchronous property reads from the headset loop for the HUD or remote.
  api_.observe_property(mpv_, 1, "time-pos", mpv::kFormatDouble);
  api_.observe_property(mpv_, 2, "duration", mpv::kFormatDouble);
  api_.observe_property(mpv_, 3, "pause", mpv::kFormatFlag);
  api_.observe_property(mpv_, 4, "hwdec-current", mpv::kFormatString);
  api_.observe_property(mpv_, 5, "sub-text", mpv::kFormatString);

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
      case mpv::kEventPropertyChange: {
        const auto* property = static_cast<const mpv::EventProperty*>(event->data);
        if (event->reply_userdata == 5) {
          const char* text = property && property->format == mpv::kFormatString && property->data
                                 ? *static_cast<char**>(property->data) : nullptr;
          caption_ = text ? Wide(text) : L"";
          break;
        }
        if (!property || !property->data) break;
        if (event->reply_userdata == 1 && property->format == mpv::kFormatDouble)
          position_ = *static_cast<double*>(property->data);
        if (event->reply_userdata == 2 && property->format == mpv::kFormatDouble)
          duration_ = *static_cast<double*>(property->data);
        if (event->reply_userdata == 3 && property->format == mpv::kFormatFlag)
          paused_ = *static_cast<int*>(property->data) != 0;
        if (event->reply_userdata == 4 && property->format == mpv::kFormatString)
          Log("video decoder: %s", *static_cast<char**>(property->data));
        break;
      }
      case mpv::kEventVideoReconfig:
        Resize();
        break;
      case mpv::kEventFileLoaded:
        ReadTracks();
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

std::string MpvVideo::Property(const std::string& name) const {
  char* value = nullptr;
  if (api_.get_property(mpv_, name.c_str(), mpv::kFormatString, &value) < 0 || !value)
    return {};
  std::string result(value);
  api_.free(value);
  return result;
}

void MpvVideo::ReadTracks() {
  audio_.clear();
  subtitles_.clear();
  audio_index_ = 0;
  subtitle_index_ = -1;
  const int count = atoi(Property("track-list/count").c_str());
  for (int i = 0; i < count; i++) {
    const auto path = "track-list/" + std::to_string(i) + "/";
    const auto type = Property(path + "type");
    if (type != "audio" && type != "sub") continue;
    const bool sub = type == "sub";
    if (sub) {
      const auto codec = Property(path + "codec");
      // Bitmap tracks have no sub-text representation.
      if (codec == "hdmv_pgs_subtitle" || codec == "dvd_subtitle" || codec == "dvb_subtitle")
        continue;
    }
    auto& tracks = sub ? subtitles_ : audio_;
    const auto id = Property(path + "id");
    auto label = Property(path + "lang");
    if (label.empty()) label = Property(path + "title");
    if (label.empty()) label = id;
    if (Property(path + "selected") == "yes")
      (sub ? subtitle_index_ : audio_index_) = static_cast<int>(tracks.size());
    tracks.push_back({id, Wide(label)});
  }
  if (!subtitles_.empty() && subtitle_index_ < 0) NextSubtitle();
  Log("tracks: %zu audio, %zu text subtitles, selected audio #%d", audio_.size(),
      subtitles_.size(), audio_index_ + 1);
}

void MpvVideo::NextAudio() {
  if (audio_.size() < 2) return;
  audio_index_ = (audio_index_ + 1) % static_cast<int>(audio_.size());
  SetOption("aid", audio_[audio_index_].id);
}

void MpvVideo::NextSubtitle() {
  caption_.clear();
  if (++subtitle_index_ >= static_cast<int>(subtitles_.size())) subtitle_index_ = -1;
  SetOption("sid", HasSubtitle() ? subtitles_[subtitle_index_].id : "no");
}

std::wstring MpvVideo::SubtitleLabel() const {
  return HasSubtitle() ? subtitles_[subtitle_index_].label : L"Off";
}

std::wstring MpvVideo::AudioLabel() const {
  return audio_.empty() ? L"-" : audio_[audio_index_].label;
}

void MpvVideo::SetOption(const char* name, const std::string& value) {
  Command("set", name, value.c_str());
}

void MpvVideo::Snapshot() {
  wchar_t pictures[MAX_PATH];
  if (SUCCEEDED(SHGetFolderPathW(nullptr, CSIDL_MYPICTURES, nullptr, 0, pictures))) {
    SetOption("screenshot-directory", Utf8(pictures));
    Command("screenshot", "video");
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
  source_width_ = static_cast<int>(width);
  source_height_ = static_cast<int>(height);
}

void MpvVideo::AllocateTarget() {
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

bool MpvVideo::Update(int max_width, int max_height) {
  if (render_ == nullptr) return false;
  const bool changed = (api_.render_context_update(render_) & mpv::kRenderUpdateFrame) != 0;
  if (changed && !source_width_) Resize();
  if (!source_width_ || (!changed && !fbo_)) return false;
  const double scale = max_width > 0 && max_height > 0
                           ? std::min({1.0, static_cast<double>(max_width) / source_width_,
                                       static_cast<double>(max_height) / source_height_})
                           : 1.0;
  const int width = std::max(1, static_cast<int>(source_width_ * scale));
  const int height = std::max(1, static_cast<int>(source_height_ * scale));
  if (width != width_ || height != height_) {
    width_ = width;
    height_ = height;
    Log("video %dx%d -> %dx%d", source_width_, source_height_, width_, height_);
    AllocateTarget();
  } else if (!changed) {
    return false;
  }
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
  if (api_.render_context_render(render_, params) < 0) return false;
  if (state_ == State::kLoading) state_ = State::kPlaying;
  return true;
}

void MpvVideo::Command(const char* a, const char* b, const char* c) {
  if (mpv_ == nullptr) return;
  const char* args[] = {a, b, c, nullptr};
  const int result = api_.command_async(mpv_, 0, args);
  if (result < 0) Log("mpv %s: %s", a, api_.error_string(result));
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

void MpvVideo::AdjustVolume(int delta) {
  const int next = std::clamp(volume_ + delta, 0, 100);
  if (next != volume_ && mpv_) {
    Command("set", "volume", std::to_string(next).c_str());
    volume_ = next;
  }
}

}  // namespace cbvr
