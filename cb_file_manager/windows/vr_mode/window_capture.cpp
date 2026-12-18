#include "window_capture.h"

#include <dwmapi.h>
#include <dxgi.h>
#include <windows.graphics.capture.interop.h>
#include <windows.graphics.directx.direct3d11.interop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Graphics.Capture.h>
#include <winrt/Windows.Graphics.DirectX.Direct3D11.h>

#include "common.h"

namespace cbvr {

namespace {

namespace wgc = winrt::Windows::Graphics::Capture;
namespace wgd = winrt::Windows::Graphics::DirectX;

constexpr GLenum kBgra = 0x80E1;
constexpr GLenum kUnpackRowLength = 0x0CF2;
constexpr GLenum kAccessReadOnly = 0x0000;

struct Interop {
  HANDLE(WINAPI* OpenDevice)(void*) = nullptr;
  BOOL(WINAPI* CloseDevice)(HANDLE) = nullptr;
  HANDLE(WINAPI* RegisterObject)(HANDLE, void*, GLuint, GLenum, GLenum) = nullptr;
  BOOL(WINAPI* UnregisterObject)(HANDLE, HANDLE) = nullptr;
  BOOL(WINAPI* LockObjects)(HANDLE, GLint, HANDLE*) = nullptr;
  BOOL(WINAPI* UnlockObjects)(HANDLE, GLint, HANDLE*) = nullptr;
  bool available() const { return OpenDevice != nullptr && LockObjects != nullptr; }
};

Interop g_interop;

template <typename T>
void Resolve(const char* name, T* out) {
  *out = reinterpret_cast<T>(GlContext::GetProcAddress(nullptr, name));
}

void LoadInterop() {
  Resolve("wglDXOpenDeviceNV", &g_interop.OpenDevice);
  Resolve("wglDXCloseDeviceNV", &g_interop.CloseDevice);
  Resolve("wglDXRegisterObjectNV", &g_interop.RegisterObject);
  Resolve("wglDXUnregisterObjectNV", &g_interop.UnregisterObject);
  Resolve("wglDXLockObjectsNV", &g_interop.LockObjects);
  Resolve("wglDXUnlockObjectsNV", &g_interop.UnlockObjects);
}

template <typename T>
void SafeRelease(T** object) {
  if (*object != nullptr) {
    (*object)->Release();
    *object = nullptr;
  }
}

}  // namespace

struct WindowCapture::WinRt {
  wgd::Direct3D11::IDirect3DDevice device{nullptr};
  wgc::GraphicsCaptureItem item{nullptr};
  wgc::Direct3D11CaptureFramePool pool{nullptr};
  wgc::GraphicsCaptureSession session{nullptr};
  winrt::Windows::Graphics::SizeInt32 size{};
};

WindowCapture::WindowCapture() = default;

WindowCapture::~WindowCapture() { Stop(); }

bool WindowCapture::Start(HWND window, const GlContext& gl) {
  window_ = window;
  gl_ = &gl.gl();
  LoadInterop();
  if (FAILED(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr,
                               D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0,
                               D3D11_SDK_VERSION, &device_, nullptr, &context_))) {
    Log("capture: D3D11CreateDevice failed");
    return false;
  }
  if (g_interop.available()) {
    interop_device_ = g_interop.OpenDevice(device_);
    if (interop_device_ == nullptr) Log("capture: wglDXOpenDeviceNV failed");
  }
  Log("capture: %s", interop_device_ != nullptr ? "GPU interop" : "CPU copy");
  glGenTextures(1, &gl_texture_);

  try {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
  } catch (...) {
    // Already initialised on this thread.
  }
  try {
    winrt_ = std::make_unique<WinRt>();
    IDXGIDevice* dxgi = nullptr;
    device_->QueryInterface(__uuidof(IDXGIDevice), reinterpret_cast<void**>(&dxgi));
    winrt::com_ptr<::IInspectable> inspectable;
    winrt::check_hresult(CreateDirect3D11DeviceFromDXGIDevice(dxgi, inspectable.put()));
    dxgi->Release();
    winrt_->device = inspectable.as<wgd::Direct3D11::IDirect3DDevice>();

    auto interop = winrt::get_activation_factory<wgc::GraphicsCaptureItem,
                                                 IGraphicsCaptureItemInterop>();
    winrt::check_hresult(interop->CreateForWindow(
        window, winrt::guid_of<wgc::GraphicsCaptureItem>(),
        winrt::put_abi(winrt_->item)));
    winrt_->size = winrt_->item.Size();
    try {
      // No yellow border around the app window while it is shown in VR.
      wgc::GraphicsCaptureAccess::RequestAccessAsync(
          wgc::GraphicsCaptureAccessKind::Borderless)
          .get();
    } catch (...) {
    }
    winrt_->pool = wgc::Direct3D11CaptureFramePool::CreateFreeThreaded(
        winrt_->device, wgd::DirectXPixelFormat::B8G8R8A8UIntNormalized, 2,
        winrt_->size);
    winrt_->session = winrt_->pool.CreateCaptureSession(winrt_->item);
    try {
      winrt_->session.IsBorderRequired(false);
    } catch (...) {
    }
    try {
      winrt_->session.IsCursorCaptureEnabled(false);
    } catch (...) {
    }
    winrt_->session.StartCapture();
  } catch (const winrt::hresult_error& error) {
    Log("capture: start failed 0x%08x", static_cast<unsigned>(error.code()));
    return false;
  }
  Log("capture: window %dx%d", winrt_->size.Width, winrt_->size.Height);
  return true;
}

void WindowCapture::Stop() {
  if (winrt_) {
    try {
      if (winrt_->session) winrt_->session.Close();
      if (winrt_->pool) winrt_->pool.Close();
    } catch (...) {
    }
    winrt_.reset();
  }
  ReleaseTarget();
  if (gl_texture_ != 0) glDeleteTextures(1, &gl_texture_);
  gl_texture_ = 0;
  if (interop_device_ != nullptr) g_interop.CloseDevice(interop_device_);
  interop_device_ = nullptr;
  SafeRelease(&context_);
  SafeRelease(&device_);
}

void WindowCapture::ReleaseTarget() {
  if (interop_object_ != nullptr) {
    g_interop.UnregisterObject(interop_device_, interop_object_);
    interop_object_ = nullptr;
  }
  SafeRelease(&target_);
  SafeRelease(&staging_);
  width_ = 0;
  height_ = 0;
}

bool WindowCapture::EnsureTarget(int width, int height) {
  if (width == width_ && height == height_) return true;
  ReleaseTarget();
  D3D11_TEXTURE2D_DESC desc{};
  desc.Width = static_cast<UINT>(width);
  desc.Height = static_cast<UINT>(height);
  desc.MipLevels = 1;
  desc.ArraySize = 1;
  desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
  desc.SampleDesc.Count = 1;
  if (interop_device_ != nullptr) {
    desc.Usage = D3D11_USAGE_DEFAULT;
    desc.BindFlags = D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET;
    if (FAILED(device_->CreateTexture2D(&desc, nullptr, &target_))) return false;
    interop_object_ = g_interop.RegisterObject(interop_device_, target_, gl_texture_,
                                               GL_TEXTURE_2D, kAccessReadOnly);
    if (interop_object_ == nullptr) {
      Log("capture: wglDXRegisterObjectNV failed");
      return false;
    }
  } else {
    desc.Usage = D3D11_USAGE_STAGING;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    if (FAILED(device_->CreateTexture2D(&desc, nullptr, &staging_))) return false;
    glBindTexture(GL_TEXTURE_2D, gl_texture_);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexImage2D(GL_TEXTURE_2D, 0, CBGL_RGBA8, width, height, 0, kBgra,
                 GL_UNSIGNED_BYTE, nullptr);
    glBindTexture(GL_TEXTURE_2D, 0);
  }
  width_ = width;
  height_ = height;
  return true;
}

bool WindowCapture::Poll() {
  if (!winrt_ || !winrt_->pool) return false;
  try {
    wgc::Direct3D11CaptureFrame frame = winrt_->pool.TryGetNextFrame();
    if (!frame) return false;
    const auto size = frame.ContentSize();
    if (size.Width != winrt_->size.Width || size.Height != winrt_->size.Height) {
      // The window was resized: the next frames come at the new size.
      winrt_->size = size;
      winrt_->pool.Recreate(winrt_->device,
                            wgd::DirectXPixelFormat::B8G8R8A8UIntNormalized, 2, size);
    }
    if (size.Width <= 0 || size.Height <= 0 || !EnsureTarget(size.Width, size.Height)) {
      return false;
    }
    auto access = frame.Surface()
                      .as<::Windows::Graphics::DirectX::Direct3D11::
                              IDirect3DDxgiInterfaceAccess>();
    winrt::com_ptr<ID3D11Texture2D> source;
    winrt::check_hresult(access->GetInterface(winrt::guid_of<ID3D11Texture2D>(),
                                              source.put_void()));
    D3D11_BOX box{0, 0, 0, static_cast<UINT>(width_), static_cast<UINT>(height_), 1};
    ID3D11Texture2D* destination = target_ != nullptr ? target_ : staging_;
    context_->CopySubresourceRegion(destination, 0, 0, 0, 0, source.get(), 0, &box);
    if (staging_ != nullptr) {
      D3D11_MAPPED_SUBRESOURCE mapped{};
      if (FAILED(context_->Map(staging_, 0, D3D11_MAP_READ, 0, &mapped))) return false;
      glBindTexture(GL_TEXTURE_2D, gl_texture_);
      glPixelStorei(kUnpackRowLength, static_cast<GLint>(mapped.RowPitch / 4));
      glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, width_, height_, kBgra,
                      GL_UNSIGNED_BYTE, mapped.pData);
      glPixelStorei(kUnpackRowLength, 0);
      glBindTexture(GL_TEXTURE_2D, 0);
      context_->Unmap(staging_, 0);
    } else {
      context_->Flush();
    }
    return true;
  } catch (const winrt::hresult_error& error) {
    Log("capture: frame failed 0x%08x", static_cast<unsigned>(error.code()));
    return false;
  }
}

bool WindowCapture::Lock() {
  if (interop_object_ == nullptr) return staging_ != nullptr;
  return g_interop.LockObjects(interop_device_, 1, &interop_object_) != FALSE;
}

void WindowCapture::Unlock() {
  if (interop_object_ != nullptr) {
    g_interop.UnlockObjects(interop_device_, 1, &interop_object_);
  }
}

POINT WindowCapture::ToClient(double x, double y) const {
  // The capture covers the window's visible frame; Flutter gets client pixels.
  RECT frame{};
  if (FAILED(DwmGetWindowAttribute(window_, DWMWA_EXTENDED_FRAME_BOUNDS, &frame,
                                   sizeof(frame)))) {
    GetWindowRect(window_, &frame);
  }
  POINT origin{0, 0};
  ClientToScreen(window_, &origin);
  return POINT{static_cast<LONG>(frame.left + x - origin.x),
               static_cast<LONG>(frame.top + y - origin.y)};
}

}  // namespace cbvr
