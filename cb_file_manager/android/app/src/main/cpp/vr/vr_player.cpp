// Immersive video player for Meta Quest (Horizon OS), built only for the Quest
// build (-DCB_QUEST=ON). See docs/features/13-meta-quest.md.
//
// The player renders nothing itself. ExoPlayer (VrVideoActivity.kt) decodes
// into an Android Surface that the OpenXR runtime created
// (XR_KHR_android_surface_swapchain), and the compositor maps that surface
// onto a sphere (XR_KHR_composition_layer_equirect2) for 180/360 video, or onto
// one quad per eye for flat 3D/2D video. This loop only owns the session,
// submits layers each frame and turns controller input into player commands.

#include <jni.h>

#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <android/log.h>

#define XR_USE_PLATFORM_ANDROID
#define XR_USE_GRAPHICS_API_OPENGL_ES
#include <openxr/openxr.h>
#include <openxr/openxr_platform.h>

#include <atomic>
#include <cstdarg>
#include <chrono>
#include <cmath>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#define LOG_TAG "CbVrPlayer"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

constexpr float kPi = 3.14159265358979323846f;

// --- Device-verification knobs (docs/features/13-meta-quest.md checklist) ---
// Yaw added to the equirect sphere, in radians around +Y. 0 assumes the
// runtime maps the image centre to -Z (straight ahead at session start).
constexpr float kEquirectYawOffset = 0.0f;
// Equirect sphere radius in metres. 0 or +inf mean "infinite" by the spec; a
// large finite radius is used in case a runtime treats 0 differently.
constexpr float kEquirectRadius = 50.0f;
// Virtual screen for flat video: distance and width in metres.
constexpr float kScreenDistance = 2.6f;
constexpr float kScreenWidth = 3.2f;

// Must match VrVideoActivity.kt.
enum Projection : int { kFlat = 0, kEquirect180 = 1, kEquirect360 = 2 };
enum Stereo : int { kMono = 0, kSideBySide = 1, kTopBottom = 2 };
enum InputEvent : int {
  kTogglePlay = 1,
  kExit = 2,
  kSeekForward = 3,
  kSeekBack = 4,
  kCycleStereo = 5,
};

JavaVM* g_vm = nullptr;

bool Succeeded(XrResult result, const char* what) {
  if (XR_SUCCEEDED(result)) return true;
  LOGE("%s failed: %d", what, static_cast<int>(result));
  return false;
}

XrPosef IdentityPose() {
  XrPosef pose{};
  pose.orientation.w = 1.0f;
  return pose;
}

XrQuaternionf YawQuaternion(float yaw) {
  XrQuaternionf q{};
  q.y = std::sin(yaw * 0.5f);
  q.w = std::cos(yaw * 0.5f);
  return q;
}

class Player {
 public:
  explicit Player(jobject activity) : activity_(activity) {}

  void Start() { thread_ = std::thread([this] { Run(); }); }

  // Called from the UI thread in Activity.onDestroy; the activity has already
  // released ExoPlayer, so the loop may stop the session without waiting on it.
  void Stop() {
    quit_.store(true);
    if (thread_.joinable()) thread_.join();
  }

  void SetVideo(int width, int height, float displayAspect) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (width <= 0 || height <= 0) return;
    video_width_ = width;
    video_height_ = height;
    display_aspect_ = displayAspect > 0 ? displayAspect
                                        : static_cast<float>(width) / height;
    video_requested_ = true;
    layers_dirty_ = true;
  }

  void SetLayout(int projection, int stereo) {
    std::lock_guard<std::mutex> lock(mutex_);
    projection_ = projection;
    stereo_ = stereo;
    layers_dirty_ = true;
  }

  jobject activity() const { return activity_; }

 private:
  // ---------------------------------------------------------------- JNI ---
  void CallActivity(const char* name, const char* signature, ...) {
    if (env_ == nullptr) return;
    jclass cls = env_->GetObjectClass(activity_);
    jmethodID method = env_->GetMethodID(cls, name, signature);
    env_->DeleteLocalRef(cls);
    if (method == nullptr) {
      env_->ExceptionClear();
      LOGE("missing callback %s%s", name, signature);
      return;
    }
    va_list args;
    va_start(args, signature);
    env_->CallVoidMethodV(activity_, method, args);
    va_end(args);
    if (env_->ExceptionCheck()) {
      env_->ExceptionDescribe();
      env_->ExceptionClear();
    }
  }

  void SendInput(InputEvent event) {
    CallActivity("onXrInput", "(I)V", static_cast<jint>(event));
  }

  // ------------------------------------------------------------- set-up ---
  bool InitLoader() {
    PFN_xrInitializeLoaderKHR initialize = nullptr;
    if (!Succeeded(xrGetInstanceProcAddr(
                       XR_NULL_HANDLE, "xrInitializeLoaderKHR",
                       reinterpret_cast<PFN_xrVoidFunction*>(&initialize)),
                   "xrGetInstanceProcAddr(xrInitializeLoaderKHR)") ||
        initialize == nullptr) {
      return false;
    }
    XrLoaderInitInfoAndroidKHR info{XR_TYPE_LOADER_INIT_INFO_ANDROID_KHR};
    info.applicationVM = g_vm;
    info.applicationContext = activity_;
    return Succeeded(
        initialize(reinterpret_cast<const XrLoaderInitInfoBaseHeaderKHR*>(&info)),
        "xrInitializeLoaderKHR");
  }

  bool CreateInstance() {
    uint32_t count = 0;
    xrEnumerateInstanceExtensionProperties(nullptr, 0, &count, nullptr);
    std::vector<XrExtensionProperties> available(
        count, XrExtensionProperties{XR_TYPE_EXTENSION_PROPERTIES});
    xrEnumerateInstanceExtensionProperties(nullptr, count, &count,
                                           available.data());
    auto has = [&](const char* name) {
      for (const auto& ext : available) {
        if (std::strcmp(ext.extensionName, name) == 0) return true;
      }
      return false;
    };

    std::vector<const char*> extensions = {
        XR_KHR_ANDROID_CREATE_INSTANCE_EXTENSION_NAME,
        XR_KHR_OPENGL_ES_ENABLE_EXTENSION_NAME,
        XR_KHR_ANDROID_SURFACE_SWAPCHAIN_EXTENSION_NAME,
    };
    for (const char* required : extensions) {
      if (!has(required)) {
        LOGE("runtime lacks required extension %s", required);
        return false;
      }
    }
    has_equirect2_ = has(XR_KHR_COMPOSITION_LAYER_EQUIRECT2_EXTENSION_NAME);
    if (has_equirect2_) {
      extensions.push_back(XR_KHR_COMPOSITION_LAYER_EQUIRECT2_EXTENSION_NAME);
    } else {
      LOGE("no equirect2 layer: 180/360 video falls back to a flat screen");
    }

    XrInstanceCreateInfoAndroidKHR android{
        XR_TYPE_INSTANCE_CREATE_INFO_ANDROID_KHR};
    android.applicationVM = g_vm;
    android.applicationActivity = activity_;

    XrInstanceCreateInfo info{XR_TYPE_INSTANCE_CREATE_INFO};
    info.next = &android;
    std::strncpy(info.applicationInfo.applicationName, "CB File Hub VR",
                 XR_MAX_APPLICATION_NAME_SIZE - 1);
    info.applicationInfo.applicationVersion = 1;
    std::strncpy(info.applicationInfo.engineName, "cb_vr_player",
                 XR_MAX_ENGINE_NAME_SIZE - 1);
    info.applicationInfo.engineVersion = 1;
    info.applicationInfo.apiVersion = XR_API_VERSION_1_0;
    info.enabledExtensionCount = static_cast<uint32_t>(extensions.size());
    info.enabledExtensionNames = extensions.data();
    if (!Succeeded(xrCreateInstance(&info, &instance_), "xrCreateInstance")) {
      return false;
    }

    xrGetInstanceProcAddr(
        instance_, "xrCreateSwapchainAndroidSurfaceKHR",
        reinterpret_cast<PFN_xrVoidFunction*>(&create_surface_swapchain_));
    return create_surface_swapchain_ != nullptr;
  }

  bool CreateEgl() {
    display_ = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    if (display_ == EGL_NO_DISPLAY || !eglInitialize(display_, nullptr, nullptr)) {
      LOGE("eglInitialize failed");
      return false;
    }
    const EGLint config_attributes[] = {
        EGL_RED_SIZE,   8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT_KHR,
        EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_NONE};
    EGLint count = 0;
    if (!eglChooseConfig(display_, config_attributes, &config_, 1, &count) ||
        count == 0) {
      LOGE("eglChooseConfig failed");
      return false;
    }
    const EGLint context_attributes[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
    context_ = eglCreateContext(display_, config_, EGL_NO_CONTEXT,
                                context_attributes);
    const EGLint surface_attributes[] = {EGL_WIDTH, 16, EGL_HEIGHT, 16, EGL_NONE};
    pbuffer_ = eglCreatePbufferSurface(display_, config_, surface_attributes);
    if (context_ == EGL_NO_CONTEXT || pbuffer_ == EGL_NO_SURFACE ||
        !eglMakeCurrent(display_, pbuffer_, pbuffer_, context_)) {
      LOGE("EGL context creation failed");
      return false;
    }
    return true;
  }

  bool CreateSession() {
    XrSystemGetInfo system_info{XR_TYPE_SYSTEM_GET_INFO};
    system_info.formFactor = XR_FORM_FACTOR_HEAD_MOUNTED_DISPLAY;
    if (!Succeeded(xrGetSystem(instance_, &system_info, &system_), "xrGetSystem")) {
      return false;
    }

    // Required before xrCreateSession with an OpenGL ES binding.
    PFN_xrGetOpenGLESGraphicsRequirementsKHR requirements_fn = nullptr;
    xrGetInstanceProcAddr(
        instance_, "xrGetOpenGLESGraphicsRequirementsKHR",
        reinterpret_cast<PFN_xrVoidFunction*>(&requirements_fn));
    if (requirements_fn == nullptr) return false;
    XrGraphicsRequirementsOpenGLESKHR requirements{
        XR_TYPE_GRAPHICS_REQUIREMENTS_OPENGL_ES_KHR};
    if (!Succeeded(requirements_fn(instance_, system_, &requirements),
                   "xrGetOpenGLESGraphicsRequirementsKHR")) {
      return false;
    }

    if (!CreateEgl()) return false;

    XrGraphicsBindingOpenGLESAndroidKHR binding{
        XR_TYPE_GRAPHICS_BINDING_OPENGL_ES_ANDROID_KHR};
    binding.display = display_;
    binding.config = config_;
    binding.context = context_;

    XrSessionCreateInfo info{XR_TYPE_SESSION_CREATE_INFO};
    info.next = &binding;
    info.systemId = system_;
    if (!Succeeded(xrCreateSession(instance_, &info, &session_), "xrCreateSession")) {
      return false;
    }

    // LOCAL: origin at the head pose when the session starts, so the screen
    // and the sphere's centre line up with where the user is looking.
    XrReferenceSpaceCreateInfo space_info{XR_TYPE_REFERENCE_SPACE_CREATE_INFO};
    space_info.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_LOCAL;
    space_info.poseInReferenceSpace = IdentityPose();
    return Succeeded(xrCreateReferenceSpace(session_, &space_info, &space_),
                     "xrCreateReferenceSpace");
  }

  XrPath Path(const char* text) {
    XrPath path = XR_NULL_PATH;
    xrStringToPath(instance_, text, &path);
    return path;
  }

  XrAction CreateAction(const char* name, const char* localized,
                        XrActionType type) {
    XrActionCreateInfo info{XR_TYPE_ACTION_CREATE_INFO};
    info.actionType = type;
    std::strncpy(info.actionName, name, XR_MAX_ACTION_NAME_SIZE - 1);
    std::strncpy(info.localizedActionName, localized,
                 XR_MAX_LOCALIZED_ACTION_NAME_SIZE - 1);
    XrAction action = XR_NULL_HANDLE;
    Succeeded(xrCreateAction(action_set_, &info, &action), name);
    return action;
  }

  void Suggest(const char* profile,
               const std::vector<XrActionSuggestedBinding>& bindings) {
    XrInteractionProfileSuggestedBinding suggested{
        XR_TYPE_INTERACTION_PROFILE_SUGGESTED_BINDING};
    suggested.interactionProfile = Path(profile);
    suggested.suggestedBindings = bindings.data();
    suggested.countSuggestedBindings = static_cast<uint32_t>(bindings.size());
    Succeeded(xrSuggestInteractionProfileBindings(instance_, &suggested), profile);
  }

  bool CreateActions() {
    XrActionSetCreateInfo info{XR_TYPE_ACTION_SET_CREATE_INFO};
    std::strncpy(info.actionSetName, "playback", XR_MAX_ACTION_SET_NAME_SIZE - 1);
    std::strncpy(info.localizedActionSetName, "Playback",
                 XR_MAX_LOCALIZED_ACTION_SET_NAME_SIZE - 1);
    if (!Succeeded(xrCreateActionSet(instance_, &info, &action_set_),
                   "xrCreateActionSet")) {
      return false;
    }
    toggle_play_ = CreateAction("toggle_play", "Play or pause",
                                XR_ACTION_TYPE_BOOLEAN_INPUT);
    exit_ = CreateAction("exit", "Exit", XR_ACTION_TYPE_BOOLEAN_INPUT);
    seek_ = CreateAction("seek", "Seek", XR_ACTION_TYPE_VECTOR2F_INPUT);
    cycle_stereo_ = CreateAction("cycle_stereo", "Change 3D mode",
                                 XR_ACTION_TYPE_BOOLEAN_INPUT);

    // Quest 3 Touch Plus controllers are served through this profile too.
    Suggest("/interaction_profiles/oculus/touch_controller",
            {
                {toggle_play_, Path("/user/hand/right/input/a/click")},
                {toggle_play_, Path("/user/hand/left/input/x/click")},
                {exit_, Path("/user/hand/right/input/b/click")},
                {exit_, Path("/user/hand/left/input/y/click")},
                {exit_, Path("/user/hand/left/input/menu/click")},
                {seek_, Path("/user/hand/right/input/thumbstick")},
                {seek_, Path("/user/hand/left/input/thumbstick")},
                {cycle_stereo_, Path("/user/hand/right/input/thumbstick/click")},
                {cycle_stereo_, Path("/user/hand/left/input/thumbstick/click")},
            });
    // Tracked hands: pinch selects, the left-hand menu gesture exits.
    Suggest("/interaction_profiles/khr/simple_controller",
            {
                {toggle_play_, Path("/user/hand/right/input/select/click")},
                {toggle_play_, Path("/user/hand/left/input/select/click")},
                {exit_, Path("/user/hand/left/input/menu/click")},
            });

    XrSessionActionSetsAttachInfo attach{XR_TYPE_SESSION_ACTION_SETS_ATTACH_INFO};
    attach.countActionSets = 1;
    attach.actionSets = &action_set_;
    return Succeeded(xrAttachSessionActionSets(session_, &attach),
                     "xrAttachSessionActionSets");
  }

  // ------------------------------------------------------ video surface ---
  void MaybeCreateVideoSwapchain() {
    if (video_swapchain_ != XR_NULL_HANDLE) return;
    int width;
    int height;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (!video_requested_) return;
      width = video_width_;
      height = video_height_;
    }

    // The surface extension requires format, sampleCount, faceCount,
    // arraySize and mipCount to be 0 (equirect2's faceCount == 1 rule is
    // the checklist item to watch if xrEndFrame reports a validation error).
    XrSwapchainCreateInfo info{XR_TYPE_SWAPCHAIN_CREATE_INFO};
    info.usageFlags =
        XR_SWAPCHAIN_USAGE_SAMPLED_BIT | XR_SWAPCHAIN_USAGE_COLOR_ATTACHMENT_BIT;
    info.width = static_cast<uint32_t>(width);
    info.height = static_cast<uint32_t>(height);
    jobject surface = nullptr;
    if (!Succeeded(create_surface_swapchain_(session_, &info, &video_swapchain_,
                                             &surface),
                   "xrCreateSwapchainAndroidSurfaceKHR") ||
        surface == nullptr) {
      video_swapchain_ = XR_NULL_HANDLE;
      std::lock_guard<std::mutex> lock(mutex_);
      video_requested_ = false;  // do not retry every frame
      return;
    }
    // The spec leaves the reference kind open; keep our own global one.
    video_surface_ = env_->NewGlobalRef(surface);
    swapchain_width_ = width;
    swapchain_height_ = height;
    LOGI("video surface %dx%d", width, height);
    CallActivity("onXrVideoSurface", "(Landroid/view/Surface;)V", video_surface_);
  }

  void DestroyVideoSwapchain() {
    if (video_swapchain_ != XR_NULL_HANDLE) {
      xrDestroySwapchain(video_swapchain_);
      video_swapchain_ = XR_NULL_HANDLE;
      layers_dirty_ = true;
    }
    if (video_surface_ != nullptr) {
      env_->DeleteGlobalRef(video_surface_);
      video_surface_ = nullptr;
    }
  }

  // ------------------------------------------------------------- events ---
  void HandleStateChange(XrSessionState state) {
    session_state_ = state;
    switch (state) {
      case XR_SESSION_STATE_READY: {
        XrSessionBeginInfo begin{XR_TYPE_SESSION_BEGIN_INFO};
        begin.primaryViewConfigurationType =
            XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO;
        running_ = Succeeded(xrBeginSession(session_, &begin), "xrBeginSession");
        break;
      }
      case XR_SESSION_STATE_STOPPING:
        // Nothing may write into the surface past this point: the activity
        // detaches ExoPlayer before this call returns.
        CallActivity("onXrSessionStopping", "()V");
        DestroyVideoSwapchain();
        xrEndSession(session_);
        running_ = false;
        break;
      case XR_SESSION_STATE_EXITING:
      case XR_SESSION_STATE_LOSS_PENDING:
        exit_loop_ = true;
        break;
      default:
        break;
    }
  }

  void PollEvents() {
    // xrPollEvent writes the payload. Reset only the two input fields.
    auto& event = event_buffer_;
    for (;;) {
      event.type = XR_TYPE_EVENT_DATA_BUFFER;
      event.next = nullptr;
      if (xrPollEvent(instance_, &event) != XR_SUCCESS) break;
      switch (event.type) {
        case XR_TYPE_EVENT_DATA_SESSION_STATE_CHANGED:
          HandleStateChange(
              reinterpret_cast<XrEventDataSessionStateChanged*>(&event)->state);
          break;
        case XR_TYPE_EVENT_DATA_INSTANCE_LOSS_PENDING:
          exit_loop_ = true;
          break;
        default:
          break;
      }
    }
  }

  bool Pressed(XrAction action) {
    XrActionStateGetInfo info{XR_TYPE_ACTION_STATE_GET_INFO};
    info.action = action;
    XrActionStateBoolean state{XR_TYPE_ACTION_STATE_BOOLEAN};
    if (XR_FAILED(xrGetActionStateBoolean(session_, &info, &state))) return false;
    return state.isActive && state.changedSinceLastSync && state.currentState;
  }

  void PollInput() {
    if (session_state_ != XR_SESSION_STATE_FOCUSED) return;
    XrActiveActionSet active{action_set_, XR_NULL_PATH};
    XrActionsSyncInfo sync{XR_TYPE_ACTIONS_SYNC_INFO};
    sync.countActiveActionSets = 1;
    sync.activeActionSets = &active;
    if (XR_FAILED(xrSyncActions(session_, &sync))) return;

    if (Pressed(toggle_play_)) SendInput(kTogglePlay);
    if (Pressed(exit_)) SendInput(kExit);
    if (Pressed(cycle_stereo_)) SendInput(kCycleStereo);

    // Thumbstick flick seeks once, then repeats while held.
    XrActionStateGetInfo info{XR_TYPE_ACTION_STATE_GET_INFO};
    info.action = seek_;
    XrActionStateVector2f stick{XR_TYPE_ACTION_STATE_VECTOR2F};
    if (XR_FAILED(xrGetActionStateVector2f(session_, &info, &stick)) ||
        !stick.isActive) {
      return;
    }
    const float x = stick.currentState.x;
    const auto now = std::chrono::steady_clock::now();
    if (std::fabs(x) < 0.3f) {
      seek_held_ = false;
    } else if (std::fabs(x) > 0.7f &&
               (!seek_held_ || now - last_seek_ > std::chrono::milliseconds(400))) {
      seek_held_ = true;
      last_seek_ = now;
      SendInput(x > 0 ? kSeekForward : kSeekBack);
    }
  }

  // -------------------------------------------------------------- frame ---
  XrSwapchainSubImage EyeImage(int eye, int stereo) const {
    XrSwapchainSubImage sub{};
    sub.swapchain = video_swapchain_;
    const int w = swapchain_width_;
    const int h = swapchain_height_;
    switch (stereo) {
      case kSideBySide:
        sub.imageRect = {{eye == 0 ? 0 : w / 2, 0}, {w / 2, h}};
        break;
      case kTopBottom:  // top half = left eye
        sub.imageRect = {{0, eye == 0 ? 0 : h / 2}, {w, h / 2}};
        break;
      default:
        sub.imageRect = {{0, 0}, {w, h}};
        break;
    }
    return sub;
  }

  // Aspect ratio of one eye's picture as it should be displayed. Full-width
  // SBS (>= 3:1) and full-height TB (< 1:1) keep their per-eye proportions;
  // anything else is treated as "half" (squeezed) 3D.
  static float EyeAspect(int stereo, float frame) {
    if (stereo == kSideBySide && frame >= 3.0f) return frame / 2.0f;
    if (stereo == kTopBottom && frame < 1.0f) return frame * 2.0f;
    return frame;
  }

  void RenderFrame() {
    XrFrameWaitInfo wait{XR_TYPE_FRAME_WAIT_INFO};
    XrFrameState frame{XR_TYPE_FRAME_STATE};
    if (!Succeeded(xrWaitFrame(session_, &wait, &frame), "xrWaitFrame")) return;
    XrFrameBeginInfo begin{XR_TYPE_FRAME_BEGIN_INFO};
    if (!Succeeded(xrBeginFrame(session_, &begin), "xrBeginFrame")) return;

    // ExoPlayer updates the contents of the same Surface independently.
    // Only a new swapchain, video size or layout changes the layer descriptors.
    const bool show = frame.shouldRender && video_swapchain_ != XR_NULL_HANDLE;
    if (show && layers_dirty_) {
      std::lock_guard<std::mutex> lock(mutex_);
      const int projection = projection_;
      const int stereo = stereo_;
      const int eyes = stereo == kMono ? 1 : 2;
      const bool sphere = has_equirect2_ && projection != kFlat;
      const float aspect = EyeAspect(stereo, display_aspect_);
      for (int eye = 0; eye < eyes; eye++) {
        const XrEyeVisibility visibility =
            eyes == 1 ? XR_EYE_VISIBILITY_BOTH
                      : (eye == 0 ? XR_EYE_VISIBILITY_LEFT : XR_EYE_VISIBILITY_RIGHT);
        if (sphere) {
          auto& layer = equirect_layers_[eye];
          layer = XrCompositionLayerEquirect2KHR{
              XR_TYPE_COMPOSITION_LAYER_EQUIRECT2_KHR};
          layer.space = space_;
          layer.eyeVisibility = visibility;
          layer.subImage = EyeImage(eye, stereo);
          layer.pose = IdentityPose();
          layer.pose.orientation = YawQuaternion(kEquirectYawOffset);
          layer.radius = kEquirectRadius;
          layer.centralHorizontalAngle =
              projection == kEquirect360 ? 2.0f * kPi : kPi;
          layer.upperVerticalAngle = kPi / 2.0f;
          layer.lowerVerticalAngle = -kPi / 2.0f;
          layers_[eye] = reinterpret_cast<const XrCompositionLayerBaseHeader*>(&layer);
        } else {
          auto& layer = quad_layers_[eye];
          layer = XrCompositionLayerQuad{XR_TYPE_COMPOSITION_LAYER_QUAD};
          layer.space = space_;
          layer.eyeVisibility = visibility;
          layer.subImage = EyeImage(eye, stereo);
          layer.pose = IdentityPose();
          layer.pose.position.z = -kScreenDistance;
          layer.size.width = kScreenWidth;
          layer.size.height = kScreenWidth / aspect;
          layers_[eye] = reinterpret_cast<const XrCompositionLayerBaseHeader*>(&layer);
        }
      }
      layer_count_ = eyes;
      layers_dirty_ = false;
    }

    XrFrameEndInfo end{XR_TYPE_FRAME_END_INFO};
    end.displayTime = frame.predictedDisplayTime;
    end.environmentBlendMode = XR_ENVIRONMENT_BLEND_MODE_OPAQUE;
    end.layerCount = show ? layer_count_ : 0;
    end.layers = show ? layers_ : nullptr;
    Succeeded(xrEndFrame(session_, &end), "xrEndFrame");
  }

  // --------------------------------------------------------------- main ---
  void Run() {
    if (g_vm->AttachCurrentThread(&env_, nullptr) != JNI_OK) {
      LOGE("AttachCurrentThread failed");
      return;
    }
    const bool ready = InitLoader() && CreateInstance() && CreateSession() &&
                       CreateActions();
    if (!ready) {
      LOGE("OpenXR initialisation failed");
      exit_loop_ = true;
    }

    bool exit_requested = false;
    std::chrono::steady_clock::time_point exit_deadline;
    while (!exit_loop_) {
      if (quit_.load()) {
        if (!running_) break;
        if (!exit_requested) {
          exit_requested = true;
          exit_deadline =
              std::chrono::steady_clock::now() + std::chrono::seconds(2);
          xrRequestExitSession(session_);
        } else if (std::chrono::steady_clock::now() > exit_deadline) {
          LOGE("runtime did not end the session in time");
          break;
        }
      }
      PollEvents();
      if (exit_loop_) break;
      if (!running_) {
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
        continue;
      }
      MaybeCreateVideoSwapchain();
      PollInput();
      RenderFrame();
    }

    // The runtime ended the session on its own (system exit, error): let
    // the activity return to the panel.
    if (!quit_.load()) CallActivity("onXrSessionEnded", "()V");
    Shutdown();
    g_vm->DetachCurrentThread();
    env_ = nullptr;
  }

  void Shutdown() {
    if (running_ && session_ != XR_NULL_HANDLE) {
      CallActivity("onXrSessionStopping", "()V");
      DestroyVideoSwapchain();
      xrEndSession(session_);
      running_ = false;
    }
    DestroyVideoSwapchain();
    if (action_set_ != XR_NULL_HANDLE) xrDestroyActionSet(action_set_);
    if (space_ != XR_NULL_HANDLE) xrDestroySpace(space_);
    if (session_ != XR_NULL_HANDLE) xrDestroySession(session_);
    if (instance_ != XR_NULL_HANDLE) xrDestroyInstance(instance_);
    action_set_ = XR_NULL_HANDLE;
    space_ = XR_NULL_HANDLE;
    session_ = XR_NULL_HANDLE;
    instance_ = XR_NULL_HANDLE;
    if (display_ != EGL_NO_DISPLAY) {
      eglMakeCurrent(display_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
      if (pbuffer_ != EGL_NO_SURFACE) eglDestroySurface(display_, pbuffer_);
      if (context_ != EGL_NO_CONTEXT) eglDestroyContext(display_, context_);
      eglTerminate(display_);
      display_ = EGL_NO_DISPLAY;
    }
  }

  jobject activity_;  // global reference, owned by the JNI wrapper
  JNIEnv* env_ = nullptr;
  std::thread thread_;
  std::atomic<bool> quit_{false};

  std::mutex mutex_;
  bool video_requested_ = false;
  int video_width_ = 0;
  int video_height_ = 0;
  float display_aspect_ = 16.0f / 9.0f;
  int projection_ = kEquirect360;
  int stereo_ = kMono;
  std::atomic<bool> layers_dirty_{true};

  XrInstance instance_ = XR_NULL_HANDLE;
  XrSystemId system_ = XR_NULL_SYSTEM_ID;
  XrSession session_ = XR_NULL_HANDLE;
  XrSpace space_ = XR_NULL_HANDLE;
  XrSessionState session_state_ = XR_SESSION_STATE_UNKNOWN;
  XrEventDataBuffer event_buffer_{};
  bool running_ = false;
  bool exit_loop_ = false;
  bool has_equirect2_ = false;
  PFN_xrCreateSwapchainAndroidSurfaceKHR create_surface_swapchain_ = nullptr;

  XrSwapchain video_swapchain_ = XR_NULL_HANDLE;
  jobject video_surface_ = nullptr;
  int swapchain_width_ = 0;
  int swapchain_height_ = 0;
  XrCompositionLayerEquirect2KHR equirect_layers_[2]{};
  XrCompositionLayerQuad quad_layers_[2]{};
  const XrCompositionLayerBaseHeader* layers_[2]{};
  uint32_t layer_count_ = 0;

  XrActionSet action_set_ = XR_NULL_HANDLE;
  XrAction toggle_play_ = XR_NULL_HANDLE;
  XrAction exit_ = XR_NULL_HANDLE;
  XrAction seek_ = XR_NULL_HANDLE;
  XrAction cycle_stereo_ = XR_NULL_HANDLE;
  bool seek_held_ = false;
  std::chrono::steady_clock::time_point last_seek_{};

  EGLDisplay display_ = EGL_NO_DISPLAY;
  EGLConfig config_ = nullptr;
  EGLContext context_ = EGL_NO_CONTEXT;
  EGLSurface pbuffer_ = EGL_NO_SURFACE;
};

Player* FromHandle(jlong handle) { return reinterpret_cast<Player*>(handle); }

}  // namespace

extern "C" {

JNIEXPORT jint JNI_OnLoad(JavaVM* vm, void*) {
  g_vm = vm;
  return JNI_VERSION_1_6;
}

JNIEXPORT jlong JNICALL
Java_com_cbv_filehub_vr_VrVideoActivity_nativeCreate(JNIEnv* env, jobject self) {
  auto* player = new Player(env->NewGlobalRef(self));
  player->Start();
  return reinterpret_cast<jlong>(player);
}

JNIEXPORT void JNICALL Java_com_cbv_filehub_vr_VrVideoActivity_nativeSetVideo(
    JNIEnv*, jobject, jlong handle, jint width, jint height, jfloat aspect) {
  if (handle != 0) FromHandle(handle)->SetVideo(width, height, aspect);
}

JNIEXPORT void JNICALL Java_com_cbv_filehub_vr_VrVideoActivity_nativeSetLayout(
    JNIEnv*, jobject, jlong handle, jint projection, jint stereo) {
  if (handle != 0) FromHandle(handle)->SetLayout(projection, stereo);
}

JNIEXPORT void JNICALL Java_com_cbv_filehub_vr_VrVideoActivity_nativeDestroy(
    JNIEnv* env, jobject, jlong handle) {
  if (handle == 0) return;
  Player* player = FromHandle(handle);
  player->Stop();
  env->DeleteGlobalRef(player->activity());
  delete player;
}

}  // extern "C"
