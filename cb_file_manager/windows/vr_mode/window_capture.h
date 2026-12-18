// Captures the app's window with Windows.Graphics.Capture so VR mode can show
// it on a panel in the headset. Frames arrive as D3D11 textures; they reach
// the OpenGL context through WGL_NV_DX_interop2 or, without it, through a CPU
// copy. Windows only sends a frame when the window content changes.

#pragma once

#include <windows.h>

#include <d3d11.h>

#include <memory>

#include "gl_context.h"

namespace cbvr {

class WindowCapture {
 public:
  WindowCapture();
  ~WindowCapture();

  // Starts capturing [window]. The GL context must be current.
  bool Start(HWND window, const GlContext& gl);
  void Stop();

  // Takes the newest frame, if any, into texture(). True when it changed.
  bool Poll();

  // Texture with the window picture, top row first (Direct3D order). Valid
  // between Lock() and Unlock() when interop is used.
  GLuint texture() const { return gl_texture_; }
  bool Lock();
  void Unlock();

  int width() const { return width_; }
  int height() const { return height_; }

  // Maps a pixel of the captured picture to the window's client area.
  POINT ToClient(double x, double y) const;

 private:
  struct WinRt;
  bool EnsureTarget(int width, int height);
  void ReleaseTarget();

  HWND window_ = nullptr;
  const GlFunctions* gl_ = nullptr;
  std::unique_ptr<WinRt> winrt_;
  ID3D11Device* device_ = nullptr;
  ID3D11DeviceContext* context_ = nullptr;
  ID3D11Texture2D* target_ = nullptr;   // interop: shared with GL
  ID3D11Texture2D* staging_ = nullptr;  // CPU path
  HANDLE interop_device_ = nullptr;
  HANDLE interop_object_ = nullptr;
  GLuint gl_texture_ = 0;
  int width_ = 0;
  int height_ = 0;
};

}  // namespace cbvr
