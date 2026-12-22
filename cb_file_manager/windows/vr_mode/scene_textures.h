// Real photographs for VR mode's surroundings (environment.cpp): material
// textures (colour and normal maps: wood, velvet, carpet, sand, snow...)
// laid on the shader's 3D scenes, plus sky and full-sphere panoramas.
// Poly Haven, CC0. Installed with the app into data\vr_textures by
// scripts/fetch_vr_textures.sh and the Windows CMake install step.

#pragma once

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace cbvr {

// Texture units of the surroundings shader: the sky photo, then up to
// kMaterialSlots colour maps, then their normal maps.
constexpr int kMaterialSlots = 4;
constexpr int kSkySlot = 0;
constexpr int kTextureSlots = 1 + 2 * kMaterialSlots;
inline int ColourSlot(int material) { return 1 + material; }
inline int NormalSlot(int material) { return 1 + kMaterialSlots + material; }

struct SceneImageFile {
  std::wstring path;
  int slot = 0;
  bool srgb = true;  // colour (sky, colour maps); false for normal maps
  int max_width = 0;  // scaled down to this when wider
};

// The pictures [environment] draws with, none for black or an unknown
// number.
std::vector<SceneImageFile> SceneImageFiles(int environment);

// For a scene with a sky photo: which column of it, 0..1 from its left
// edge, is straight ahead.
float SkyFront(int environment);

struct SceneImage {
  int width = 0;
  int height = 0;
  int row = 0;
  int rows = 0;
  std::vector<uint8_t> pixels;  // BGRA strip, top row first
};

// Decode sequential strips with WIC. The callback may swap out the pixel
// buffer for reuse and can stop a superseded scene by returning false.
bool DecodeSceneImage(const std::wstring& path, int max_width, size_t budget,
                      SceneImage& image, const std::function<bool()>& publish);

}  // namespace cbvr
