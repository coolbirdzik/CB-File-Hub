// OpenXR side of VR mode: instance, session, controller input and the
// composition layers. A frame stacks, back to front:
//   - the surroundings (environment.h), a projection layer; for passthrough
//     the cameras' layer (passthrough.h), with only the controller ray over it;
//   - the video: a quad or cylinder for flat video, an equirect layer for
//     180/360 (the Link runtime has only equirect v1, so 180° video is padded
//     to a full 2:1 image whose empty half is transparent);
//   - the app window (panel mode), a quad or cylinder with a cursor.
// The runtime's compositor does the projection of the screens and spheres.
//
// Everything is drawn with OpenGL. A runtime with XR_KHR_opengl_enable (Link)
// takes the GL images directly. A runtime with only D3D11 (Meta XR Simulator)
// gets D3D11 swapchains: GL draws into a D3D11 texture of our own shared
// through WGL_NV_DX_interop2, which is copied into the runtime's image on
// release, and the layers are flipped (XR_FB_composition_layer_image_layout)
// since D3D images are top-down.

#pragma once

#include "gl_context.h"
#include "layout.h"
#include "passthrough.h"

#include <d3d11.h>

#define XR_USE_PLATFORM_WIN32
#define XR_USE_GRAPHICS_API_OPENGL
#define XR_USE_GRAPHICS_API_D3D11
#include <openxr/openxr.h>
#include <openxr/openxr_platform.h>

#include <chrono>
#include <cstdint>
#include <string>
#include <vector>

namespace cbvr {

class EnvironmentRenderer;
class MpvVideo;
class WindowCapture;
struct SceneInfo;

// Where the active controller points at the app panel.
struct PanelPointer {
  bool hit = false;
  double x = 0;  // capture pixels, from the top-left corner
  double y = 0;
  bool down = false;       // trigger held
  bool secondary = false;  // grip held: right-click
  float hit_point[3] = {0, 0, 0};  // LOCAL space, for the controller ray
  // The ray is on a resize handle at a corner, just outside the window
  // (hit is false then: the app does not see it).
  bool handle = false;
  // The ray is on the move bar under the window (hit is false then too).
  bool bar = false;
};

// Resize handles and the move bar of a screen: how they look this frame.
// kGrabbed: a corner is held; kMoving: the bar is held.
enum class Handles { kNone, kShown, kGrabbed, kMoving, kRemote, kRemoteMoving };

// Controller state for one frame. The "pointer hand" is the one whose
// trigger was pulled last; its stick scrolls and seeks. The other hand's
// stick moves and resizes the screen.
struct XrInput {
  bool toggle_play = false;   // A/X
  bool back = false;          // B goes back one level
  bool exit = false;          // Y
  bool menu = false;          // the menu button (left controller) pressed this frame
  bool menu_held = false;     // ... held
  bool cycle_stereo = false;  // a stick click
  int seek = 0;               // pointer stick flick: -1 back, +1 forward
  int volume = 0;             // pointer stick up/down during video
  float scroll = 0.0f;        // pointer stick up/down, -1..1
  float resize = 0.0f;        // other stick left/right, -1..1
  float move = 0.0f;          // other stick up/down, -1..1
  bool trigger = false;       // pointer hand trigger held
  bool trigger_pressed = false;  // ... pulled this frame
  bool grip = false;          // pointer hand grip held
  bool grip_pressed = false;  // either grip, for the full video remote
  bool has_ray = false;
  float ray_origin[3] = {0, 0, 0};
  float ray_direction[3] = {0, 0, -1};
};

// Aspect ratio of one eye's picture of [video] as shown on a screen; 16:9 until
// its size is known.
float VideoAspect(const MpvVideo& video, const VideoMode& mode);

class XrPlayer {
 public:
  ~XrPlayer();

  // False when there is no usable runtime (none installed, or neither OpenGL
  // nor D3D11 with WGL_NV_DX_interop2). Needs the GL context current.
  bool CreateInstance();
  // One attempt to find the headset; the Link runtime only reports it while
  // the headset is in Quest Link / Air Link.
  bool TryGetSystem();
  bool CreateSession(const GlContext& gl);
  // The headset's WASAPI endpoint id (XR_OCULUS_audio_device_guid), or empty.
  std::wstring AudioOutputDevice();

  // Returns false once the session has ended for good.
  bool PollEvents();
  bool running() const { return running_; }
  bool focused() const { return state_ == XR_SESSION_STATE_FOCUSED; }
  // Whether curved screens are drawn curved (else they stay flat).
  bool curved_screens() const { return has_cylinder_; }
  // Whether kEnvPassthrough shows the real room (else it is black). Known
  // after TryGetSystem; turns false if the runtime refuses it later.
  bool passthrough_available() const { return passthrough_.available(); }
  void RequestExit();
  // Puts the screens and the surroundings in front of where the head is now
  // facing, at the next BeginFrame. Only the turn about the vertical axis is
  // kept, so the room stays level.
  void Recenter() { recenter_requested_ = true; }
  // A recenter waits for the next BeginFrame: poses in the session space
  // taken now would move with it.
  bool recentering() const { return recenter_requested_; }

  // One headset frame: BeginFrame, ReadInput, the Add* calls in any order,
  // EndFrame. BeginFrame returns false when no frame was begun.
  bool BeginFrame();
  bool should_render() const { return frame_.shouldRender == XR_TRUE; }
  XrInput ReadInput();
  // The surroundings, behind everything else.
  void AddEnvironment(EnvironmentRenderer& renderer, SceneInfo scene);
  bool UpdateVideo(MpvVideo& video, const VideoMode& mode) const;
  // Copies the video frame into the layer images when it changed.
  void AddVideo(const MpvVideo& video, bool video_changed, const VideoMode& mode,
                const Placement& placement);
  // The captured app window, with a cursor where the ray from [input] hits
  // and, unless kNone, resize handles at its corners.
  PanelPointer AddPanel(WindowCapture& capture, bool capture_changed,
                        const Placement& placement, const XrInput& input,
                        Handles handles = Handles::kNone, const XrPosef* floating = nullptr);
  void EndFrame();

  // An image over every other layer, [pixels] BGRA premultiplied, top row
  // first: the floating menu (slot 0), its button (slot 1) or the cursor on
  // either (slot 2), video controls (3), captions (4) or seek feedback (5). Uploaded when
  // [changed] or new; [width_m] x [height_m] metres at [pose] in the session
  // space. Call after AddVideo and AddPanel.
  static constexpr int kOverlaySlots = 6;
  void AddOverlay(int slot, const uint32_t* pixels, int width, int height, bool changed,
                  const XrPosef& pose, float width_m, float height_m, bool view_locked = false);
  // The head this frame, in the space the layers are in; false when unknown.
  bool HeadPose(XrPosef* pose);

  // The panel image must be redrawn, e.g. after video playback.
  void InvalidatePanel() { panel_dirty_ = true; }
  float floor_y() const { return floor_y_; }
  // Size of the video screen in metres as last shown (width, height).
  float video_screen_height() const { return video_screen_height_; }

 private:
  struct EyeSwapchain {
    XrSwapchain handle = XR_NULL_HANDLE;
    // GL names to draw into, one per runtime image. With D3D11 they are all
    // the shared texture below.
    std::vector<GLuint> images;
    // D3D11 only: the runtime's images and the texture GL draws into.
    std::vector<ID3D11Texture2D*> d3d_images;
    ID3D11Texture2D* shared = nullptr;
    HANDLE interop = nullptr;
  };

  // WGL_NV_DX_interop2 entry points.
  struct DxInterop {
    HANDLE(WINAPI* OpenDevice)(void*) = nullptr;
    BOOL(WINAPI* CloseDevice)(HANDLE) = nullptr;
    HANDLE(WINAPI* RegisterObject)(HANDLE, void*, GLuint, GLenum, GLenum) = nullptr;
    BOOL(WINAPI* UnregisterObject)(HANDLE, HANDLE) = nullptr;
    BOOL(WINAPI* LockObjects)(HANDLE, GLint, HANDLE*) = nullptr;
    BOOL(WINAPI* UnlockObjects)(HANDLE, GLint, HANDLE*) = nullptr;
    bool Load();
  };

  bool CreateActions();
  XrPath Path(const char* text);
  XrAction CreateAction(const char* name, const char* localized, XrActionType type,
                        bool per_hand = false);
  bool Pressed(XrAction action);
  bool Held(XrAction action);
  bool CreateSwapchain(int width, int height, EyeSwapchain* out);
  void FreeSwapchain(EyeSwapchain* swapchain);
  // Around drawing into images[index]: Lock once xrWaitSwapchainImage
  // succeeded, then ReleaseImage instead of xrReleaseSwapchainImage. Only the
  // D3D11 path does anything more.
  void LockImage(EyeSwapchain& swapchain);
  void ReleaseImage(EyeSwapchain& swapchain, uint32_t index, bool drawn);
  bool CreateD3D11Device();
  static void PreloadSystemVulkan();
  bool LocateRay(int hand, XrTime time, XrVector3f* origin, XrVector3f* direction);
  void LocateFloor();
  void ApplyRecenter();
  // Back to the runtime's own LOCAL origin.
  void DropRecenter();
  void DrawPanel(WindowCapture& capture, const PanelPointer& pointer, Handles handles);
  bool EnsureSwapchains(int count, int width, int height);
  void DestroySwapchains();
  void CopyEye(const MpvVideo& video, int eye, const VideoMode& mode);
  void Destroy();

  const GlFunctions* gl_ = nullptr;
  XrInstance instance_ = XR_NULL_HANDLE;
  XrSystemId system_ = XR_NULL_SYSTEM_ID;
  XrSession session_ = XR_NULL_HANDLE;
  // Every pose and layer is in space_: the runtime's LOCAL space, or after a
  // recenter a LOCAL space whose origin is the head pose at that moment.
  XrSpace space_ = XR_NULL_HANDLE;
  XrSpace local_space_ = XR_NULL_HANDLE;  // plain LOCAL
  XrSpace view_space_ = XR_NULL_HANDLE;   // the head, to recenter
  bool recenter_requested_ = false;
  XrSpace floor_space_ = XR_NULL_HANDLE;  // LOCAL_FLOOR or STAGE
  float floor_y_ = -1.6f;
  bool floor_known_ = false;
  XrSessionState state_ = XR_SESSION_STATE_UNKNOWN;
  bool running_ = false;
  bool ended_ = false;
  bool has_equirect_ = false;
  bool has_cylinder_ = false;
  bool has_local_floor_ = false;
  bool has_audio_device_ = false;
  // The runtime's image format: a GL one, or a DXGI one with D3D11.
  int64_t format_ = 0;
  bool srgb_ = false;  // format_ encodes sRGB: draw with GL_FRAMEBUFFER_SRGB

  // D3D11 path (no XR_KHR_opengl_enable).
  bool d3d11_ = false;
  bool has_image_layout_ = false;  // XR_FB_composition_layer_image_layout
  DxInterop interop_;
  ID3D11Device* d3d_device_ = nullptr;
  ID3D11DeviceContext* d3d_context_ = nullptr;
  HANDLE interop_device_ = nullptr;
  XrCompositionLayerImageLayoutFB flip_{XR_TYPE_COMPOSITION_LAYER_IMAGE_LAYOUT_FB};
  uint32_t max_width_ = 4096;
  uint32_t max_height_ = 4096;

  // This frame.
  XrFrameState frame_{XR_TYPE_FRAME_STATE};
  bool frame_begun_ = false;
  bool synced_ = false;
  XrView views_[2] = {{XR_TYPE_VIEW}, {XR_TYPE_VIEW}};
  bool views_valid_ = false;
  std::vector<const XrCompositionLayerBaseHeader*> layers_;
  const XrCompositionLayerBaseHeader* environment_layer_ = nullptr;

  // Surroundings: one swapchain per eye at the recommended size (scaled).
  EyeSwapchain scene_[2];
  int scene_width_ = 0;
  int scene_height_ = 0;
  XrCompositionLayerProjectionView scene_views_[2]{};
  XrCompositionLayerProjection scene_layer_{};
  Passthrough passthrough_;
  // This frame's camera layer, behind everything, or null.
  const XrCompositionLayerBaseHeader* passthrough_layer_ = nullptr;

  // Video.
  std::vector<EyeSwapchain> eyes_;
  int swap_width_ = 0;
  int swap_height_ = 0;
  VideoMode copied_mode_{-1};
  bool copy_pending_ = false;
  GLuint draw_fbo_ = 0;
  GLuint read_fbo_ = 0;  // panel: the captured window
  XrCompositionLayerQuad quads_[2]{};
  XrCompositionLayerCylinderKHR cylinders_[2]{};
  XrCompositionLayerEquirectKHR spheres_[2]{};
  float video_screen_height_ = 1.8f;

  // Input.
  XrActionSet action_set_ = XR_NULL_HANDLE;
  XrAction toggle_play_ = XR_NULL_HANDLE;
  XrAction back_ = XR_NULL_HANDLE;
  XrAction exit_ = XR_NULL_HANDLE;
  XrAction recenter_ = XR_NULL_HANDLE;
  XrAction stick_ = XR_NULL_HANDLE;  // per hand
  XrAction cycle_stereo_ = XR_NULL_HANDLE;
  XrAction select_ = XR_NULL_HANDLE;  // trigger, per hand
  XrAction menu_ = XR_NULL_HANDLE;    // grip, per hand: right-click
  XrAction aim_ = XR_NULL_HANDLE;     // aim pose, per hand
  XrPath hands_[2] = {XR_NULL_PATH, XR_NULL_PATH};
  XrSpace aim_spaces_[2] = {XR_NULL_HANDLE, XR_NULL_HANDLE};
  int active_hand_ = 1;  // right
  int stick_direction_ = 0;
  std::chrono::steady_clock::time_point next_repeat_{};

  // Panel.
  EyeSwapchain panel_;
  int panel_width_ = 0;
  int panel_height_ = 0;
  int panel_margin_ = 0;  // pixels of transparent margin on each side
  bool panel_dirty_ = true;
  PanelPointer drawn_pointer_;
  Handles drawn_handles_ = Handles::kNone;
  XrCompositionLayerQuad panel_quad_{};
  XrCompositionLayerCylinderKHR panel_cylinder_{};

  // Floating menu (xr_menu.h).
  struct Overlay {
    EyeSwapchain swapchain;
    int width = 0;
    int height = 0;
    XrCompositionLayerQuad quad{};
  };
  Overlay overlays_[kOverlaySlots];
  std::vector<uint32_t> overlay_rows_;
};

}  // namespace cbvr
