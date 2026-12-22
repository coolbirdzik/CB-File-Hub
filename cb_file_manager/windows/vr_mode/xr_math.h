// Small vector helpers for placing screens and casting the controller ray.

#pragma once

#include <cmath>

#include "layout.h"

#define XR_USE_PLATFORM_WIN32
#define XR_USE_GRAPHICS_API_OPENGL
#include <openxr/openxr.h>

namespace cbvr {

// v rotated by q.
inline XrVector3f Rotate(const XrQuaternionf& q, const XrVector3f& v) {
  // v + 2 * cross(q.xyz, cross(q.xyz, v) + q.w * v)
  const XrVector3f u{q.x, q.y, q.z};
  const XrVector3f t{u.y * v.z - u.z * v.y + q.w * v.x, u.z * v.x - u.x * v.z + q.w * v.y,
                     u.x * v.y - u.y * v.x + q.w * v.z};
  return XrVector3f{v.x + 2.0f * (u.y * t.z - u.z * t.y), v.y + 2.0f * (u.z * t.x - u.x * t.z),
                    v.z + 2.0f * (u.x * t.y - u.y * t.x)};
}

inline XrQuaternionf Conjugate(const XrQuaternionf& q) { return {-q.x, -q.y, -q.z, q.w}; }

// a then b applied to a vector: Rotate(Multiply(a, b), v) == Rotate(a, Rotate(b, v)).
inline XrQuaternionf Multiply(const XrQuaternionf& a, const XrQuaternionf& b) {
  return {a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
          a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
          a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
          a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z};
}

// A flat panel [distance] metres ahead of [head] along its heading (the turn
// about the vertical axis only) and [drop] metres below its eyes, turned to
// face them: where the floating menu opens.
inline XrPosef PoseInFrontOf(const XrPosef& head, float distance, float drop) {
  const XrVector3f right = Rotate(head.orientation, XrVector3f{1.0f, 0.0f, 0.0f});
  const float yaw = std::atan2(-right.z, right.x);
  const XrQuaternionf turn{0.0f, std::sin(yaw / 2.0f), 0.0f, std::cos(yaw / 2.0f)};
  const float tilt = std::atan2(-drop, distance);
  const XrQuaternionf pitch{std::sin(tilt / 2.0f), 0.0f, 0.0f, std::cos(tilt / 2.0f)};
  const XrVector3f offset = Rotate(turn, XrVector3f{0.0f, -drop, -distance});
  XrPosef pose{};
  pose.orientation = Multiply(turn, pitch);
  pose.position = {head.position.x + offset.x, head.position.y + offset.y,
                   head.position.z + offset.z};
  return pose;
}

// Face the centre of the eyes without rolling the text. Keep the world
// anchor fixed when looking around. +Z is the front of an OpenXR quad.
inline void FaceEyes(XrPosef& pose, const XrVector3f& eyes) {
  const float x = eyes.x - pose.position.x;
  const float y = eyes.y - pose.position.y;
  const float z = eyes.z - pose.position.z;
  const float horizontal = std::hypot(x, z);
  if (horizontal < 1e-5f && std::abs(y) < 1e-5f) return;
  const auto right = Rotate(pose.orientation, {1, 0, 0});
  const float yaw = (horizontal < 1e-5f ? std::atan2(-right.z, right.x) : std::atan2(x, z)) * 0.5f;
  const float pitch = -std::atan2(y, horizontal) * 0.5f;
  pose.orientation = Multiply({0, std::sin(yaw), 0, std::cos(yaw)},
                              {std::sin(pitch), 0, 0, std::cos(pitch)});
}

// Store the grab point in panel coordinates. A world-space offset would
// slide the handle away from the controller as the panel turns.
struct OverlayGrab {
  bool active = false;
  float reach = 0;
  XrVector3f local{};

  void Begin(const XrPosef& pose, const XrVector3f& origin, const XrVector3f& point) {
    reach = std::hypot(point.x - origin.x, point.y - origin.y, point.z - origin.z);
    local = Rotate(Conjugate(pose.orientation),
                   {point.x - pose.position.x, point.y - pose.position.y, point.z - pose.position.z});
    active = true;
  }

  void Update(XrPosef& pose, const XrVector3f& eyes, const XrVector3f& origin,
              const XrVector3f& direction, bool held) {
    active = active && held;
    if (active) {
      const XrVector3f target{origin.x + direction.x * reach, origin.y + direction.y * reach,
                              origin.z + direction.z * reach};
      // Each correction aligns the newly rotated grab point with the ray.
      for (int i = 0; i < 5; ++i) {
        const auto offset = Rotate(pose.orientation, local);
        pose.position = {target.x - offset.x, target.y - offset.y, target.z - offset.z};
        FaceEyes(pose, eyes);
      }
    } else {
      FaceEyes(pose, eyes);
    }
  }
};

// The compositor uses view coordinates when following. Keep the matching
// world pose for the controller ray and for pinning without a jump.
struct CaptionAnchor {
  XrPosef pose{};
  XrPosef view = PoseInFrontOf({{0, 0, 0, 1}, {}}, 1.55f, 0.21f);
  OverlayGrab grab;
  bool placed = false;
  bool follow = true;

  bool ViewLocked() const { return follow && !grab.active; }
  const XrPosef& LayerPose() const { return ViewLocked() ? view : pose; }

  void Update(const XrPosef& head, const XrVector3f& origin, const XrVector3f& direction,
              bool held) {
    if (!placed || ViewLocked()) {
      const auto offset = Rotate(head.orientation, view.position);
      pose = {Multiply(head.orientation, view.orientation),
              {head.position.x + offset.x, head.position.y + offset.y, head.position.z + offset.z}};
      placed = true;
    }
    if (ViewLocked()) return;
    grab.Update(pose, head.position, origin, direction, held);
    if (follow) {
      // Dragging edits the offset within the view. Release resumes following.
      view.position = Rotate(Conjugate(head.orientation),
                             {pose.position.x - head.position.x, pose.position.y - head.position.y,
                              pose.position.z - head.position.z});
      FaceEyes(view, {});
    }
  }
};

// Where a ray hits a flat [width] x [height] panel at [pose] (a quad layer's
// pose: the centre, facing +Z): pixels of a [pixels_w] x [pixels_h] image
// from the top-left corner, and the distance along the ray. False on a miss.
inline bool HitQuad(const XrPosef& pose, float width, float height, int pixels_w, int pixels_h,
                    const XrVector3f& origin, const XrVector3f& direction, double* x, double* y,
                    float* distance) {
  const XrQuaternionf inverse = Conjugate(pose.orientation);
  const XrVector3f o = Rotate(inverse, {origin.x - pose.position.x, origin.y - pose.position.y,
                                        origin.z - pose.position.z});
  const XrVector3f d = Rotate(inverse, direction);
  if (d.z > -1e-4f || o.z <= 0.0f) return false;
  const float t = -o.z / d.z;
  const double u = (o.x + t * d.x) / width + 0.5;
  const double v = 0.5 - (o.y + t * d.y) / height;
  if (u < 0.0 || u > 1.0 || v < 0.0 || v > 1.0) return false;
  *x = u * pixels_w;
  *y = v * pixels_h;
  *distance = t;
  return true;
}

// A flat screen [placement.distance] ahead. Above or below eye level it turns
// about X towards the eyes when near, and hangs upright when far
// (ScreenTiltShare, layout.h).
inline XrPosef FlatScreenPose(const Placement& placement) {
  XrPosef pose{};
  const float angle = std::atan2(placement.height, placement.distance) *
                      ScreenTiltShare(placement.distance);
  pose.orientation = {std::sin(angle / 2.0f), 0.0f, 0.0f, std::cos(angle / 2.0f)};
  pose.position = {0.0f, placement.height, -placement.distance};
  return pose;
}

// The axis of a curved screen: a cylinder around the viewer, its radius the
// distance.
inline XrPosef CurvedScreenPose(const Placement& placement) {
  XrPosef pose{};
  pose.orientation.w = 1.0f;
  pose.position = {0.0f, placement.height, 0.0f};
  return pose;
}

// Where a ray meets the surface a screen lies on (its plane, or its
// cylinder when curved), in metres from the screen's centre: x to the right
// (along the arc when curved), y up. Also outside the screen itself; false
// when the ray never meets the surface ahead.
inline bool ScreenPoint(const Placement& placement, bool curved, const XrVector3f& origin,
                        const XrVector3f& direction, float* x, float* y, float* distance,
                        const XrPosef* floating = nullptr) {
  const XrPosef pose = floating ? *floating :
                       curved ? CurvedScreenPose(placement) : FlatScreenPose(placement);
  const XrQuaternionf inverse = Conjugate(pose.orientation);
  const XrVector3f o = Rotate(inverse, {origin.x - pose.position.x, origin.y - pose.position.y,
                                        origin.z - pose.position.z});
  const XrVector3f d = Rotate(inverse, direction);
  if (!curved) {
    if (d.z > -1e-4f || o.z <= 0.0f) return false;
    const float t = -o.z / d.z;
    *x = o.x + t * d.x;
    *y = o.y + t * d.y;
    *distance = t;
    return true;
  }
  const float radius = placement.distance;
  const float a = d.x * d.x + d.z * d.z;
  const float b = 2.0f * (o.x * d.x + o.z * d.z);
  const float c = o.x * o.x + o.z * o.z - radius * radius;
  const float disc = b * b - 4.0f * a * c;
  if (a < 1e-8f || disc < 0.0f) return false;
  const float t = (-b + std::sqrt(disc)) / (2.0f * a);  // the far side: we are inside
  if (t <= 0.0f) return false;
  const float px = o.x + t * d.x;
  const float pz = o.z + t * d.z;
  *x = std::atan2(px, -pz) * radius;
  *y = o.y + t * d.y;
  *distance = t;
  return true;
}

// Where a ray hits a screen [width] x [height] metres: u and v from the
// top-left corner (0..1), distance along the ray. False on a miss.
inline bool HitScreen(const Placement& placement, bool curved, float width, float height,
                      const XrVector3f& origin, const XrVector3f& direction, double* u,
                      double* v, float* distance) {
  float x = 0;
  float y = 0;
  if (!ScreenPoint(placement, curved, origin, direction, &x, &y, distance)) return false;
  *u = x / width + 0.5;
  *v = 0.5 - y / height;
  return *u >= 0.0 && *u <= 1.0 && *v >= 0.0 && *v <= 1.0;
}

}  // namespace cbvr
