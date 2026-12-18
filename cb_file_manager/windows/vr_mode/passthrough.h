// The real room as surroundings (kEnvPassthrough), from the headset's cameras:
// XR_FB_passthrough. The runtime composites the cameras itself; the app only
// submits a layer that says where in the stack they go.

#pragma once

#include <openxr/openxr.h>

namespace cbvr {

class Passthrough {
 public:
  // Once the instance has XR_FB_passthrough enabled: finds its functions.
  void Load(XrInstance instance);
  // Whether the headset found has cameras the runtime will show.
  void CheckSystem(XrInstance instance, XrSystemId system);
  bool available() const { return loaded_ && supported_ && !failed_; }

  // Turns the cameras on if they are not, and returns the layer to put behind
  // every other one this frame; null when passthrough is not available.
  const XrCompositionLayerBaseHeader* Show(XrSession session);
  // Turns the cameras off; nothing when they already are.
  void Hide();
  // XrEventDataPassthroughStateChangedFB.
  void StateChanged(XrPassthroughStateChangedFlagsFB flags);
  // Before the session goes.
  void Destroy();

 private:
  bool Create(XrSession session);
  void Fail(const char* what, XrResult result);

  PFN_xrCreatePassthroughFB create_ = nullptr;
  PFN_xrDestroyPassthroughFB destroy_ = nullptr;
  PFN_xrPassthroughStartFB start_ = nullptr;
  PFN_xrPassthroughPauseFB pause_ = nullptr;
  PFN_xrCreatePassthroughLayerFB create_layer_ = nullptr;
  PFN_xrDestroyPassthroughLayerFB destroy_layer_ = nullptr;
  PFN_xrPassthroughLayerPauseFB pause_layer_ = nullptr;
  PFN_xrPassthroughLayerResumeFB resume_layer_ = nullptr;
  bool loaded_ = false;
  bool supported_ = false;
  bool failed_ = false;  // refused by the runtime: not tried again
  bool running_ = false;
  XrPassthroughFB passthrough_ = XR_NULL_HANDLE;
  XrPassthroughLayerFB layer_ = XR_NULL_HANDLE;
  XrCompositionLayerPassthroughFB composition_{XR_TYPE_COMPOSITION_LAYER_PASSTHROUGH_FB};
};

}  // namespace cbvr
