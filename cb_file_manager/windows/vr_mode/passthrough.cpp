#include "passthrough.h"

#include "common.h"

namespace cbvr {

namespace {

template <typename T>
bool Resolve(XrInstance instance, const char* name, T* out) {
  return XR_SUCCEEDED(xrGetInstanceProcAddr(instance, name,
                                            reinterpret_cast<PFN_xrVoidFunction*>(out))) &&
         *out != nullptr;
}

}  // namespace

void Passthrough::Load(XrInstance instance) {
  loaded_ = Resolve(instance, "xrCreatePassthroughFB", &create_) &&
            Resolve(instance, "xrDestroyPassthroughFB", &destroy_) &&
            Resolve(instance, "xrPassthroughStartFB", &start_) &&
            Resolve(instance, "xrPassthroughPauseFB", &pause_) &&
            Resolve(instance, "xrCreatePassthroughLayerFB", &create_layer_) &&
            Resolve(instance, "xrDestroyPassthroughLayerFB", &destroy_layer_) &&
            Resolve(instance, "xrPassthroughLayerPauseFB", &pause_layer_) &&
            Resolve(instance, "xrPassthroughLayerResumeFB", &resume_layer_);
  if (!loaded_) Log("passthrough: functions missing");
}

void Passthrough::CheckSystem(XrInstance instance, XrSystemId system) {
  if (!loaded_) return;
  XrSystemPassthroughPropertiesFB passthrough{XR_TYPE_SYSTEM_PASSTHROUGH_PROPERTIES_FB};
  XrSystemProperties properties{XR_TYPE_SYSTEM_PROPERTIES};
  properties.next = &passthrough;
  supported_ = XR_SUCCEEDED(xrGetSystemProperties(instance, system, &properties)) &&
               passthrough.supportsPassthrough == XR_TRUE;
  Log("passthrough: %s", supported_ ? "supported" : "not supported by the headset or runtime");
}

void Passthrough::Fail(const char* what, XrResult result) {
  Log("passthrough: %s failed: %d", what, static_cast<int>(result));
  Destroy();
  failed_ = true;
}

bool Passthrough::Create(XrSession session) {
  XrPassthroughCreateInfoFB info{XR_TYPE_PASSTHROUGH_CREATE_INFO_FB};
  info.flags = XR_PASSTHROUGH_IS_RUNNING_AT_CREATION_BIT_FB;
  XrResult result = create_(session, &info, &passthrough_);
  if (XR_FAILED(result)) {
    passthrough_ = XR_NULL_HANDLE;
    Fail("xrCreatePassthroughFB", result);
    return false;
  }
  XrPassthroughLayerCreateInfoFB layer_info{XR_TYPE_PASSTHROUGH_LAYER_CREATE_INFO_FB};
  layer_info.passthrough = passthrough_;
  layer_info.flags = XR_PASSTHROUGH_IS_RUNNING_AT_CREATION_BIT_FB;
  layer_info.purpose = XR_PASSTHROUGH_LAYER_PURPOSE_RECONSTRUCTION_FB;
  result = create_layer_(session, &layer_info, &layer_);
  if (XR_FAILED(result)) {
    layer_ = XR_NULL_HANDLE;
    Fail("xrCreatePassthroughLayerFB", result);
    return false;
  }
  return true;
}

const XrCompositionLayerBaseHeader* Passthrough::Show(XrSession session) {
  if (!available()) return nullptr;
  if (!running_) {
    if (layer_ == XR_NULL_HANDLE) {
      if (!Create(session)) return nullptr;
    } else {
      XrResult result = start_(passthrough_);
      if (XR_SUCCEEDED(result)) result = resume_layer_(layer_);
      if (XR_FAILED(result)) {
        Fail("start", result);
        return nullptr;
      }
    }
    running_ = true;
    Log("passthrough: on");
  }
  composition_ = XrCompositionLayerPassthroughFB{XR_TYPE_COMPOSITION_LAYER_PASSTHROUGH_FB};
  composition_.flags = XR_COMPOSITION_LAYER_BLEND_TEXTURE_SOURCE_ALPHA_BIT;
  composition_.space = XR_NULL_HANDLE;  // all round the viewer
  composition_.layerHandle = layer_;
  return reinterpret_cast<const XrCompositionLayerBaseHeader*>(&composition_);
}

void Passthrough::Hide() {
  if (!running_) return;
  running_ = false;
  pause_layer_(layer_);
  pause_(passthrough_);
  Log("passthrough: off");
}

void Passthrough::StateChanged(XrPassthroughStateChangedFlagsFB flags) {
  Log("passthrough: state changed 0x%llx", static_cast<unsigned long long>(flags));
  if ((flags & XR_PASSTHROUGH_STATE_CHANGED_NON_RECOVERABLE_ERROR_BIT_FB) != 0) {
    Destroy();
    failed_ = true;
  } else if ((flags & XR_PASSTHROUGH_STATE_CHANGED_REINIT_REQUIRED_BIT_FB) != 0) {
    Destroy();  // the next Show makes it again
  }
}

void Passthrough::Destroy() {
  if (layer_ != XR_NULL_HANDLE) destroy_layer_(layer_);
  if (passthrough_ != XR_NULL_HANDLE) destroy_(passthrough_);
  layer_ = XR_NULL_HANDLE;
  passthrough_ = XR_NULL_HANDLE;
  running_ = false;
}

}  // namespace cbvr
