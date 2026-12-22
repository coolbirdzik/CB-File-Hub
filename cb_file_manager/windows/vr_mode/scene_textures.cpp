#include "scene_textures.h"

#include <windows.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>

#include "common.h"
#include "layout.h"

namespace cbvr {

namespace {

using Microsoft::WRL::ComPtr;

// Keep the source detail: 2K albedo and up to 16K across 360 degrees.
// DecodeSceneImage only shrinks oversized inputs, so the 1K normal maps
// and the cinema's 8K bakes stay at their original resolution.
constexpr int kMaterialWidth = 2048;
constexpr int kSkyWidth = 16384;

struct SceneFiles {
  const wchar_t* sky;                        // sky_<name>.jpg, or none
  float sky_front;                           // its column straight ahead
  const wchar_t* materials[kMaterialSlots];  // <id>_diff.jpg and <id>_nor.jpg
};

// Indexed by Environment; the material order is the shader's uAlbN/uNorN
// (environment.cpp). Keep in step with scripts/fetch_vr_textures.sh.
const SceneFiles kScenes[kEnvCount] = {
    {nullptr, 0.5f, {}},  // black
    {nullptr, 0.5f, {}},  // cinema: its own pictures, see SceneImageFiles
    {L"space", 0.465f, {L"moon_01"}},
    {L"sunset", 0.58f, {L"weathered_planks"}},
    {L"beach", 0.075f,  // the headland through the loft's west window
     {L"oak_wood_planks", L"plastered_wall_02", L"brick_wall_02", L"fabric_pattern_05"}},
    {nullptr, 0.5f, {L"snow_02"}},
    {L"city", 0.62f, {L"large_grey_tiles"}},
    {L"cove", 0.487f, {L"sand_01", L"damp_beach_sand"}},  // face away from the glare
    {nullptr, 0.5f, {L"marble_01"}},
    {nullptr, 0.5f, {}},  // passthrough
};

std::wstring Folder() {
  wchar_t path[MAX_PATH];
  const DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
  std::wstring dir(path, size);
  dir = dir.substr(0, dir.find_last_of(L"\\/") + 1);
  return dir + L"data\\vr_textures\\";
}

// COM on this thread for as long as it lives, if it was not already on.
class ComScope {
 public:
  ComScope() : result_(CoInitializeEx(nullptr, COINIT_MULTITHREADED)) {}
  ~ComScope() {
    if (SUCCEEDED(result_)) CoUninitialize();
  }
  ComScope(const ComScope&) = delete;
  ComScope& operator=(const ComScope&) = delete;

 private:
  HRESULT result_;
};

}  // namespace

std::vector<SceneImageFile> SceneImageFiles(int environment) {
  std::vector<SceneImageFile> files;
  if (environment < 0 || environment >= kEnvCount) return files;
  const SceneFiles& scene = kScenes[environment];
  const std::wstring folder = Folder();
  if (environment == kEnvCinema) {
    // Rendered beforehand, all round (cinema/, scripts/vr_cinema).
    files.push_back({folder + L"cinema_room_lamps.jpg", kSkySlot, true, kSkyWidth});
    files.push_back({folder + L"cinema_room_screen.jpg", ColourSlot(0), true, kSkyWidth});
    files.push_back({folder + L"cinema_chair_lamps.jpg", ColourSlot(1), true, kSkyWidth});
    files.push_back({folder + L"cinema_chair_screen.jpg", ColourSlot(2), true, kSkyWidth});
    files.push_back({folder + L"cinema_chair_depth.png", NormalSlot(0), false, kSkyWidth});
  }
  if (scene.sky != nullptr) {
    const std::wstring sky = folder + L"sky_" + scene.sky + L".jpg";
    // These photos include the floor. Use the original procedural materials
    // only on installations that do not have the new panoramas yet.
    if (environment == kEnvSpace || environment == kEnvBeach) {
      if (GetFileAttributesW(sky.c_str()) != INVALID_FILE_ATTRIBUTES) {
        return {{sky, kSkySlot, true, kSkyWidth}};
      }
    } else {
      files.push_back({sky, kSkySlot, true, kSkyWidth});
    }
  }
  for (int i = 0; i < kMaterialSlots; i++) {
    if (scene.materials[i] == nullptr) continue;
    files.push_back(
        {folder + scene.materials[i] + L"_diff.jpg", ColourSlot(i), true, kMaterialWidth});
    files.push_back(
        {folder + scene.materials[i] + L"_nor.jpg", NormalSlot(i), false, kMaterialWidth});
  }
  return files;
}

float SkyFront(int environment) {
  if (environment < 0 || environment >= kEnvCount) return 0.5f;
  return kScenes[environment].sky_front;
}

bool DecodeSceneImage(const std::wstring& path, int max_width, size_t budget,
                      SceneImage& image, const std::function<bool()>& publish) {
  ComScope com;
  ComPtr<IWICImagingFactory> factory;
  ComPtr<IWICBitmapDecoder> decoder;
  ComPtr<IWICBitmapFrameDecode> frame;
  ComPtr<IWICBitmapScaler> scaler;
  ComPtr<IWICFormatConverter> converter;
  UINT width = 0, height = 0;
  HRESULT hr = CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&factory));
  if (SUCCEEDED(hr)) {
    hr = factory->CreateDecoderFromFilename(path.c_str(), nullptr, GENERIC_READ,
                                            WICDecodeMetadataCacheOnDemand, &decoder);
  }
  if (SUCCEEDED(hr)) hr = decoder->GetFrame(0, &frame);
  if (SUCCEEDED(hr)) hr = frame->GetSize(&width, &height);
  IWICBitmapSource* source = frame.Get();
  if (SUCCEEDED(hr) && max_width > 0 && width > static_cast<UINT>(max_width)) {
    const UINT scaled = std::max(1u, static_cast<UINT>(static_cast<uint64_t>(height) * max_width /
                                                       width));
    hr = factory->CreateBitmapScaler(&scaler);
    if (SUCCEEDED(hr)) {
      hr = scaler->Initialize(frame.Get(), static_cast<UINT>(max_width), scaled,
                              WICBitmapInterpolationModeFant);
    }
    source = scaler.Get();
  }
  if (SUCCEEDED(hr)) hr = factory->CreateFormatConverter(&converter);
  if (SUCCEEDED(hr)) {
    hr = converter->Initialize(source, GUID_WICPixelFormat32bppBGRA,
                               WICBitmapDitherTypeNone, nullptr, 0.0,
                               WICBitmapPaletteTypeCustom);
  }
  if (SUCCEEDED(hr)) hr = converter->GetSize(&width, &height);
  if (FAILED(hr)) {
    Log("surroundings: cannot read %s (0x%08lx)", Utf8(path).c_str(),
        static_cast<unsigned long>(hr));
    return false;
  }
  if (width < 1 || height < 1 || width > 16384 || height > 16384) {
    Log("surroundings: %s is %ux%u", Utf8(path).c_str(), width, height);
    return false;
  }
  const UINT stride = width * 4;
  const int strip = std::max(1, static_cast<int>(budget / stride));
  for (int row = 0; row < static_cast<int>(height); row += strip) {
    image.width = static_cast<int>(width);
    image.height = static_cast<int>(height);
    image.row = row;
    image.rows = std::min(strip, image.height - row);
    WICRect rect{0, row, image.width, image.rows};
    const UINT bytes = stride * image.rows;
    if (image.pixels.size() < bytes) image.pixels.resize(bytes);
    hr = converter->CopyPixels(&rect, stride, bytes, image.pixels.data());
    if (FAILED(hr)) {
      Log("surroundings: cannot decode %s (0x%08lx)", Utf8(path).c_str(),
          static_cast<unsigned long>(hr));
      return false;
    }
    if (!publish()) return false;
  }
  return true;
}

}  // namespace cbvr
