// Compile with /I<OpenXR SDK>/include. No runtime or headset required.
#include <cassert>
#include <cmath>

#include "../../vr_mode/xr_math.h"

using namespace cbvr;

static void NearVector(XrVector3f a, XrVector3f b, float tolerance = 1e-5f) {
  assert(std::hypot(a.x - b.x, a.y - b.y, a.z - b.z) < tolerance);
}

static void CheckFacing(XrPosef pose, XrVector3f eyes) {
  const float x = pose.position.x - eyes.x;
  const float y = pose.position.y - eyes.y;
  const float z = pose.position.z - eyes.z;
  const float length = std::hypot(x, y, z);
  XrVector3f ray{x / length, y / length, z / length};
  NearVector(Rotate(pose.orientation, {0, 0, 1}), {-ray.x, -ray.y, -ray.z});
  assert(std::abs(Rotate(pose.orientation, {1, 0, 0}).y) < 1e-5f);
  double px = 0, py = 0;
  float distance = 0, mx = 0, my = 0;
  assert(HitQuad(pose, 1, 0.5f, 1024, 512, eyes, ray, &px, &py, &distance));
  assert(std::abs(px - 512) < 0.002 && std::abs(py - 256) < 0.002);
  assert(ScreenPoint({}, false, eyes, ray, &mx, &my, &distance, &pose));
  assert(std::abs(mx) < 1e-5f && std::abs(my) < 1e-5f);
}

int main() {
  XrPosef head{};
  head.orientation.w = 1;
  head.position = {0.05f, 1.65f, 0.15f};
  CaptionAnchor caption;
  caption.Update(head, head.position, {0, 0, -1}, false);
  const auto initial = caption.pose.position;
  assert(caption.ViewLocked());
  NearVector(caption.LayerPose().position, {0, -0.21f, -1.55f});
  // A quarter-turn up moves the world hit target but not the view layer.
  const float half = std::sqrt(0.5f);
  XrPosef looking_up{{half, 0, 0, half}, {1, 2, 3}};
  caption.Update(looking_up, {}, {}, false);
  NearVector(caption.pose.position, {1, 3.55f, 2.79f});
  NearVector(caption.LayerPose().position, {0, -0.21f, -1.55f});
  caption.Update(head, {}, {}, false);
  caption.grab.Begin(caption.pose, head.position, initial);
  caption.Update(head, head.position, {0.6f, 0, -0.8f}, true);
  assert(!caption.ViewLocked());
  const auto dragged = caption.pose.position;
  caption.Update(head, {}, {}, false);
  assert(caption.ViewLocked());
  NearVector(caption.pose.position, dragged);
  auto turn = head;
  turn.orientation = {0, 1, 0, 0};
  caption.Update(turn, {}, {}, false);
  NearVector(caption.pose.position, {2 * head.position.x - dragged.x, dragged.y,
                                     2 * head.position.z - dragged.z});
  caption = {};
  caption.Update(head, {}, {}, false);
  caption.follow = false;
  assert(!caption.ViewLocked());
  // Looking elsewhere must not move the caption to the new forward axis.
  head.orientation = {0, 1, 0, 0};
  caption.Update(head, head.position, {0, 0, 1}, false);
  NearVector(caption.pose.position, initial);
  caption.grab.Begin(caption.pose, head.position, initial);
  caption.Update(head, head.position, {1, 0, 0}, true);
  const auto moved = caption.pose.position;
  assert(moved.x > initial.x + 1);
  head.orientation = {0, 0, 0, 1};
  caption.Update(head, head.position, {0, 0, -1}, false);
  assert(!caption.grab.active);
  NearVector(caption.pose.position, moved);
  CheckFacing(caption.pose, head.position);
  caption.follow = true;
  caption.Update(head, {}, {}, false);
  NearVector(caption.pose.position, initial);
  caption = {};
  caption.Update(head, head.position, {0, 0, -1}, false);
  NearVector(caption.pose.position, initial);
  auto pose = PoseInFrontOf(head, 1.05f, 0.36f);
  CheckFacing(pose, head.position);
  OverlayGrab grab;
  XrVector3f offset = Rotate(pose.orientation, {0.1f, -0.11f, 0});
  grab.Begin(pose, head.position, {pose.position.x + offset.x, pose.position.y + offset.y,
                                  pose.position.z + offset.z});
  // Drag to both sides and then behind the initial forward direction.
  for (int step = -18; step <= 18; ++step) {
    const float angle = step * 3.14159265f / 18;
    const XrVector3f ray{std::sin(angle), 0, -std::cos(angle)};
    grab.Update(pose, head.position, head.position, ray, true);
    CheckFacing(pose, head.position);
    offset = Rotate(pose.orientation, grab.local);
    NearVector({pose.position.x + offset.x, pose.position.y + offset.y, pose.position.z + offset.z},
               {head.position.x + ray.x * grab.reach, head.position.y,
                head.position.z + ray.z * grab.reach}, 0.001f);
  }
  const auto anchor = pose.position;
  for (XrVector3f eyes : {XrVector3f{-0.4f, 1, 0}, XrVector3f{0.4f, 2, -1},
                          XrVector3f{anchor.x, anchor.y + 1, anchor.z}}) {
    grab.Update(pose, eyes, {}, {}, false);
    assert(!grab.active);
    NearVector(pose.position, anchor);
    CheckFacing(pose, eyes);
  }
  FaceEyes(pose, pose.position);
  assert(std::isfinite(pose.orientation.w));
}
