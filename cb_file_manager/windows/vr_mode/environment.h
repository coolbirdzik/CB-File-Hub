// Draws VR mode's surroundings: one full-screen triangle per eye whose
// fragment shader casts a ray per pixel through a 3D scene built from
// planes, boxes and spheres (no meshes), shading its surfaces with real
// material photographs and, outdoors, a photo of the sky
// (scene_textures.h). See layout.h for the scenes. The result goes into a
// projection layer behind the screens.

#pragma once

#include <atomic>
#include <string>
#include <thread>
#include <vector>

#include "gl_context.h"
#include "scene_textures.h"

namespace cbvr {

// One eye: orientation (column-major 3x3, LOCAL space), position, and the
// tangents of its field of view.
struct EyeView {
  float rotation[9] = {1, 0, 0, 0, 1, 0, 0, 0, 1};
  float position[3] = {0, 0, 0};
  float tan_left = -1, tan_right = 1, tan_down = -1, tan_up = 1;
};

struct SceneInfo {
  int environment = 0;
  // kEnvPassthrough with the cameras on: transparent but for the ray.
  bool passthrough = false;
  float floor_y = -1.6f;          // floor height in LOCAL space
  float screen_center[3] = {0, 0, -2.6f};
  float screen_size[2] = {3.2f, 1.8f};
  float screen_light = 1.0f;      // 0..1, how brightly the screen lights the room
  bool beam = false;              // controller ray
  float beam_from[3] = {0, 0, 0};
  float beam_to[3] = {0, 0, -1};
  float time = 0.0f;              // seconds, for slow motion in the scene
};

class EnvironmentRenderer {
 public:
  ~EnvironmentRenderer();

  // Compiles the shader. The GL context must be current. False (and logged)
  // when the driver lacks GLSL 3.30; VR mode then shows no surroundings.
  // [fragment_source], if not empty, replaces the built-in fragment shader
  // (the scene probe's --scene-shader).
  bool Init(const std::string& fragment_source = {});
  bool ready() const { return program_ != 0; }

  // Loads [environment]'s pictures now, waiting for them (about half a
  // second): before a session starts, and for the scene probe. Render loads
  // those it has not got in the background, drawing black until then.
  void Preload(int environment);

  // Draws into the bound draw framebuffer, [width] x [height]: as linear
  // colour for an sRGB target (enable GL_FRAMEBUFFER_SRGB), else
  // ([srgb_target] false) encoded by the shader, so a runtime without sRGB
  // swapchains does not show the scenes too dark.
  void Render(int width, int height, const EyeView& eye, const SceneInfo& scene,
              bool srgb_target = true);

 private:
  struct Functions;

  // Moves the pictures of [environment] one step closer to being shown.
  void Update(int environment);
  void StartDecode(int environment);
  // Uploads up to [budget] bytes more of the decoded pictures; true when
  // all are in.
  bool Upload(size_t budget);
  void DropTextures(GLuint* textures);
  // 1x1 stand-ins bound where a scene has no picture: mid grey for colour,
  // flat for normals.
  void MakeFallbacks();

  Functions* f_ = nullptr;
  GLuint program_ = 0;
  GLuint vertex_array_ = 0;
  GLuint fallback_colour_ = 0;
  GLuint fallback_normal_ = 0;

  // The pictures shown: textures_ hold environment textures_for_.
  GLuint textures_[kTextureSlots] = {};
  int textures_for_ = -1;
  // Decoding on worker_ (decoding_ >= 0) until decoded_ is set.
  std::thread worker_;
  std::atomic<bool> decoded_{false};
  int decoding_ = -1;
  bool decode_ok_ = false;
  std::vector<SceneImageFile> files_;
  std::vector<SceneImage> images_;
  // Uploading images_ into upload_, a few rows a frame.
  GLuint upload_[kTextureSlots] = {};
  int uploading_ = -1;
  size_t upload_image_ = 0;
  int upload_row_ = 0;
  // An environment whose pictures failed: not tried again.
  int failed_ = -1;
};

// Fills [eye] for a view with [orientation] (x, y, z, w quaternion).
void EyeFromPose(const float orientation[4], const float position[3], float angle_left,
                 float angle_right, float angle_down, float angle_up, EyeView* eye);

}  // namespace cbvr
