// Screen placement, video mode and environment choices of VR mode. The app
// sets them over the bridge (bridge.h); the controller adjusts the screen too.

#pragma once

#include <algorithm>

namespace cbvr {

constexpr float kMinScreenWidth = 0.6f;
constexpr float kMaxScreenWidth = 14.0f;
constexpr float kMinScreenDistance = 0.6f;
constexpr float kMaxScreenDistance = 12.0f;
constexpr float kMaxScreenHeight = 3.0f;
// Resize handles of the app window's screen sit in a margin around it, this
// share of its width, and reach this share of its width along each edge from
// the corner.
constexpr float kHandleMargin = 0.05f;
constexpr float kHandleLength = 0.10f;
// The move bar sits centred in the margin under the screen, this share of its
// width.
constexpr float kMoveBarWidth = 0.22f;

// A flat screen above or below eye level turns about X to face the eyes only
// when it is near, like a raised monitor: fully up to kScreenTiltFull metres
// away, less and less up to kScreenUpright, and from there on it hangs
// upright like a TV on a wall. A big far screen turned to the eyes looks
// skewed against the surroundings' walls.
constexpr float kScreenTiltFull = 1.0f;
constexpr float kScreenUpright = 2.5f;

// How much of the turn to the eyes a flat screen [distance] away takes, 0..1.
inline float ScreenTiltShare(float distance) {
  return std::clamp((kScreenUpright - distance) / (kScreenUpright - kScreenTiltFull), 0.0f, 1.0f);
}

// Where a screen floats, in metres, in the LOCAL space: the eyes are at the
// origin when the session starts, looking down -Z.
struct Placement {
  float width = 2.0f;
  float distance = 1.5f;
  float height = 0.0f;  // centre above (+) or below (-) eye level
  bool curved = false;  // part of a cylinder around the viewer

  Placement Clamped() const {
    Placement out = *this;
    out.width = std::clamp(width, kMinScreenWidth, kMaxScreenWidth);
    out.distance = std::clamp(distance, kMinScreenDistance, kMaxScreenDistance);
    out.height = std::clamp(height, -kMaxScreenHeight, kMaxScreenHeight);
    return out;
  }
};

// How a decoded frame maps to the screen or sphere.
struct VideoMode {
  int projection = 0;      // Projection (common.h)
  int stereo = 0;          // Stereo (common.h)
  bool swap_eyes = false;  // right eye picture first
  float aspect = 0.0f;     // display aspect of one eye; 0 = from the file
  int stereo_size = 0;     // 0 = guess, 1 = half (squeezed), 2 = full

  bool operator==(const VideoMode& other) const {
    return projection == other.projection && stereo == other.stereo &&
           swap_eyes == other.swap_eyes && aspect == other.aspect &&
           stereo_size == other.stereo_size;
  }
  bool operator!=(const VideoMode& other) const { return !(*this == other); }
};

// Procedural surroundings, drawn behind the screens. Must match
// LinkVrEnvironment in lib/services/quest/link_vr_settings.dart.
// New scenes go at the end: the app and saved settings use these numbers.
enum Environment : int {
  kEnvNone = 0,    // pure black, nothing but the controller ray
  kEnvCinema = 1,  // a private theatre with one chair, lit by the screen
  kEnvSpace = 2,   // a nebula, a ringed planet, a glass platform
  kEnvSunset = 3,  // a calm lake and hills at dusk
  kEnvStudio = 4,  // a warm loft with a big window
  kEnvAurora = 5,  // northern lights over a snowy plain
  kEnvCity = 6,    // a night skyline from a high-rise lounge
  kEnvBeach = 7,   // a sunny beach and the sea
  kEnvLight = 8,   // a bright, plain white space
  kEnvPassthrough = 9,  // the real room, from the headset's cameras (passthrough.h)
  kEnvCount = 10,
};

// In the cinema a screen hangs where the theatre's own screen is: it is shown
// moved there and scaled by the same factor, so it covers the same part of the
// view; the saved placement does not change. The theatre is a picture rendered
// beforehand, so it cannot grow: a screen too big for the frame is shrunk to
// it. In step with SCREEN_* in scripts/vr_cinema/bake_cinema.py.
constexpr float kCinemaScreenDistance = 6.5f;
constexpr float kCinemaScreenHeight = 0.75f;  // the frame's centre above the eyes
constexpr float kCinemaFrameHeight = 5.96f;
constexpr float kCinemaMaxWidth = 10.2f;

// How much [Staged] scales [placement] (already clamped) in [environment].
inline float StageScale(const Placement& placement, int environment) {
  return environment == kEnvCinema ? kCinemaScreenDistance / placement.distance : 1.0f;
}

// Where [placement] is shown in [environment]: clamped, and in the cinema moved
// into the theatre's screen frame. [aspect]: the picture's width over height.
// Draw, hit-test and light the scene with this; keep and save the placement
// itself.
inline Placement Staged(const Placement& placement, int environment, float aspect) {
  Placement out = placement.Clamped();
  const float scale = StageScale(out, environment);
  out.width *= scale;
  out.distance *= scale;
  out.height *= scale;
  if (environment == kEnvCinema) {
    out.width = std::min({out.width, kCinemaMaxWidth, kCinemaFrameHeight * aspect});
    const float room = std::max((kCinemaFrameHeight - out.width / aspect) / 2.0f, 0.0f);
    out.height = std::clamp(out.height, kCinemaScreenHeight - room, kCinemaScreenHeight + room);
  }
  return out;
}

}  // namespace cbvr
