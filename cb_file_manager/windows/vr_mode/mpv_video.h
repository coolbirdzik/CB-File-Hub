// Decodes the video with libmpv and renders each new frame into an OpenGL
// texture bounded by the headset's per-eye image limits.

#pragma once

#include "common.h"
#include "gl_context.h"
#include "mpv_api.h"
#include <vector>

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
  bool Update(int max_width = 0, int max_height = 0);

  void SetPaused(bool paused);
  void TogglePause();
  void SeekRelative(double seconds);
  void SeekAbsolute(double seconds);
  void AdjustVolume(int delta);
  void SetOption(const char* name, const std::string& value);
  void NextAudio();
  void NextSubtitle();
  void Snapshot();
  const std::wstring& Caption() const { return caption_; }
  std::wstring SubtitleLabel() const;
  std::wstring AudioLabel() const;
  int AudioOrdinal() const { return audio_index_; }
  bool HasSubtitle() const { return subtitle_index_ >= 0; }

  // Playback position and length in seconds (0 when unknown), and pause.
  double Position() const { return position_; }
  double Duration() const { return duration_; }
  bool Paused() const { return paused_; }
  int Volume() const { return volume_; }

  State state() const { return state_; }
  GLuint framebuffer() const { return fbo_; }
  int width() const { return width_; }
  int height() const { return height_; }

 private:
  void Command(const char* a, const char* b = nullptr, const char* c = nullptr);
  void UseAudioDevice(const std::wstring& endpoint_id);
  void Resize();
  void AllocateTarget();
  void ReadTracks();
  std::string Property(const std::string& name) const;

  struct Track {
    std::string id;
    std::wstring label;
  };
  std::vector<Track> audio_;
  std::vector<Track> subtitles_;
  int audio_index_ = 0;
  int subtitle_index_ = -1;
  std::wstring caption_;

  const GlFunctions* gl_ = nullptr;
  mpv::Api api_{};
  mpv::Handle* mpv_ = nullptr;
  mpv::RenderContext* render_ = nullptr;
  State state_ = State::kLoading;
  double position_ = 0;
  double duration_ = 0;
  bool paused_ = true;
  int volume_ = 100;
  int source_width_ = 0;
  int source_height_ = 0;

  GLuint texture_ = 0;
  GLuint fbo_ = 0;
  int width_ = 0;
  int height_ = 0;
};

}  // namespace cbvr
