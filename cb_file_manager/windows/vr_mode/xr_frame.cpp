// Per-frame part of XrPlayer: frame timing, input, the surroundings and the
// video layers. The app window's panel is in xr_panel.cpp.

#include <algorithm>
#include <cmath>

#include "common.h"
#include "environment.h"
#include "mpv_video.h"
#include "video_controls.h"
#include "xr_math.h"
#include "xr_session.h"

namespace cbvr {

namespace {

// Sphere radius in metres. 0 means "infinite" by the spec; a large finite
// radius is used in case a runtime treats 0 differently (as on Quest).
constexpr float kEquirectRadius = 50.0f;
// Set if the headset shows the picture upside down: OpenXR's OpenGL images
// are expected bottom-up, like any OpenGL texture.
constexpr bool kFlipVertical = false;
constexpr float kStickDeadZone = 0.2f;

// Rectangle of one eye's picture in the video framebuffer, bottom-up.
struct Rect {
  int x0, y0, x1, y1;
};

Rect EyeSource(int stereo, int eye, int width, int height) {
  switch (stereo) {
    case kSideBySide:
      return eye == 0 ? Rect{0, 0, width / 2, height} : Rect{width / 2, 0, width, height};
    case kTopBottom:  // top half = left eye; the top is the high rows
      return eye == 0 ? Rect{0, height / 2, width, height} : Rect{0, 0, width, height / 2};
    default:
      return Rect{0, 0, width, height};
  }
}

// Aspect ratio of one eye's picture as it should be displayed. Full-width
// SBS (>= 3:1) and full-height TB (< 1:1) keep their per-eye proportions;
// anything else is "half" (squeezed) 3D, unless the mode says which.
float EyeAspect(const VideoMode& mode, float frame) {
  if (mode.aspect > 0.0f) return mode.aspect;
  if (mode.stereo == kMono) return frame;
  const bool full = mode.stereo_size == 2 ||
                    (mode.stereo_size == 0 && ((mode.stereo == kSideBySide && frame >= 3.0f) ||
                                               (mode.stereo == kTopBottom && frame < 1.0f)));
  if (!full) return frame;
  return mode.stereo == kSideBySide ? frame / 2.0f : frame * 2.0f;
}

float DeadZone(float value) { return std::fabs(value) < kStickDeadZone ? 0.0f : value; }

}  // namespace

float VideoAspect(const MpvVideo& video, const VideoMode& mode) {
  if (video.width() <= 0 || video.height() <= 0) return 16.0f / 9.0f;
  return EyeAspect(mode, static_cast<float>(video.width()) / video.height());
}

bool XrPlayer::BeginFrame() {
  layers_.clear();
  environment_layer_ = nullptr;
  passthrough_layer_ = nullptr;
  synced_ = false;
  views_valid_ = false;
  frame_begun_ = false;
  XrFrameWaitInfo wait{XR_TYPE_FRAME_WAIT_INFO};
  frame_ = XrFrameState{XR_TYPE_FRAME_STATE};
  if (XR_FAILED(xrWaitFrame(session_, &wait, &frame_))) return false;
  XrFrameBeginInfo begin{XR_TYPE_FRAME_BEGIN_INFO};
  if (XR_FAILED(xrBeginFrame(session_, &begin))) return false;
  frame_begun_ = true;
  // Before anything is located or layered in space_ this frame.
  if (recenter_requested_) {
    recenter_requested_ = false;
    ApplyRecenter();
  }

  if (focused()) {
    XrActiveActionSet active{action_set_, XR_NULL_PATH};
    XrActionsSyncInfo sync{XR_TYPE_ACTIONS_SYNC_INFO};
    sync.countActiveActionSets = 1;
    sync.activeActionSets = &active;
    synced_ = XR_SUCCEEDED(xrSyncActions(session_, &sync));
  }
  if (frame_.shouldRender) {
    XrViewLocateInfo locate{XR_TYPE_VIEW_LOCATE_INFO};
    locate.viewConfigurationType = XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO;
    locate.displayTime = frame_.predictedDisplayTime;
    locate.space = space_;
    XrViewState view_state{XR_TYPE_VIEW_STATE};
    views_[0] = XrView{XR_TYPE_VIEW};
    views_[1] = XrView{XR_TYPE_VIEW};
    uint32_t count = 0;
    views_valid_ = XR_SUCCEEDED(xrLocateViews(session_, &locate, &view_state, 2, &count, views_)) &&
                   count == 2 &&
                   (view_state.viewStateFlags & XR_VIEW_STATE_ORIENTATION_VALID_BIT) != 0;
  }
  if (!floor_known_) LocateFloor();
  return true;
}

void XrPlayer::LocateFloor() {
  if (floor_space_ == XR_NULL_HANDLE) return;
  XrSpaceLocation location{XR_TYPE_SPACE_LOCATION};
  if (XR_FAILED(xrLocateSpace(floor_space_, space_, frame_.predictedDisplayTime, &location)) ||
      (location.locationFlags & XR_SPACE_LOCATION_POSITION_VALID_BIT) == 0) {
    return;
  }
  floor_known_ = true;
  const float y = location.pose.position.y;
  // Seated or odd set-ups can put the floor at eye level; keep a sane value.
  if (y < -2.5f || y > -0.4f) {
    Log("floor at %.2f m: using -1.6", y);
    return;
  }
  floor_y_ = y;
  Log("floor at %.2f m", y);
}

void XrPlayer::ApplyRecenter() {
  if (view_space_ == XR_NULL_HANDLE || local_space_ == XR_NULL_HANDLE) return;
  XrSpaceLocation head{XR_TYPE_SPACE_LOCATION};
  const XrSpaceLocationFlags needed =
      XR_SPACE_LOCATION_POSITION_VALID_BIT | XR_SPACE_LOCATION_ORIENTATION_VALID_BIT;
  if (XR_FAILED(xrLocateSpace(view_space_, local_space_, frame_.predictedDisplayTime, &head)) ||
      (head.locationFlags & needed) != needed) {
    Log("recenter: head pose unknown");
    return;
  }
  // Heading from the head's right vector: unlike the forward vector it stays
  // horizontal when looking straight up or down. A turn by yaw about +Y takes
  // +X to (cos yaw, 0, -sin yaw).
  const XrVector3f right = Rotate(head.pose.orientation, XrVector3f{1.0f, 0.0f, 0.0f});
  const float yaw = std::atan2(-right.z, right.x);
  XrReferenceSpaceCreateInfo info{XR_TYPE_REFERENCE_SPACE_CREATE_INFO};
  info.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_LOCAL;
  info.poseInReferenceSpace.orientation = {0.0f, std::sin(yaw / 2.0f), 0.0f,
                                           std::cos(yaw / 2.0f)};
  info.poseInReferenceSpace.position = head.pose.position;
  XrSpace space = XR_NULL_HANDLE;
  if (XR_FAILED(xrCreateReferenceSpace(session_, &info, &space))) {
    Log("recenter: xrCreateReferenceSpace failed");
    return;
  }
  DropRecenter();
  space_ = space;
  floor_known_ = false;  // the floor is now relative to the new eye height
  Log("recentered: yaw %.0f deg, head at (%.2f, %.2f, %.2f)", yaw * 57.2958f,
      head.pose.position.x, head.pose.position.y, head.pose.position.z);
}

void XrPlayer::DropRecenter() {
  if (space_ != XR_NULL_HANDLE && space_ != local_space_) xrDestroySpace(space_);
  space_ = local_space_;
}

XrInput XrPlayer::ReadInput() {
  XrInput input;
  if (!synced_) {
    stick_direction_ = 0;
    return input;
  }
  input.toggle_play = Pressed(toggle_play_);
  input.back = Pressed(back_);
  input.exit = Pressed(exit_);
  input.menu = Pressed(recenter_);
  input.menu_held = Held(recenter_);
  input.cycle_stereo = Pressed(cycle_stereo_);

  bool held[2] = {false, false};
  bool pressed[2] = {false, false};
  bool grip[2] = {false, false};
  XrVector2f sticks[2] = {{0, 0}, {0, 0}};
  for (int hand = 0; hand < 2; hand++) {
    XrActionStateGetInfo info{XR_TYPE_ACTION_STATE_GET_INFO};
    info.subactionPath = hands_[hand];
    info.action = select_;
    XrActionStateBoolean state{XR_TYPE_ACTION_STATE_BOOLEAN};
    if (XR_SUCCEEDED(xrGetActionStateBoolean(session_, &info, &state)) && state.isActive) {
      held[hand] = state.currentState == XR_TRUE;
      pressed[hand] = held[hand] && state.changedSinceLastSync;
    }
    info.action = menu_;
    XrActionStateBoolean grip_state{XR_TYPE_ACTION_STATE_BOOLEAN};
    if (XR_SUCCEEDED(xrGetActionStateBoolean(session_, &info, &grip_state)) &&
        grip_state.isActive) {
      grip[hand] = grip_state.currentState == XR_TRUE;
      input.grip_pressed |= grip[hand] && grip_state.changedSinceLastSync;
    }
    info.action = stick_;
    XrActionStateVector2f stick{XR_TYPE_ACTION_STATE_VECTOR2F};
    if (XR_SUCCEEDED(xrGetActionStateVector2f(session_, &info, &stick)) && stick.isActive) {
      sticks[hand] = stick.currentState;
    }
  }
  // Pulling the other hand's trigger makes it the pointer.
  for (int hand = 0; hand < 2; hand++) {
    if (pressed[hand]) active_hand_ = hand;
  }
  const int other = 1 - active_hand_;
  input.trigger = held[active_hand_];
  input.trigger_pressed = pressed[active_hand_];
  input.grip = grip[active_hand_];
  input.scroll = DeadZone(sticks[active_hand_].y);
  input.resize = DeadZone(sticks[other].x);
  input.move = DeadZone(sticks[other].y);

  // Latch the dominant axis until the stick returns to centre, so a
  // diagonal volume adjustment cannot also seek.
  const auto stick = sticks[active_hand_];
  const auto now = std::chrono::steady_clock::now();
  const int action = StickAction(stick.x, stick.y, now, &stick_direction_, &next_repeat_);
  if (std::abs(action) == 1) input.seek = action;
  if (std::abs(action) == 2) input.volume = action / 2;

  XrVector3f origin;
  XrVector3f direction;
  if (LocateRay(active_hand_, frame_.predictedDisplayTime, &origin, &direction)) {
    input.has_ray = true;
    input.ray_origin[0] = origin.x;
    input.ray_origin[1] = origin.y;
    input.ray_origin[2] = origin.z;
    input.ray_direction[0] = direction.x;
    input.ray_direction[1] = direction.y;
    input.ray_direction[2] = direction.z;
  }
  return input;
}

void XrPlayer::AddEnvironment(EnvironmentRenderer& renderer, SceneInfo scene) {
  if (!frame_begun_ || !should_render()) return;
  // The real room, or black when the headset cannot show it.
  if (scene.environment == kEnvPassthrough) passthrough_layer_ = passthrough_.Show(session_);
  scene.passthrough = passthrough_layer_ != nullptr;
  if (!views_valid_ || !renderer.ready()) return;
  renderer.Update(scene.environment);
  // Opaque composition already clears to black. The camera layer likewise
  // needs no transparent projection over it when the controller ray is off.
  if (!scene.beam && (scene.environment == kEnvNone || scene.environment == kEnvPassthrough)) {
    return;
  }
  if (scene_[0].handle == XR_NULL_HANDLE) {
    XrViewConfigurationView config[2] = {{XR_TYPE_VIEW_CONFIGURATION_VIEW},
                                         {XR_TYPE_VIEW_CONFIGURATION_VIEW}};
    uint32_t count = 0;
    if (XR_FAILED(xrEnumerateViewConfigurationViews(instance_, system_,
                                                    XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO, 2,
                                                    &count, config)) ||
        count != 2) {
      return;
    }
    // Render the visible part of the panorama at the runtime's full eye size.
    scene_width_ = static_cast<int>(std::min(config[0].recommendedImageRectWidth, max_width_));
    scene_height_ = static_cast<int>(std::min(config[0].recommendedImageRectHeight, max_height_));
    for (EyeSwapchain& eye : scene_) {
      if (!CreateSwapchain(scene_width_, scene_height_, &eye)) return;
    }
    Log("surroundings %dx%d per eye", scene_width_, scene_height_);
  }
  scene.floor_y = floor_y_;
  for (int eye = 0; eye < 2; eye++) {
    EyeSwapchain& target = scene_[eye];
    XrSwapchainImageAcquireInfo acquire{XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};
    uint32_t index = 0;
    if (XR_FAILED(xrAcquireSwapchainImage(target.handle, &acquire, &index))) return;
    XrSwapchainImageWaitInfo wait{XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO};
    wait.timeout = XR_INFINITE_DURATION;
    const bool drawn = XR_SUCCEEDED(xrWaitSwapchainImage(target.handle, &wait));
    if (drawn) {
      LockImage(target);
      gl_->BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, draw_fbo_);
      gl_->FramebufferTexture2D(CBGL_DRAW_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                                target.images[index], 0);
      // The shader writes linear light; the sRGB image encodes it.
      if (srgb_) glEnable(CBGL_FRAMEBUFFER_SRGB);
      const XrView& view = views_[eye];
      const float orientation[4] = {view.pose.orientation.x, view.pose.orientation.y,
                                    view.pose.orientation.z, view.pose.orientation.w};
      const float position[3] = {view.pose.position.x, view.pose.position.y,
                                 view.pose.position.z};
      EyeView eye_view;
      EyeFromPose(orientation, position, view.fov.angleLeft, view.fov.angleRight,
                  view.fov.angleDown, view.fov.angleUp, &eye_view);
      renderer.Render(scene_width_, scene_height_, eye_view, scene, srgb_);
      glDisable(CBGL_FRAMEBUFFER_SRGB);
      gl_->BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, 0);
    }
    ReleaseImage(target, index, drawn);

    scene_views_[eye] = XrCompositionLayerProjectionView{XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW};
    scene_views_[eye].pose = views_[eye].pose;
    scene_views_[eye].fov = views_[eye].fov;
    scene_views_[eye].subImage.swapchain = target.handle;
    scene_views_[eye].subImage.imageRect = {{0, 0}, {scene_width_, scene_height_}};
  }
  scene_layer_ = XrCompositionLayerProjection{XR_TYPE_COMPOSITION_LAYER_PROJECTION};
  // Over the cameras' layer only the ray is drawn, premultiplied.
  if (scene.passthrough) {
    scene_layer_.layerFlags = XR_COMPOSITION_LAYER_BLEND_TEXTURE_SOURCE_ALPHA_BIT;
  }
  scene_layer_.space = space_;
  scene_layer_.viewCount = 2;
  scene_layer_.views = scene_views_;
  environment_layer_ = reinterpret_cast<const XrCompositionLayerBaseHeader*>(&scene_layer_);
}

void XrPlayer::EndFrame() {
  if (!frame_begun_) return;
  frame_begun_ = false;
  // The cameras are off while nothing shows them (another scene, 360 video).
  if (should_render() && passthrough_layer_ == nullptr) passthrough_.Hide();
  // BeginFrame clears the list while retaining its storage for reuse.
  if (environment_layer_ != nullptr) layers_.insert(layers_.begin(), environment_layer_);
  if (d3d11_ && has_image_layout_) {
    // D3D images are top-down and GL drew them bottom-up: every layer is
    // flipped by the compositor. The layers are this object's own members,
    // so setting their (const) next pointer is fine; none chains anything else.
    flip_.flags = XR_COMPOSITION_LAYER_IMAGE_LAYOUT_VERTICAL_FLIP_BIT_FB;
    for (const XrCompositionLayerBaseHeader* layer : layers_) {
      auto* header = const_cast<XrCompositionLayerBaseHeader*>(layer);
      if (header->next == nullptr) header->next = &flip_;
    }
  }
  // After the flip, which is for layers with images of ours.
  if (passthrough_layer_ != nullptr) layers_.insert(layers_.begin(), passthrough_layer_);
  XrFrameEndInfo end{XR_TYPE_FRAME_END_INFO};
  end.displayTime = frame_.predictedDisplayTime;
  end.environmentBlendMode = XR_ENVIRONMENT_BLEND_MODE_OPAQUE;
  end.layerCount = static_cast<uint32_t>(layers_.size());
  end.layers = layers_.data();
  const XrResult result = xrEndFrame(session_, &end);
  if (XR_FAILED(result)) Log("xrEndFrame: %d", static_cast<int>(result));
}

bool XrPlayer::EnsureSwapchains(int count, int width, int height) {
  if (static_cast<int>(eyes_.size()) == count && swap_width_ == width &&
      swap_height_ == height) {
    return false;
  }
  DestroySwapchains();
  for (int i = 0; i < count; i++) {
    EyeSwapchain eye;
    if (!CreateSwapchain(width, height, &eye)) {
      DestroySwapchains();
      return false;
    }
    eyes_.push_back(eye);
  }
  swap_width_ = width;
  swap_height_ = height;
  Log("layer images %d x %dx%d", count, width, height);
  return true;
}

void XrPlayer::DestroySwapchains() {
  for (auto& eye : eyes_) FreeSwapchain(&eye);
  eyes_.clear();
  swap_width_ = 0;
  swap_height_ = 0;
}

void XrPlayer::CopyEye(const MpvVideo& video, int eye, const VideoMode& mode) {
  EyeSwapchain& target = eyes_[static_cast<size_t>(eye)];
  XrSwapchainImageAcquireInfo acquire{XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};
  uint32_t index = 0;
  if (XR_FAILED(xrAcquireSwapchainImage(target.handle, &acquire, &index))) return;
  XrSwapchainImageWaitInfo wait{XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO};
  wait.timeout = XR_INFINITE_DURATION;
  const bool drawn = XR_SUCCEEDED(xrWaitSwapchainImage(target.handle, &wait));
  if (drawn) {
    LockImage(target);
    // The source is sRGB-encoded already: store it unchanged.
    glDisable(CBGL_FRAMEBUFFER_SRGB);
    gl_->BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, draw_fbo_);
    gl_->FramebufferTexture2D(CBGL_DRAW_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                              target.images[index], 0);
    glViewport(0, 0, swap_width_, swap_height_);
    Rect dst{0, 0, swap_width_, swap_height_};
    if (mode.projection == kEquirect180 && has_equirect_) {
      // The picture covers the front half of a full equirect image; the rest
      // is transparent so the surroundings show behind.
      glClearColor(0, 0, 0, 0);
      glClear(GL_COLOR_BUFFER_BIT);
      dst = Rect{swap_width_ / 4, 0, swap_width_ * 3 / 4, swap_height_};
    }
    const int source_eye = mode.swap_eyes && mode.stereo != kMono ? 1 - eye : eye;
    const Rect src = EyeSource(mode.stereo, source_eye, video.width(), video.height());
    gl_->BindFramebuffer(CBGL_READ_FRAMEBUFFER, video.framebuffer());
    gl_->BlitFramebuffer(src.x0, src.y0, src.x1, src.y1, dst.x0,
                         kFlipVertical ? dst.y1 : dst.y0, dst.x1,
                         kFlipVertical ? dst.y0 : dst.y1, GL_COLOR_BUFFER_BIT, GL_LINEAR);
    gl_->BindFramebuffer(CBGL_READ_FRAMEBUFFER, 0);
    // Only VR180 blends with the room. Opaque layers ignore alpha.
    if (mode.projection == kEquirect180 && has_equirect_) {
      glEnable(GL_SCISSOR_TEST);
      glScissor(dst.x0, dst.y0, dst.x1 - dst.x0, dst.y1 - dst.y0);
      glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_TRUE);
      glClearColor(0, 0, 0, 1);
      glClear(GL_COLOR_BUFFER_BIT);
      glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
      glDisable(GL_SCISSOR_TEST);
    }
    gl_->BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, 0);
  }
  ReleaseImage(target, index, drawn);
}

bool XrPlayer::UpdateVideo(MpvVideo& video, const VideoMode& mode) const {
  const auto bounds = PackedBounds(max_width_, max_height_, mode, has_equirect_);
  return video.Update(bounds.width, bounds.height);
}

void XrPlayer::AddVideo(const MpvVideo& video, bool video_changed, const VideoMode& mode,
                        const Placement& placement) {
  if (!frame_begun_) return;
  if (video_changed) copy_pending_ = true;
  const int width = video.width();
  const int height = video.height();
  if (!should_render() || width <= 0 || height <= 0 || video.framebuffer() == 0) return;

  const bool sphere = has_equirect_ && mode.projection != kFlat;
  const Rect eye_rect = EyeSource(mode.stereo, 0, width, height);
  double image_w = eye_rect.x1 - eye_rect.x0;
  double image_h = eye_rect.y1 - eye_rect.y0;
  if (sphere && mode.projection == kEquirect180) image_w *= 2;
  const double scale = std::min({1.0, max_width_ / image_w, max_height_ / image_h});
  const int count = mode.stereo == kMono ? 1 : 2;
  if (EnsureSwapchains(count, static_cast<int>(image_w * scale),
                       static_cast<int>(image_h * scale))) {
    copy_pending_ = true;
  }
  if (mode.projection != copied_mode_.projection || mode.stereo != copied_mode_.stereo ||
      mode.swap_eyes != copied_mode_.swap_eyes) {
    copy_pending_ = true;
  }
  if (copy_pending_ && !eyes_.empty()) {
    for (int eye = 0; eye < count; eye++) CopyEye(video, eye, mode);
    copy_pending_ = false;
    copied_mode_ = mode;
  }

  // Callers pass a clamped placement, or one from Staged (bigger than the
  // limits in the cinema).
  const Placement& screen = placement;
  const float aspect = VideoAspect(video, mode);
  const float screen_height = screen.width / aspect;
  video_screen_height_ = screen_height;
  const bool curved = screen.curved && has_cylinder_;
  for (int eye = 0; eye < static_cast<int>(eyes_.size()); eye++) {
    XrSwapchainSubImage sub{};
    sub.swapchain = eyes_[static_cast<size_t>(eye)].handle;
    sub.imageRect = {{0, 0}, {swap_width_, swap_height_}};
    const XrEyeVisibility visibility =
        eyes_.size() == 1 ? XR_EYE_VISIBILITY_BOTH
                          : (eye == 0 ? XR_EYE_VISIBILITY_LEFT : XR_EYE_VISIBILITY_RIGHT);
    if (sphere) {
      auto& layer = spheres_[eye];
      layer = XrCompositionLayerEquirectKHR{XR_TYPE_COMPOSITION_LAYER_EQUIRECT_KHR};
      if (mode.projection == kEquirect180) {
        layer.layerFlags = XR_COMPOSITION_LAYER_BLEND_TEXTURE_SOURCE_ALPHA_BIT;
      }
      layer.space = space_;
      layer.eyeVisibility = visibility;
      layer.subImage = sub;
      layer.pose.orientation.w = 1.0f;
      layer.radius = kEquirectRadius;
      layer.scale = {1.0f, 1.0f};
      layer.bias = {0.0f, 0.0f};
      layers_.push_back(reinterpret_cast<const XrCompositionLayerBaseHeader*>(&layer));
    } else if (curved) {
      auto& layer = cylinders_[eye];
      layer = XrCompositionLayerCylinderKHR{XR_TYPE_COMPOSITION_LAYER_CYLINDER_KHR};
      layer.space = space_;
      layer.eyeVisibility = visibility;
      layer.subImage = sub;
      layer.pose = CurvedScreenPose(screen);
      layer.radius = screen.distance;
      layer.centralAngle = std::min(screen.width / screen.distance, 3.0f);
      layer.aspectRatio = screen.width / screen_height;
      layers_.push_back(reinterpret_cast<const XrCompositionLayerBaseHeader*>(&layer));
    } else {
      auto& layer = quads_[eye];
      layer = XrCompositionLayerQuad{XR_TYPE_COMPOSITION_LAYER_QUAD};
      layer.space = space_;
      layer.eyeVisibility = visibility;
      layer.subImage = sub;
      layer.pose = FlatScreenPose(screen);
      layer.size = {screen.width, screen_height};
      layers_.push_back(reinterpret_cast<const XrCompositionLayerBaseHeader*>(&layer));
    }
  }
}

}  // namespace cbvr
