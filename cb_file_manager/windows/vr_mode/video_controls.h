#pragma once

#include <algorithm>
#include <chrono>
#include <cmath>
#include <optional>
#include <cstdint>
#include <vector>

#include "common.h"
#include "layout.h"

namespace cbvr {

// +/-1 seeks, +/-2 changes volume. A flick acts immediately, then repeats.
inline int StickAction(float x, float y, std::chrono::steady_clock::time_point now,
                       int* held, std::chrono::steady_clock::time_point* next) {
  if (std::max(std::abs(x), std::abs(y)) < 0.3f) *held = 0;
  const bool horizontal = std::abs(x) > std::abs(y);
  const float value = horizontal ? x : y;
  if (std::abs(value) < 0.65f) return 0;
  const int direction = (horizontal ? 1 : 2) * (value > 0 ? 1 : -1);
  if (*held && std::abs(*held) != std::abs(direction)) return 0;
  const bool repeat = *held == direction;
  if (repeat && now < *next) return 0;
  *held = direction;
  *next = now + std::chrono::milliseconds(repeat && !horizontal ? 130 : 400);
  return direction;
}

// Work back from the runtime's per-eye limit to the packed mpv frame.
// Equirect v1 pads VR180 with one more half-sphere of transparent pixels.
struct VideoBounds {
  int width;
  int height;
};

inline VideoBounds PackedBounds(int width, int height, const VideoMode& mode, bool sphere) {
  if (sphere && mode.projection == kEquirect180) width /= 2;
  return {width * (mode.stereo == kSideBySide ? 2 : 1),
          height * (mode.stereo == kTopBottom ? 2 : 1)};
}

enum class VideoAction {
  kNone, kBack, kPlay, kForward, kSeek, kProjection, kStereo, kMute, kMove, kAi,
  kSubtitles, kAudio, kSpeed, kLoop, kMore, kDelayLess, kDelayMore, kSize,
  kSleep, kFilters, kBrightness, kContrast, kSaturation, kReset, kSnapshot, kSettings,
  kCaptionMode,
};

struct VideoButton {
  VideoAction action;
  int left;
  int right;
};

// Keep the pointing targets and the artwork in the same pixel coordinates.
struct VideoBar {
  static constexpr int kWidth = 1024;
  static constexpr int kHeight = 320;
  static constexpr int kInset = 40;
  static constexpr int kTrack = kWidth - 2 * kInset;
  static constexpr VideoButton kButtons[] = {
      {VideoAction::kBack, 24, 116},         {VideoAction::kPlay, 124, 216},
      {VideoAction::kForward, 224, 316},     {VideoAction::kMute, 608, 744},
      {VideoAction::kProjection, 752, 868},  {VideoAction::kStereo, 876, 1000}};
  static constexpr VideoAction kRows[][5] = {
      {VideoAction::kSubtitles, VideoAction::kAudio, VideoAction::kSpeed,
       VideoAction::kLoop, VideoAction::kMore},
      {VideoAction::kDelayLess, VideoAction::kDelayMore, VideoAction::kSize,
       VideoAction::kSleep, VideoAction::kFilters},
      {VideoAction::kBrightness, VideoAction::kContrast, VideoAction::kSaturation,
       VideoAction::kSnapshot, VideoAction::kReset}};
  static constexpr int kCell = 196;

  int position = 0;
  int duration = 0;
  int volume = 100;
  bool paused = false;
  int projection = kFlat;
  int stereo = kMono;
  int page = 0;
  std::wstring labels[5];
  std::wstring ai;
  std::wstring settings;
  bool follow_captions = true;
  VideoAction hover = VideoAction::kNone;

  // A hidden bar has no page in the foreground.
  static bool BackPage(bool visible, int& page) {
    if (!visible || page == 0) return false;
    --page;
    return true;
  }

  static VideoAction Hit(double x, double y, bool seekable, int page = 0) {
    if (x < 0 || x > kWidth || y < 0 || y > kHeight) return VideoAction::kNone;
    if (y >= 264) {
      if (x >= 26 && x <= 245) return VideoAction::kAi;
      if (x >= 256 && x <= 450) return VideoAction::kCaptionMode;
      if (x >= 779 && x <= 998) return VideoAction::kSettings;
      return x >= 468 && x <= 750 ? VideoAction::kMove : VideoAction::kNone;
    }
    if (y >= 180) {
      if (x < 22 || x >= 22 + 5 * kCell) return VideoAction::kNone;
      return kRows[page][static_cast<int>(x - 22) / kCell];
    }
    if (y >= 116) return seekable ? VideoAction::kSeek : VideoAction::kNone;
    for (const auto& button : kButtons) {
      if (x >= button.left && x <= button.right) return button.action;
    }
    return VideoAction::kNone;
  }

  static double Fraction(double x) {
    return std::clamp((x - kInset) / kTrack, 0.0, 1.0);
  }

  bool operator==(const VideoBar& b) const {
    return position == b.position && duration == b.duration && volume == b.volume &&
           paused == b.paused && projection == b.projection && stereo == b.stereo &&
           hover == b.hover && page == b.page && ai == b.ai && settings == b.settings &&
           follow_captions == b.follow_captions && std::equal(labels, labels + 5, b.labels);
  }
};

// Needs the menu's GDI+ lifetime. BGRA, premultiplied, top row first.
void DrawVideoBar(const VideoBar& bar, std::vector<uint32_t>* pixels);

// Like VideoPlayerOsd, show the offset for a burst of shortcut seeks.
// mpv can still report the old position while the last seek is landing.
struct SeekFeedback {
  using Clock = std::chrono::steady_clock;
  static constexpr int kWidth = 336;
  static constexpr int kHeight = 168;
  Clock::time_point until{};
  double origin = 0;
  double target = 0;
  double progress = -1;
  bool forward = true;

  bool Visible(Clock::time_point now) const { return now < until; }

  void Step(double delta, double position, double duration, Clock::time_point now) {
    if (!Visible(now)) origin = target = std::max(0.0, position);
    if (forward != (delta > 0)) origin = target;
    forward = delta > 0;
    target = std::max(0.0, target + delta);
    if (duration > 0) target = std::min(target, duration);
    progress = duration > 0 ? target / duration : -1;
    until = now + std::chrono::milliseconds(1200);
  }

  std::wstring Label() const {
    const auto seconds = std::llround(std::abs(target - origin));
    std::wstring label = forward ? L"+" : L"\u2212";
    if (seconds < 60) return label + std::to_wstring(seconds) + L"s";
    return label + std::to_wstring(seconds / 60) + (seconds % 60 < 10 ? L":0" : L":") +
           std::to_wstring(seconds % 60);
  }
};

void DrawSeekFeedback(const SeekFeedback& seek, std::vector<uint32_t>* pixels);

constexpr int kCaptionWidth = 1536;
constexpr int kCaptionHeight = 300;
void DrawCaption(const std::wstring& text, int size, std::vector<uint32_t>* pixels);

// While aiming, keep a local target and avoid flushing the decoder for
// every ray movement. Releasing off the bar uses the last point on it.
struct TimelineDrag {
  std::optional<double> target;

  std::optional<double> Update(bool start, bool held, bool hit, double x, double duration) {
    if (duration <= 0) target.reset();
    if (duration > 0 && hit && (start || target)) target = VideoBar::Fraction(x) * duration;
    if (held) return std::nullopt;
    auto released = target;
    target.reset();
    return released;
  }
};

}  // namespace cbvr
