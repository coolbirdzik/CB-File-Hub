// strncpy into fixed OpenXR name fields, always terminated by the zeroed
// struct and the size - 1 bound.
#define _CRT_SECURE_NO_WARNINGS
#include "xr_session.h"

#include <dxgi.h>

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <iterator>
#include <string>

#include "common.h"

namespace cbvr {

namespace {

bool Succeeded(XrResult result, const char* what) {
  if (XR_SUCCEEDED(result)) return true;
  Log("%s failed: %d", what, static_cast<int>(result));
  return false;
}

// CB_VR_GRAPHICS=d3d11 takes the D3D11 path even when the runtime has
// OpenGL, to test it with Link.
bool ForceD3D11() {
  const char* value = std::getenv("CB_VR_GRAPHICS");
  return value != nullptr && _stricmp(value, "d3d11") == 0;
}

template <typename T>
void Resolve(const char* name, T* out) {
  *out = reinterpret_cast<T>(GlContext::GetProcAddress(nullptr, name));
}

}  // namespace

bool XrPlayer::DxInterop::Load() {
  Resolve("wglDXOpenDeviceNV", &OpenDevice);
  Resolve("wglDXCloseDeviceNV", &CloseDevice);
  Resolve("wglDXRegisterObjectNV", &RegisterObject);
  Resolve("wglDXUnregisterObjectNV", &UnregisterObject);
  Resolve("wglDXLockObjectsNV", &LockObjects);
  Resolve("wglDXUnlockObjectsNV", &UnlockObjects);
  return OpenDevice != nullptr && CloseDevice != nullptr && RegisterObject != nullptr &&
         UnregisterObject != nullptr && LockObjects != nullptr && UnlockObjects != nullptr;
}

XrPlayer::~XrPlayer() { Destroy(); }

bool XrPlayer::CreateInstance() {
  uint32_t count = 0;
  if (!Succeeded(xrEnumerateInstanceExtensionProperties(nullptr, 0, &count, nullptr),
                 "xrEnumerateInstanceExtensionProperties")) {
    return false;  // no runtime registered, or the loader cannot reach it
  }
  std::vector<XrExtensionProperties> available(
      count, XrExtensionProperties{XR_TYPE_EXTENSION_PROPERTIES});
  xrEnumerateInstanceExtensionProperties(nullptr, count, &count, available.data());
  bool has_gl = false;
  bool has_d3d11 = false;
  bool has_image_layout = false;
  bool has_equirect = false;
  bool has_cylinder = false;
  bool has_local_floor = false;
  bool has_passthrough = false;
  std::string names;
  for (const auto& ext : available) {
    has_gl |= std::strcmp(ext.extensionName, XR_KHR_OPENGL_ENABLE_EXTENSION_NAME) == 0;
    has_d3d11 |= std::strcmp(ext.extensionName, XR_KHR_D3D11_ENABLE_EXTENSION_NAME) == 0;
    has_image_layout |= std::strcmp(ext.extensionName,
                                    XR_FB_COMPOSITION_LAYER_IMAGE_LAYOUT_EXTENSION_NAME) == 0;
    has_equirect |= std::strcmp(ext.extensionName,
                                XR_KHR_COMPOSITION_LAYER_EQUIRECT_EXTENSION_NAME) == 0;
    has_cylinder |= std::strcmp(ext.extensionName,
                                XR_KHR_COMPOSITION_LAYER_CYLINDER_EXTENSION_NAME) == 0;
    has_local_floor |= std::strcmp(ext.extensionName, XR_EXT_LOCAL_FLOOR_EXTENSION_NAME) == 0;
    has_passthrough |= std::strcmp(ext.extensionName, XR_FB_PASSTHROUGH_EXTENSION_NAME) == 0;
    has_audio_device_ |= std::strcmp(ext.extensionName,
                                     XR_OCULUS_AUDIO_DEVICE_GUID_EXTENSION_NAME) == 0;
    names += ' ';
    names += ext.extensionName;
  }
  Log("runtime extensions:%s", names.c_str());
  // OpenGL whenever the runtime has it (Link): the images are drawn directly.
  d3d11_ = has_d3d11 && (!has_gl || ForceD3D11());
  if (d3d11_ && !interop_.Load()) {
    Log("no WGL_NV_DX_interop2 for the D3D11 path");
    d3d11_ = false;
  }
  if (!has_gl && !d3d11_) {
    Log("runtime lacks %s and a usable %s", XR_KHR_OPENGL_ENABLE_EXTENSION_NAME,
        XR_KHR_D3D11_ENABLE_EXTENSION_NAME);
    return false;
  }
  std::vector<const char*> extensions;
  if (d3d11_) {
    extensions.push_back(XR_KHR_D3D11_ENABLE_EXTENSION_NAME);
    // D3D images are top-down, GL draws bottom-up: the layers are flipped.
    if (has_image_layout) {
      extensions.push_back(XR_FB_COMPOSITION_LAYER_IMAGE_LAYOUT_EXTENSION_NAME);
    } else {
      Log("no %s: the picture is upside down",
          XR_FB_COMPOSITION_LAYER_IMAGE_LAYOUT_EXTENSION_NAME);
    }
    has_image_layout_ = has_image_layout;
    // Before anything (libmpv included) can load the app-folder loader.
    PreloadSystemVulkan();
    Log("graphics: D3D11 + WGL_NV_DX_interop2");
  } else {
    extensions.push_back(XR_KHR_OPENGL_ENABLE_EXTENSION_NAME);
    Log("graphics: OpenGL");
  }
  if (has_equirect) {
    extensions.push_back(XR_KHR_COMPOSITION_LAYER_EQUIRECT_EXTENSION_NAME);
  } else {
    Log("no equirect layer: 180/360 video falls back to a flat screen");
  }
  has_equirect_ = has_equirect;
  // Curved screens; without it they stay flat.
  if (has_cylinder) extensions.push_back(XR_KHR_COMPOSITION_LAYER_CYLINDER_EXTENSION_NAME);
  has_cylinder_ = has_cylinder;
  // Floor height for the surroundings; STAGE otherwise.
  if (has_local_floor) extensions.push_back(XR_EXT_LOCAL_FLOOR_EXTENSION_NAME);
  has_local_floor_ = has_local_floor;
  // The real room as surroundings; black without it.
  if (has_passthrough) {
    extensions.push_back(XR_FB_PASSTHROUGH_EXTENSION_NAME);
  } else {
    Log("no %s: no passthrough", XR_FB_PASSTHROUGH_EXTENSION_NAME);
  }
  if (has_audio_device_) {
    extensions.push_back(XR_OCULUS_AUDIO_DEVICE_GUID_EXTENSION_NAME);
  }

  XrInstanceCreateInfo info{XR_TYPE_INSTANCE_CREATE_INFO};
  std::strncpy(info.applicationInfo.applicationName, "CB File Hub",
               XR_MAX_APPLICATION_NAME_SIZE - 1);
  info.applicationInfo.applicationVersion = 1;
  std::strncpy(info.applicationInfo.engineName, "cb_file_hub",
               XR_MAX_ENGINE_NAME_SIZE - 1);
  info.applicationInfo.engineVersion = 1;
  info.applicationInfo.apiVersion = XR_API_VERSION_1_0;
  info.enabledExtensionCount = static_cast<uint32_t>(extensions.size());
  info.enabledExtensionNames = extensions.data();
  if (!Succeeded(xrCreateInstance(&info, &instance_), "xrCreateInstance")) {
    return false;
  }
  XrInstanceProperties properties{XR_TYPE_INSTANCE_PROPERTIES};
  if (XR_SUCCEEDED(xrGetInstanceProperties(instance_, &properties))) {
    Log("runtime %s %u.%u.%u", properties.runtimeName,
        XR_VERSION_MAJOR(properties.runtimeVersion),
        XR_VERSION_MINOR(properties.runtimeVersion),
        XR_VERSION_PATCH(properties.runtimeVersion));
  }
  if (has_passthrough) passthrough_.Load(instance_);
  return true;
}

bool XrPlayer::TryGetSystem() {
  XrSystemGetInfo info{XR_TYPE_SYSTEM_GET_INFO};
  info.formFactor = XR_FORM_FACTOR_HEAD_MOUNTED_DISPLAY;
  const XrResult result = xrGetSystem(instance_, &info, &system_);
  if (XR_SUCCEEDED(result)) {
    XrSystemProperties properties{XR_TYPE_SYSTEM_PROPERTIES};
    if (XR_SUCCEEDED(xrGetSystemProperties(instance_, system_, &properties))) {
      max_width_ = properties.graphicsProperties.maxSwapchainImageWidth;
      max_height_ = properties.graphicsProperties.maxSwapchainImageHeight;
      Log("headset %s, max image %ux%u", properties.systemName, max_width_,
          max_height_);
    }
    passthrough_.CheckSystem(instance_, system_);
    return true;
  }
  if (result != XR_ERROR_FORM_FACTOR_UNAVAILABLE) {
    Log("xrGetSystem: %d", static_cast<int>(result));
  }
  return false;
}

std::wstring XrPlayer::AudioOutputDevice() {
  if (!has_audio_device_) return {};
  PFN_xrGetAudioOutputDeviceGuidOculus get = nullptr;
  xrGetInstanceProcAddr(instance_, "xrGetAudioOutputDeviceGuidOculus",
                        reinterpret_cast<PFN_xrVoidFunction*>(&get));
  wchar_t buffer[XR_MAX_AUDIO_DEVICE_STR_SIZE_OCULUS] = {};
  if (get == nullptr || XR_FAILED(get(instance_, buffer))) return {};
  buffer[XR_MAX_AUDIO_DEVICE_STR_SIZE_OCULUS - 1] = L'\0';
  return buffer;
}

bool XrPlayer::CreateD3D11Device() {
  // Required before xrCreateSession with a D3D11 binding; names the adapter.
  PFN_xrGetD3D11GraphicsRequirementsKHR requirements_fn = nullptr;
  xrGetInstanceProcAddr(instance_, "xrGetD3D11GraphicsRequirementsKHR",
                        reinterpret_cast<PFN_xrVoidFunction*>(&requirements_fn));
  XrGraphicsRequirementsD3D11KHR requirements{XR_TYPE_GRAPHICS_REQUIREMENTS_D3D11_KHR};
  if (requirements_fn == nullptr ||
      !Succeeded(requirements_fn(instance_, system_, &requirements),
                 "xrGetD3D11GraphicsRequirementsKHR")) {
    return false;
  }
  IDXGIFactory1* factory = nullptr;
  if (FAILED(CreateDXGIFactory1(__uuidof(IDXGIFactory1), reinterpret_cast<void**>(&factory)))) {
    Log("CreateDXGIFactory1 failed");
    return false;
  }
  IDXGIAdapter1* adapter = nullptr;
  for (UINT i = 0; factory->EnumAdapters1(i, &adapter) != DXGI_ERROR_NOT_FOUND; i++) {
    DXGI_ADAPTER_DESC1 desc{};
    adapter->GetDesc1(&desc);
    if (desc.AdapterLuid.LowPart == requirements.adapterLuid.LowPart &&
        desc.AdapterLuid.HighPart == requirements.adapterLuid.HighPart) {
      break;
    }
    adapter->Release();
    adapter = nullptr;
  }
  factory->Release();
  if (adapter == nullptr) {
    Log("the runtime's D3D11 adapter was not found");
    return false;
  }
  const D3D_FEATURE_LEVEL levels[] = {D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0};
  const HRESULT result = D3D11CreateDevice(
      adapter, D3D_DRIVER_TYPE_UNKNOWN, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT, levels,
      static_cast<UINT>(std::size(levels)), D3D11_SDK_VERSION, &d3d_device_, nullptr,
      &d3d_context_);
  adapter->Release();
  if (FAILED(result)) {
    Log("D3D11CreateDevice failed: 0x%08lx", static_cast<unsigned long>(result));
    return false;
  }
  if (d3d_device_->GetFeatureLevel() < requirements.minFeatureLevel) {
    Log("D3D11 feature level below the runtime's minimum");
    return false;
  }
  return true;
}

void XrPlayer::PreloadSystemVulkan() {
  // A runtime that composites with Vulkan (Meta XR Simulator) loads
  // "vulkan-1.dll" by name, which finds the dev-build loader next to the app
  // (shipped with the WebGPU/LiteRT plugins) and crashes in the driver.
  // Loading Windows' own loader first makes that name resolve to it.
  wchar_t path[MAX_PATH];
  const UINT length = GetSystemDirectoryW(path, MAX_PATH);
  if (length == 0 || length > MAX_PATH - 16) return;
  wcscat_s(path, L"\\vulkan-1.dll");
  if (LoadLibraryExW(path, nullptr, LOAD_WITH_ALTERED_SEARCH_PATH) == nullptr) {
    Log("no system vulkan-1.dll (%lu)", GetLastError());
  }
}

bool XrPlayer::CreateSession(const GlContext& gl) {
  gl_ = &gl.gl();
  XrGraphicsBindingOpenGLWin32KHR gl_binding{XR_TYPE_GRAPHICS_BINDING_OPENGL_WIN32_KHR};
  XrGraphicsBindingD3D11KHR d3d11_binding{XR_TYPE_GRAPHICS_BINDING_D3D11_KHR};
  XrSessionCreateInfo info{XR_TYPE_SESSION_CREATE_INFO};
  if (d3d11_) {
    if (!CreateD3D11Device()) return false;
    d3d11_binding.device = d3d_device_;
    info.next = &d3d11_binding;
  } else {
    // Required before xrCreateSession with an OpenGL binding.
    PFN_xrGetOpenGLGraphicsRequirementsKHR requirements_fn = nullptr;
    xrGetInstanceProcAddr(instance_, "xrGetOpenGLGraphicsRequirementsKHR",
                          reinterpret_cast<PFN_xrVoidFunction*>(&requirements_fn));
    XrGraphicsRequirementsOpenGLKHR requirements{
        XR_TYPE_GRAPHICS_REQUIREMENTS_OPENGL_KHR};
    if (requirements_fn == nullptr ||
        !Succeeded(requirements_fn(instance_, system_, &requirements),
                   "xrGetOpenGLGraphicsRequirementsKHR")) {
      return false;
    }
    gl_binding.hDC = gl.dc();
    gl_binding.hGLRC = gl.context();
    info.next = &gl_binding;
  }
  info.systemId = system_;
  if (!Succeeded(xrCreateSession(instance_, &info, &session_), "xrCreateSession")) {
    return false;
  }
  if (d3d11_) {
    // Needs the GL context current, which it is for the whole session.
    interop_device_ = interop_.OpenDevice(d3d_device_);
    if (interop_device_ == nullptr) {
      Log("wglDXOpenDeviceNV failed: %lu", GetLastError());
      return false;
    }
  }

  uint32_t count = 0;
  xrEnumerateSwapchainFormats(session_, 0, &count, nullptr);
  std::vector<int64_t> formats(count);
  xrEnumerateSwapchainFormats(session_, count, &count, formats.data());
  // sRGB first, then plain RGBA8.
  const int64_t wanted[2] = {
      d3d11_ ? DXGI_FORMAT_R8G8B8A8_UNORM_SRGB : CBGL_SRGB8_ALPHA8,
      d3d11_ ? DXGI_FORMAT_R8G8B8A8_UNORM : CBGL_RGBA8};
  for (int i = 0; i < 2 && format_ == 0; i++) {
    for (int64_t format : formats) {
      if (format == wanted[i] && format_ == 0) {
        format_ = format;
        srgb_ = i == 0;
      }
    }
  }
  if (format_ == 0) {
    Log("no RGBA8 swapchain format");
    return false;
  }
  Log("swapchain format 0x%llx", static_cast<long long>(format_));

  // LOCAL: origin at the head pose when the session starts, so the screen
  // and the sphere's centre are where the user is looking.
  XrReferenceSpaceCreateInfo space_info{XR_TYPE_REFERENCE_SPACE_CREATE_INFO};
  space_info.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_LOCAL;
  space_info.poseInReferenceSpace.orientation.w = 1.0f;
  if (!Succeeded(xrCreateReferenceSpace(session_, &space_info, &local_space_),
                 "xrCreateReferenceSpace")) {
    return false;
  }
  space_ = local_space_;
  XrReferenceSpaceCreateInfo view_info{XR_TYPE_REFERENCE_SPACE_CREATE_INFO};
  view_info.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_VIEW;
  view_info.poseInReferenceSpace.orientation.w = 1.0f;
  if (XR_FAILED(xrCreateReferenceSpace(session_, &view_info, &view_space_))) {
    view_space_ = XR_NULL_HANDLE;  // no recentering, nothing else
  }
  XrReferenceSpaceCreateInfo floor_info{XR_TYPE_REFERENCE_SPACE_CREATE_INFO};
  floor_info.referenceSpaceType =
      has_local_floor_ ? XR_REFERENCE_SPACE_TYPE_LOCAL_FLOOR_EXT : XR_REFERENCE_SPACE_TYPE_STAGE;
  floor_info.poseInReferenceSpace.orientation.w = 1.0f;
  if (XR_FAILED(xrCreateReferenceSpace(session_, &floor_info, &floor_space_))) {
    floor_space_ = XR_NULL_HANDLE;
  }
  gl_->GenFramebuffers(1, &draw_fbo_);
  gl_->GenFramebuffers(1, &read_fbo_);
  return CreateActions();
}

XrPath XrPlayer::Path(const char* text) {
  XrPath path = XR_NULL_PATH;
  xrStringToPath(instance_, text, &path);
  return path;
}

XrAction XrPlayer::CreateAction(const char* name, const char* localized,
                                XrActionType type, bool per_hand) {
  XrActionCreateInfo info{XR_TYPE_ACTION_CREATE_INFO};
  info.actionType = type;
  if (per_hand) {
    info.countSubactionPaths = 2;
    info.subactionPaths = hands_;
  }
  std::strncpy(info.actionName, name, XR_MAX_ACTION_NAME_SIZE - 1);
  std::strncpy(info.localizedActionName, localized,
               XR_MAX_LOCALIZED_ACTION_NAME_SIZE - 1);
  XrAction action = XR_NULL_HANDLE;
  Succeeded(xrCreateAction(action_set_, &info, &action), name);
  return action;
}

bool XrPlayer::CreateActions() {
  XrActionSetCreateInfo info{XR_TYPE_ACTION_SET_CREATE_INFO};
  std::strncpy(info.actionSetName, "playback", XR_MAX_ACTION_SET_NAME_SIZE - 1);
  std::strncpy(info.localizedActionSetName, "Playback",
               XR_MAX_LOCALIZED_ACTION_SET_NAME_SIZE - 1);
  if (!Succeeded(xrCreateActionSet(instance_, &info, &action_set_),
                 "xrCreateActionSet")) {
    return false;
  }
  hands_[0] = Path("/user/hand/left");
  hands_[1] = Path("/user/hand/right");
  toggle_play_ = CreateAction("toggle_play", "Play or pause", XR_ACTION_TYPE_BOOLEAN_INPUT);
  back_ = CreateAction("back", "Go back", XR_ACTION_TYPE_BOOLEAN_INPUT);
  exit_ = CreateAction("exit", "Exit", XR_ACTION_TYPE_BOOLEAN_INPUT);
  recenter_ = CreateAction("recenter", "Menu (hold: recenter)", XR_ACTION_TYPE_BOOLEAN_INPUT);
  cycle_stereo_ = CreateAction("cycle_stereo", "Change 3D mode", XR_ACTION_TYPE_BOOLEAN_INPUT);
  // Per hand: the pointing hand clicks, scrolls and seeks; the other one's
  // stick moves the screen.
  stick_ = CreateAction("stick", "Scroll, seek, move the screen",
                        XR_ACTION_TYPE_VECTOR2F_INPUT, true);
  select_ = CreateAction("select", "Click", XR_ACTION_TYPE_BOOLEAN_INPUT, true);
  menu_ = CreateAction("context_menu", "Right-click", XR_ACTION_TYPE_BOOLEAN_INPUT, true);
  aim_ = CreateAction("aim", "Point", XR_ACTION_TYPE_POSE_INPUT, true);

  // Same buttons as the Quest player, plus pointing and clicking.
  const std::vector<XrActionSuggestedBinding> bindings = {
      {select_, Path("/user/hand/left/input/trigger/value")},
      {select_, Path("/user/hand/right/input/trigger/value")},
      {menu_, Path("/user/hand/left/input/squeeze/value")},
      {menu_, Path("/user/hand/right/input/squeeze/value")},
      {aim_, Path("/user/hand/left/input/aim/pose")},
      {aim_, Path("/user/hand/right/input/aim/pose")},
      {toggle_play_, Path("/user/hand/right/input/a/click")},
      {toggle_play_, Path("/user/hand/left/input/x/click")},
      {back_, Path("/user/hand/right/input/b/click")},
      {exit_, Path("/user/hand/left/input/y/click")},
      {recenter_, Path("/user/hand/left/input/menu/click")},
      {stick_, Path("/user/hand/right/input/thumbstick")},
      {stick_, Path("/user/hand/left/input/thumbstick")},
      {cycle_stereo_, Path("/user/hand/right/input/thumbstick/click")},
      {cycle_stereo_, Path("/user/hand/left/input/thumbstick/click")},
  };
  XrInteractionProfileSuggestedBinding suggested{
      XR_TYPE_INTERACTION_PROFILE_SUGGESTED_BINDING};
  suggested.interactionProfile = Path("/interaction_profiles/oculus/touch_controller");
  suggested.suggestedBindings = bindings.data();
  suggested.countSuggestedBindings = static_cast<uint32_t>(bindings.size());
  Succeeded(xrSuggestInteractionProfileBindings(instance_, &suggested),
            "xrSuggestInteractionProfileBindings");

  XrSessionActionSetsAttachInfo attach{XR_TYPE_SESSION_ACTION_SETS_ATTACH_INFO};
  attach.countActionSets = 1;
  attach.actionSets = &action_set_;
  if (!Succeeded(xrAttachSessionActionSets(session_, &attach),
                 "xrAttachSessionActionSets")) {
    return false;
  }
  for (int hand = 0; hand < 2; hand++) {
    XrActionSpaceCreateInfo space_info{XR_TYPE_ACTION_SPACE_CREATE_INFO};
    space_info.action = aim_;
    space_info.subactionPath = hands_[hand];
    space_info.poseInActionSpace.orientation.w = 1.0f;
    Succeeded(xrCreateActionSpace(session_, &space_info, &aim_spaces_[hand]),
              "xrCreateActionSpace");
  }
  return true;
}

bool XrPlayer::PollEvents() {
  XrEventDataBuffer event{XR_TYPE_EVENT_DATA_BUFFER};
  while (xrPollEvent(instance_, &event) == XR_SUCCESS) {
    if (event.type == XR_TYPE_EVENT_DATA_INSTANCE_LOSS_PENDING) ended_ = true;
    if (event.type == XR_TYPE_EVENT_DATA_PASSTHROUGH_STATE_CHANGED_FB) {
      passthrough_.StateChanged(
          reinterpret_cast<const XrEventDataPassthroughStateChangedFB*>(&event)->flags);
    }
    if (event.type == XR_TYPE_EVENT_DATA_REFERENCE_SPACE_CHANGE_PENDING) {
      const auto* change = reinterpret_cast<XrEventDataReferenceSpaceChangePending*>(&event);
      // The system recentered (Meta button held): LOCAL already moved there,
      // so an origin of our own would be applied a second time.
      if (change->referenceSpaceType == XR_REFERENCE_SPACE_TYPE_LOCAL) {
        Log("system recenter");
        DropRecenter();
      }
      floor_known_ = false;
    }
    if (event.type == XR_TYPE_EVENT_DATA_SESSION_STATE_CHANGED) {
      state_ = reinterpret_cast<XrEventDataSessionStateChanged*>(&event)->state;
      Log("session state %d", static_cast<int>(state_));
      if (state_ == XR_SESSION_STATE_READY) {
        XrSessionBeginInfo begin{XR_TYPE_SESSION_BEGIN_INFO};
        begin.primaryViewConfigurationType = XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO;
        running_ = Succeeded(xrBeginSession(session_, &begin), "xrBeginSession");
      } else if (state_ == XR_SESSION_STATE_STOPPING) {
        xrEndSession(session_);
        running_ = false;
      } else if (state_ == XR_SESSION_STATE_EXITING ||
                 state_ == XR_SESSION_STATE_LOSS_PENDING) {
        ended_ = true;
      }
    }
    event = XrEventDataBuffer{XR_TYPE_EVENT_DATA_BUFFER};
  }
  return !ended_;
}

bool XrPlayer::Pressed(XrAction action) {
  XrActionStateGetInfo info{XR_TYPE_ACTION_STATE_GET_INFO};
  info.action = action;
  XrActionStateBoolean state{XR_TYPE_ACTION_STATE_BOOLEAN};
  if (XR_FAILED(xrGetActionStateBoolean(session_, &info, &state))) return false;
  return state.isActive && state.changedSinceLastSync && state.currentState;
}

bool XrPlayer::Held(XrAction action) {
  XrActionStateGetInfo info{XR_TYPE_ACTION_STATE_GET_INFO};
  info.action = action;
  XrActionStateBoolean state{XR_TYPE_ACTION_STATE_BOOLEAN};
  if (XR_FAILED(xrGetActionStateBoolean(session_, &info, &state))) return false;
  return state.isActive && state.currentState;
}

void XrPlayer::RequestExit() {
  if (session_ != XR_NULL_HANDLE && running_) {
    xrRequestExitSession(session_);
  } else {
    ended_ = true;
  }
}

void XrPlayer::Destroy() {
  if (running_ && session_ != XR_NULL_HANDLE) {
    xrEndSession(session_);
    running_ = false;
  }
  passthrough_.Destroy();
  DestroySwapchains();
  FreeSwapchain(&panel_);
  for (Overlay& overlay : overlays_) FreeSwapchain(&overlay.swapchain);
  for (EyeSwapchain& eye : scene_) FreeSwapchain(&eye);
  if (floor_space_ != XR_NULL_HANDLE) xrDestroySpace(floor_space_);
  floor_space_ = XR_NULL_HANDLE;
  for (XrSpace& aim_space : aim_spaces_) {
    if (aim_space != XR_NULL_HANDLE) xrDestroySpace(aim_space);
    aim_space = XR_NULL_HANDLE;
  }
  if (draw_fbo_ != 0 && gl_ != nullptr) gl_->DeleteFramebuffers(1, &draw_fbo_);
  if (read_fbo_ != 0 && gl_ != nullptr) gl_->DeleteFramebuffers(1, &read_fbo_);
  draw_fbo_ = 0;
  read_fbo_ = 0;
  if (action_set_ != XR_NULL_HANDLE) xrDestroyActionSet(action_set_);
  DropRecenter();
  if (view_space_ != XR_NULL_HANDLE) xrDestroySpace(view_space_);
  if (local_space_ != XR_NULL_HANDLE) xrDestroySpace(local_space_);
  view_space_ = XR_NULL_HANDLE;
  local_space_ = XR_NULL_HANDLE;
  if (session_ != XR_NULL_HANDLE) xrDestroySession(session_);
  // After the session, which uses the device.
  if (interop_device_ != nullptr) interop_.CloseDevice(interop_device_);
  interop_device_ = nullptr;
  if (d3d_context_ != nullptr) d3d_context_->Release();
  if (d3d_device_ != nullptr) d3d_device_->Release();
  d3d_context_ = nullptr;
  d3d_device_ = nullptr;
  if (instance_ != XR_NULL_HANDLE) xrDestroyInstance(instance_);
  action_set_ = XR_NULL_HANDLE;
  space_ = XR_NULL_HANDLE;
  session_ = XR_NULL_HANDLE;
  instance_ = XR_NULL_HANDLE;
}

}  // namespace cbvr
