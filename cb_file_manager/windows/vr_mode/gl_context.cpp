#include "gl_context.h"

#include "common.h"

namespace cbvr {

namespace {

constexpr wchar_t kClassName[] = L"CbVrPlayerGl";

template <typename T>
bool Resolve(const char* name, T* out) {
  *out = reinterpret_cast<T>(GlContext::GetProcAddress(nullptr, name));
  if (*out == nullptr) Log("missing GL function %s", name);
  return *out != nullptr;
}

}  // namespace

GlContext::~GlContext() { Destroy(); }

void* GlContext::GetProcAddress(void*, const char* name) {
  PROC proc = wglGetProcAddress(name);
  // wglGetProcAddress may return these small values instead of null.
  const auto value = reinterpret_cast<intptr_t>(proc);
  if (value == 0 || value == 1 || value == 2 || value == 3 || value == -1) {
    static HMODULE opengl = LoadLibraryW(L"opengl32.dll");
    proc = opengl != nullptr ? ::GetProcAddress(opengl, name) : nullptr;
  }
  return reinterpret_cast<void*>(proc);
}

bool GlContext::Create(HINSTANCE instance) {
  WNDCLASSW window_class{};
  window_class.style = CS_OWNDC;
  window_class.lpfnWndProc = DefWindowProcW;
  window_class.hInstance = instance;
  window_class.lpszClassName = kClassName;
  RegisterClassW(&window_class);
  window_ = CreateWindowExW(0, kClassName, L"", WS_OVERLAPPEDWINDOW, 0, 0, 16,
                            16, nullptr, nullptr, instance, nullptr);
  if (window_ == nullptr) {
    Log("CreateWindow for GL failed: %lu", GetLastError());
    return false;
  }
  dc_ = GetDC(window_);

  PIXELFORMATDESCRIPTOR format{};
  format.nSize = sizeof(format);
  format.nVersion = 1;
  format.dwFlags = PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER;
  format.iPixelType = PFD_TYPE_RGBA;
  format.cColorBits = 32;
  format.iLayerType = PFD_MAIN_PLANE;
  const int index = ChoosePixelFormat(dc_, &format);
  if (index == 0 || !SetPixelFormat(dc_, index, &format)) {
    Log("SetPixelFormat failed: %lu", GetLastError());
    return false;
  }
  // A plain context is a compatibility profile at the driver's newest
  // version, which both libmpv and the OpenXR runtime accept.
  context_ = wglCreateContext(dc_);
  if (context_ == nullptr || !wglMakeCurrent(dc_, context_)) {
    Log("wglCreateContext failed: %lu", GetLastError());
    return false;
  }
  Log("GL %s / %s", reinterpret_cast<const char*>(glGetString(GL_VERSION)),
      reinterpret_cast<const char*>(glGetString(GL_RENDERER)));

  return Resolve("glGenFramebuffers", &gl_.GenFramebuffers) &&
         Resolve("glDeleteFramebuffers", &gl_.DeleteFramebuffers) &&
         Resolve("glBindFramebuffer", &gl_.BindFramebuffer) &&
         Resolve("glFramebufferTexture2D", &gl_.FramebufferTexture2D) &&
         Resolve("glCheckFramebufferStatus", &gl_.CheckFramebufferStatus) &&
         Resolve("glBlitFramebuffer", &gl_.BlitFramebuffer);
}

void GlContext::Destroy() {
  if (context_ != nullptr) {
    wglMakeCurrent(nullptr, nullptr);
    wglDeleteContext(context_);
    context_ = nullptr;
  }
  if (window_ != nullptr) {
    ReleaseDC(window_, dc_);
    DestroyWindow(window_);
    window_ = nullptr;
    dc_ = nullptr;
  }
}

}  // namespace cbvr
