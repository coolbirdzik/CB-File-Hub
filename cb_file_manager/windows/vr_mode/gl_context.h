// Desktop OpenGL context on a hidden window. The OpenXR runtime takes this
// context (XR_KHR_opengl_enable) and libmpv renders with it, so the decoded
// frame only moves inside one GL context: no cross-API sharing.

#pragma once

#include <windows.h>

#include <GL/gl.h>

#include <cstddef>

#ifndef APIENTRY
#define APIENTRY WINAPI
#endif

// Tokens from glext.h that the player uses.
#define CBGL_FRAMEBUFFER 0x8D40
#define CBGL_READ_FRAMEBUFFER 0x8CA8
#define CBGL_DRAW_FRAMEBUFFER 0x8CA9
#define CBGL_COLOR_ATTACHMENT0 0x8CE0
#define CBGL_FRAMEBUFFER_COMPLETE 0x8CD5
#define CBGL_FRAMEBUFFER_SRGB 0x8DB9
#define CBGL_RGBA8 0x8058
#define CBGL_SRGB8_ALPHA8 0x8C43
#define CBGL_CLAMP_TO_EDGE 0x812F

namespace cbvr {

struct GlFunctions {
  void(APIENTRY* GenFramebuffers)(GLsizei, GLuint*) = nullptr;
  void(APIENTRY* DeleteFramebuffers)(GLsizei, const GLuint*) = nullptr;
  void(APIENTRY* BindFramebuffer)(GLenum, GLuint) = nullptr;
  void(APIENTRY* FramebufferTexture2D)(GLenum, GLenum, GLenum, GLuint,
                                       GLint) = nullptr;
  GLenum(APIENTRY* CheckFramebufferStatus)(GLenum) = nullptr;
  void(APIENTRY* BlitFramebuffer)(GLint, GLint, GLint, GLint, GLint, GLint,
                                  GLint, GLint, GLbitfield, GLenum) = nullptr;
};

class GlContext {
 public:
  ~GlContext();

  bool Create(HINSTANCE instance);
  void Destroy();

  HDC dc() const { return dc_; }
  HGLRC context() const { return context_; }
  const GlFunctions& gl() const { return gl_; }

  // For libmpv: extension functions through wglGetProcAddress, GL 1.1 ones
  // from opengl32.dll.
  static void* GetProcAddress(void* ctx, const char* name);

 private:
  HWND window_ = nullptr;
  HDC dc_ = nullptr;
  HGLRC context_ = nullptr;
  GlFunctions gl_;
};

}  // namespace cbvr
