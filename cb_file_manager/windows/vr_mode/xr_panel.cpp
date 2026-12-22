// Panel mode of XrPlayer: the app's own window on a floating screen, flat or
// curved, with a controller cursor. The window picture comes from
// WindowCapture; clicks go back to the app through the bridge (vr_mode.cpp).

#include <algorithm>
#include <cmath>
#include <cstring>
#include <vector>

#include "common.h"
#include "window_capture.h"
#include "xr_math.h"
#include "xr_session.h"

namespace cbvr {

bool XrPlayer::CreateSwapchain(int width, int height, EyeSwapchain* out) {
  XrSwapchainCreateInfo info{XR_TYPE_SWAPCHAIN_CREATE_INFO};
  info.usageFlags =
      XR_SWAPCHAIN_USAGE_COLOR_ATTACHMENT_BIT | XR_SWAPCHAIN_USAGE_TRANSFER_DST_BIT;
  info.format = format_;
  info.sampleCount = 1;
  info.width = static_cast<uint32_t>(width);
  info.height = static_cast<uint32_t>(height);
  info.faceCount = 1;
  info.arraySize = 1;
  info.mipCount = 1;
  EyeSwapchain swapchain;
  if (XR_FAILED(xrCreateSwapchain(session_, &info, &swapchain.handle))) {
    Log("xrCreateSwapchain %dx%d failed", width, height);
    return false;
  }
  uint32_t count = 0;
  xrEnumerateSwapchainImages(swapchain.handle, 0, &count, nullptr);
  if (!d3d11_) {
    std::vector<XrSwapchainImageOpenGLKHR> images(
        count, XrSwapchainImageOpenGLKHR{XR_TYPE_SWAPCHAIN_IMAGE_OPENGL_KHR});
    xrEnumerateSwapchainImages(swapchain.handle, count, &count,
                               reinterpret_cast<XrSwapchainImageBaseHeader*>(images.data()));
    for (const auto& image : images) swapchain.images.push_back(image.image);
    *out = swapchain;
    return true;
  }

  std::vector<XrSwapchainImageD3D11KHR> images(
      count, XrSwapchainImageD3D11KHR{XR_TYPE_SWAPCHAIN_IMAGE_D3D11_KHR});
  xrEnumerateSwapchainImages(swapchain.handle, count, &count,
                             reinterpret_cast<XrSwapchainImageBaseHeader*>(images.data()));
  for (const auto& image : images) swapchain.d3d_images.push_back(image.texture);
  // The runtime's images may be typeless, which GL cannot share reliably: GL
  // draws into a typed texture of ours, copied into the image on release.
  D3D11_TEXTURE2D_DESC desc{};
  desc.Width = static_cast<UINT>(width);
  desc.Height = static_cast<UINT>(height);
  desc.MipLevels = 1;
  desc.ArraySize = 1;
  desc.Format = static_cast<DXGI_FORMAT>(format_);
  desc.SampleDesc.Count = 1;
  desc.Usage = D3D11_USAGE_DEFAULT;
  desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
  GLuint texture = 0;
  if (FAILED(d3d_device_->CreateTexture2D(&desc, nullptr, &swapchain.shared))) {
    Log("CreateTexture2D %dx%d failed", width, height);
  } else {
    glGenTextures(1, &texture);
    constexpr GLenum kAccessReadWrite = 0x0001;  // WGL_ACCESS_READ_WRITE_NV
    swapchain.interop = interop_.RegisterObject(interop_device_, swapchain.shared, texture,
                                                GL_TEXTURE_2D, kAccessReadWrite);
    if (swapchain.interop == nullptr) Log("wglDXRegisterObjectNV failed: %lu", GetLastError());
  }
  if (swapchain.interop == nullptr) {
    if (texture != 0) glDeleteTextures(1, &texture);
    FreeSwapchain(&swapchain);
    return false;
  }
  swapchain.images.assign(count, texture);
  *out = swapchain;
  return true;
}

void XrPlayer::FreeSwapchain(EyeSwapchain* swapchain) {
  if (swapchain->interop != nullptr) {
    interop_.UnregisterObject(interop_device_, swapchain->interop);
  }
  if (swapchain->shared != nullptr) {
    // The GL texture exists only with D3D11; it is the same name in every slot.
    if (!swapchain->images.empty()) glDeleteTextures(1, &swapchain->images[0]);
    swapchain->shared->Release();
  }
  if (swapchain->handle != XR_NULL_HANDLE) xrDestroySwapchain(swapchain->handle);
  *swapchain = EyeSwapchain{};
}

void XrPlayer::LockImage(EyeSwapchain& swapchain) {
  if (swapchain.interop != nullptr) {
    interop_.LockObjects(interop_device_, 1, &swapchain.interop);
  }
}

void XrPlayer::ReleaseImage(EyeSwapchain& swapchain, uint32_t index, bool drawn) {
  if (drawn && swapchain.interop != nullptr) {
    interop_.UnlockObjects(interop_device_, 1, &swapchain.interop);
    if (index < swapchain.d3d_images.size()) {
      d3d_context_->CopyResource(swapchain.d3d_images[index], swapchain.shared);
    }
  }
  XrSwapchainImageReleaseInfo release{XR_TYPE_SWAPCHAIN_IMAGE_RELEASE_INFO};
  xrReleaseSwapchainImage(swapchain.handle, &release);
}

bool XrPlayer::LocateRay(int hand, XrTime time, XrVector3f* origin, XrVector3f* direction) {
  if (aim_spaces_[hand] == XR_NULL_HANDLE) return false;
  XrSpaceLocation location{XR_TYPE_SPACE_LOCATION};
  if (XR_FAILED(xrLocateSpace(aim_spaces_[hand], space_, time, &location))) return false;
  const XrSpaceLocationFlags needed =
      XR_SPACE_LOCATION_POSITION_VALID_BIT | XR_SPACE_LOCATION_ORIENTATION_VALID_BIT;
  if ((location.locationFlags & needed) != needed) return false;
  *origin = location.pose.position;
  *direction = Rotate(location.pose.orientation, XrVector3f{0.0f, 0.0f, -1.0f});
  return true;
}

namespace {

// A filled rectangle in the bound draw framebuffer, by scissored clear.
void FillRect(int x0, int y0, int x1, int y1, float r, float g, float b, float a) {
  if (x1 <= x0 || y1 <= y0) return;
  glScissor(x0, y0, x1 - x0, y1 - y0);
  glClearColor(r, g, b, a);
  glClear(GL_COLOR_BUFFER_BIT);
}

}  // namespace

// The image is the window with a transparent margin around it, where the
// resize handles are drawn. Colours are premultiplied by alpha.
void XrPlayer::DrawPanel(WindowCapture& capture, const PanelPointer& pointer, Handles handles) {
  XrSwapchainImageAcquireInfo acquire{XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};
  uint32_t index = 0;
  if (XR_FAILED(xrAcquireSwapchainImage(panel_.handle, &acquire, &index))) return;
  XrSwapchainImageWaitInfo wait{XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO};
  wait.timeout = XR_INFINITE_DURATION;
  const bool drawn =
      XR_SUCCEEDED(xrWaitSwapchainImage(panel_.handle, &wait)) && capture.Lock();
  if (drawn) {
    LockImage(panel_);
    const int m = panel_margin_;
    const int x0 = m;
    const int y0 = m;
    const int x1 = panel_width_ - m;
    const int y1 = panel_height_ - m;
    glDisable(CBGL_FRAMEBUFFER_SRGB);
    gl_->BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, draw_fbo_);
    gl_->FramebufferTexture2D(CBGL_DRAW_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                              panel_.images[index], 0);
    gl_->BindFramebuffer(CBGL_READ_FRAMEBUFFER, read_fbo_);
    gl_->FramebufferTexture2D(CBGL_READ_FRAMEBUFFER, CBGL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                              capture.texture(), 0);
    glViewport(0, 0, panel_width_, panel_height_);
    glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    // The capture is top row first; flip it into OpenGL's bottom-up order.
    gl_->BlitFramebuffer(0, 0, capture.width(), capture.height(), x0, y1, x1, y0,
                         GL_COLOR_BUFFER_BIT, GL_LINEAR);
    glEnable(GL_SCISSOR_TEST);
    // The window is opaque whatever alpha the capture carries.
    glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_TRUE);
    FillRect(x0, y0, x1, y1, 0.0f, 0.0f, 0.0f, 1.0f);
    glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);

    if (handles != Handles::kNone && m > 2) {
      // An L-shaped bracket around each corner.
      const int gap = m / 4;
      const int thick = std::max(3, m / 3);
      const int arm = static_cast<int>((x1 - x0) * kHandleLength);
      float r = 1.0f, g = 1.0f, b = 1.0f, a = 0.35f;
      if (handles == Handles::kGrabbed) {
        r = 0.35f, g = 0.62f, b = 1.0f, a = 1.0f;
      } else if (pointer.handle) {
        a = 0.9f;
      }
      r *= a, g *= a, b *= a;
      const bool remote = handles == Handles::kRemote || handles == Handles::kRemoteMoving;
      for (int corner = 0; !remote && corner < 4; corner++) {
        const bool right = (corner & 1) != 0;
        const bool top = (corner & 2) != 0;
        // Outer edge of the bracket along x and y.
        const int ex = right ? x1 + gap : x0 - gap;
        const int ey = top ? y1 + gap : y0 - gap;
        const int sx = right ? 1 : -1;
        const int sy = top ? 1 : -1;
        // Horizontal arm, then vertical arm.
        FillRect(std::min(ex + sx * thick, ex - sx * arm), std::min(ey, ey + sy * thick),
                 std::max(ex + sx * thick, ex - sx * arm), std::max(ey, ey + sy * thick), r, g, b,
                 a);
        FillRect(std::min(ex, ex + sx * thick), std::min(ey + sy * thick, ey - sy * arm),
                 std::max(ex, ex + sx * thick), std::max(ey + sy * thick, ey - sy * arm), r, g, b,
                 a);
      }
      // The move bar, centred in the bottom margin, its ends rounded by two
      // shorter strips.
      float br = 1.0f, bg = 1.0f, bb = 1.0f, ba = 0.45f;
      if (handles == Handles::kMoving || handles == Handles::kRemoteMoving) {
        br = 0.35f, bg = 0.62f, bb = 1.0f, ba = 1.0f;
      } else if (pointer.bar) {
        ba = 0.95f;
      }
      br *= ba, bg *= ba, bb *= ba;
      const int half_bar = static_cast<int>((x1 - x0) * kMoveBarWidth / 2);
      const int centre_x = (x0 + x1) / 2;
      const int bar_thick = std::max(4, m * 2 / 5);
      const int bar_y0 = y0 - m / 2 - bar_thick / 2;
      const int round = std::max(1, bar_thick / 3);
      FillRect(centre_x - half_bar, bar_y0 + round, centre_x + half_bar, bar_y0 + bar_thick - round,
               br, bg, bb, ba);
      FillRect(centre_x - half_bar + round, bar_y0, centre_x + half_bar - round,
               bar_y0 + bar_thick, br, bg, bb, ba);
    }

    if (pointer.hit) {
      const double scale = static_cast<double>(x1 - x0) / capture.width();
      const int x = x0 + static_cast<int>(pointer.x * scale);
      const int y = y1 - static_cast<int>(pointer.y * scale);
      const int outer = std::max(6, (x1 - x0) / 160);
      const int inner = outer - std::max(2, outer / 4);
      FillRect(x - outer, y - outer, x + outer, y + outer, 0.05f, 0.05f, 0.05f, 1.0f);
      if (pointer.down || pointer.secondary) {
        FillRect(x - inner, y - inner, x + inner, y + inner, 0.35f, 0.62f, 1.0f, 1.0f);
      } else {
        FillRect(x - inner, y - inner, x + inner, y + inner, 1.0f, 1.0f, 1.0f, 1.0f);
      }
    }
    glDisable(GL_SCISSOR_TEST);
    gl_->BindFramebuffer(CBGL_READ_FRAMEBUFFER, 0);
    gl_->BindFramebuffer(CBGL_DRAW_FRAMEBUFFER, 0);
    capture.Unlock();
  }
  ReleaseImage(panel_, index, drawn);
}

PanelPointer XrPlayer::AddPanel(WindowCapture& capture, bool capture_changed,
                                const Placement& placement, const XrInput& input,
                                Handles handles, const XrPosef* floating) {
  PanelPointer pointer;
  if (!frame_begun_) return pointer;
  if (capture_changed) panel_dirty_ = true;
  const int width = capture.width();
  const int height = capture.height();
  if (width <= 0 || height <= 0) return pointer;
  // Callers pass a clamped placement, or one from Staged (bigger than the
  // limits in the cinema).
  const Placement& screen = placement;
  const bool curved = !floating && screen.curved && has_cylinder_;
  const float screen_height = screen.width * static_cast<float>(height) / width;
  const float margin = screen.width * kHandleMargin;

  if (input.has_ray) {
    const XrVector3f origin{input.ray_origin[0], input.ray_origin[1], input.ray_origin[2]};
    const XrVector3f direction{input.ray_direction[0], input.ray_direction[1],
                               input.ray_direction[2]};
    float x = 0;
    float y = 0;
    float t = 0;
    if (ScreenPoint(screen, curved, origin, direction, &x, &y, &t, floating)) {
      const float half_width = screen.width / 2.0f;
      const float half_height = screen_height / 2.0f;
      const float ax = std::fabs(x);
      const float ay = std::fabs(y);
      const bool inside = ax <= half_width && ay <= half_height;
      const float arm = screen.width * kHandleLength;
      if (inside) {
        pointer.hit = true;
        pointer.x = (x / screen.width + 0.5) * width;
        pointer.y = (0.5 - y / screen_height) * height;
        pointer.down = input.trigger;
        pointer.secondary = input.grip;
      } else if (!floating && handles != Handles::kNone && ax <= half_width + margin &&
                 ay <= half_height + margin && ax >= half_width - arm &&
                 ay >= half_height - arm) {
        pointer.handle = true;
      } else if (handles != Handles::kNone && y < 0.0f && ay > half_height &&
                 ay <= half_height + margin * 1.8f &&
                 ax <= screen.width * kMoveBarWidth / 2.0f + margin) {
        // A little beyond the drawn bar, so it is easy to catch.
        pointer.bar = true;
      }
      if (pointer.hit || pointer.handle || pointer.bar || handles == Handles::kGrabbed ||
          handles == Handles::kMoving) {
        pointer.hit_point[0] = origin.x + direction.x * t;
        pointer.hit_point[1] = origin.y + direction.y * t;
        pointer.hit_point[2] = origin.z + direction.z * t;
      }
    }
  }
  if (!should_render()) return pointer;

  // Swapchain: the window plus the margin on every side.
  const double margin_pixels = width * static_cast<double>(kHandleMargin);
  const double total_width = width + 2.0 * margin_pixels;
  const double total_height = height + 2.0 * margin_pixels;
  const double scale =
      std::min({1.0, max_width_ / total_width, max_height_ / total_height});
  const int swap_width = static_cast<int>(total_width * scale);
  const int swap_height = static_cast<int>(total_height * scale);
  if (panel_.handle == XR_NULL_HANDLE || swap_width != panel_width_ ||
      swap_height != panel_height_) {
    FreeSwapchain(&panel_);
    if (CreateSwapchain(swap_width, swap_height, &panel_)) {
      panel_width_ = swap_width;
      panel_height_ = swap_height;
      panel_margin_ = static_cast<int>(margin_pixels * scale + 0.5);
      panel_dirty_ = true;
    }
  }
  if (panel_.handle == XR_NULL_HANDLE) return pointer;
  const bool cursor_moved =
      pointer.hit != drawn_pointer_.hit || pointer.down != drawn_pointer_.down ||
      pointer.secondary != drawn_pointer_.secondary ||
      pointer.handle != drawn_pointer_.handle || pointer.bar != drawn_pointer_.bar ||
      handles != drawn_handles_ ||
      std::fabs(pointer.x - drawn_pointer_.x) > 0.5 ||
      std::fabs(pointer.y - drawn_pointer_.y) > 0.5;
  if (panel_dirty_ || cursor_moved) {
    DrawPanel(capture, pointer, handles);
    drawn_pointer_ = pointer;
    drawn_handles_ = handles;
    panel_dirty_ = false;
  }
  const float layer_width = screen.width + 2.0f * margin;
  const float layer_height = screen_height + 2.0f * margin;
  XrSwapchainSubImage sub{};
  sub.swapchain = panel_.handle;
  sub.imageRect = {{0, 0}, {panel_width_, panel_height_}};
  if (curved) {
    panel_cylinder_ = XrCompositionLayerCylinderKHR{XR_TYPE_COMPOSITION_LAYER_CYLINDER_KHR};
    panel_cylinder_.layerFlags = XR_COMPOSITION_LAYER_BLEND_TEXTURE_SOURCE_ALPHA_BIT;
    panel_cylinder_.space = space_;
    panel_cylinder_.eyeVisibility = XR_EYE_VISIBILITY_BOTH;
    panel_cylinder_.subImage = sub;
    panel_cylinder_.pose = CurvedScreenPose(screen);
    panel_cylinder_.radius = screen.distance;
    panel_cylinder_.centralAngle = std::min(layer_width / screen.distance, 3.0f);
    panel_cylinder_.aspectRatio = layer_width / layer_height;
    layers_.push_back(reinterpret_cast<const XrCompositionLayerBaseHeader*>(&panel_cylinder_));
  } else {
    panel_quad_ = XrCompositionLayerQuad{XR_TYPE_COMPOSITION_LAYER_QUAD};
    panel_quad_.layerFlags = XR_COMPOSITION_LAYER_BLEND_TEXTURE_SOURCE_ALPHA_BIT;
    panel_quad_.space = space_;
    panel_quad_.eyeVisibility = XR_EYE_VISIBILITY_BOTH;
    panel_quad_.subImage = sub;
    panel_quad_.pose = floating ? *floating : FlatScreenPose(screen);
    panel_quad_.size = {layer_width, layer_height};
    layers_.push_back(reinterpret_cast<const XrCompositionLayerBaseHeader*>(&panel_quad_));
  }
  return pointer;
}

void XrPlayer::AddOverlay(int slot, const uint32_t* pixels, int width, int height, bool changed,
                          const XrPosef& pose, float width_m, float height_m, bool view_locked) {
  if (!frame_begun_ || !should_render() || slot < 0 || slot >= kOverlaySlots || width <= 0 ||
      height <= 0 || pixels == nullptr) {
    return;
  }
  Overlay& overlay = overlays_[slot];
  if (overlay.swapchain.handle == XR_NULL_HANDLE || overlay.width != width ||
      overlay.height != height) {
    FreeSwapchain(&overlay.swapchain);
    overlay.width = 0;
    overlay.height = 0;
    if (!CreateSwapchain(width, height, &overlay.swapchain)) return;
    overlay.width = width;
    overlay.height = height;
    changed = true;
  }
  if (changed) {
    XrSwapchainImageAcquireInfo acquire{XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};
    uint32_t index = 0;
    if (XR_FAILED(xrAcquireSwapchainImage(overlay.swapchain.handle, &acquire, &index))) return;
    XrSwapchainImageWaitInfo wait{XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO};
    wait.timeout = XR_INFINITE_DURATION;
    const bool drawn = XR_SUCCEEDED(xrWaitSwapchainImage(overlay.swapchain.handle, &wait));
    if (drawn) {
      LockImage(overlay.swapchain);
      // OpenGL rows go bottom-up; the image is top row first. The bytes are
      // sRGB-encoded already and stored unchanged, as the panel's are.
      const size_t size = static_cast<size_t>(width) * height;
      if (overlay_rows_.size() < size) overlay_rows_.resize(size);
      for (int y = 0; y < height; y++) {
        memcpy(&overlay_rows_[static_cast<size_t>(height - 1 - y) * width],
               pixels + static_cast<size_t>(y) * width, static_cast<size_t>(width) * 4);
      }
      constexpr GLenum kBgra = 0x80E1;
      glBindTexture(GL_TEXTURE_2D, overlay.swapchain.images[index]);
      glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
      glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, width, height, kBgra, GL_UNSIGNED_BYTE,
                      overlay_rows_.data());
      glBindTexture(GL_TEXTURE_2D, 0);
    }
    ReleaseImage(overlay.swapchain, index, drawn);
  }
  overlay.quad = XrCompositionLayerQuad{XR_TYPE_COMPOSITION_LAYER_QUAD};
  overlay.quad.layerFlags = XR_COMPOSITION_LAYER_BLEND_TEXTURE_SOURCE_ALPHA_BIT;
  // Let OpenXR keep following captions stable through late head motion.
  // CaptionAnchor supplies the matching world pose for controller hit tests.
  overlay.quad.space = view_locked ? view_space_ : space_;
  overlay.quad.eyeVisibility = XR_EYE_VISIBILITY_BOTH;
  overlay.quad.subImage.swapchain = overlay.swapchain.handle;
  overlay.quad.subImage.imageRect = {{0, 0}, {width, height}};
  overlay.quad.pose = pose;
  overlay.quad.size = {width_m, height_m};
  layers_.push_back(reinterpret_cast<const XrCompositionLayerBaseHeader*>(&overlay.quad));
}

bool XrPlayer::HeadPose(XrPosef* pose) {
  if (!frame_begun_ || view_space_ == XR_NULL_HANDLE) return false;
  XrSpaceLocation head{XR_TYPE_SPACE_LOCATION};
  const XrSpaceLocationFlags needed =
      XR_SPACE_LOCATION_POSITION_VALID_BIT | XR_SPACE_LOCATION_ORIENTATION_VALID_BIT;
  if (XR_FAILED(xrLocateSpace(view_space_, space_, frame_.predictedDisplayTime, &head)) ||
      (head.locationFlags & needed) != needed) {
    return false;
  }
  *pose = head.pose;
  return true;
}

}  // namespace cbvr
