// Decodes the video with libmpv and renders each new frame into an OpenGL
// texture the size of the displayed picture.

#pragma once

#include "common.h"
#include "gl_context.h"
#include "mpv_api.h"

namespace cbvr {

class MpvVideo {
 public:
  enum class State { kLoading, kPlaying, kFailed };

  ~MpvVideo();

  // Loads libmpv and starts loading the source, paused at the start position.
  // The GL context must be current. [audio_device] is a WASAPI endpoint id
  // (the headset's, from the runtime) or empty for the default device.
  bool Open(const GlContext& gl, const Options& options,
            const std::wstring& audio_device = std::wstring());
  void Close();

  // Drains libmpv events (file loaded, size changes, errors).
  void PollEvents();

  // Renders into the frame texture when libmpv has a new frame due. Returns
  // true when the texture changed.
  bool Update();

  void SetPaused(bool paused);
  void TogglePause();
  void SeekRelative(double seconds);
  void SeekAbsolute(double seconds);

  // Playback position and length in seconds (0 when unknown), and pause.
  double Position() const;
  double Duration() const;
  bool Paused() const;

  State state() const { return state_; }
  GLuint framebuffer() const { return fbo_; }
  int width() const { return width_; }
  int height() const { return height_; }

 private:
  void Command(const char* a, const char* b = nullptr, const char* c = nullptr);
  void UseAudioDevice(const std::wstring& endpoint_id);
  void Resize();

  const GlFunctions* gl_ = nullptr;
  mpv::Api api_{};
  mpv::Handle* mpv_ = nullptr;
  mpv::RenderContext* render_ = nullptr;
  State state_ = State::kLoading;

  GLuint texture_ = 0;
  GLuint fbo_ = 0;
  int width_ = 0;
  int height_ = 0;
};

}  // namespace cbvr
