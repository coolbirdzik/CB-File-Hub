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

// Widest picture kept, in pixels. A material tile is 1 to 3 m wide, so 1K is
// about as fine as the surroundings are rendered (kSceneScale, xr_frame.cpp);
// the 2K files would take four times the video memory. A sky goes all round:
// 4096 is 11 pixels per degree.
constexpr int kMaterialWidth = 1024;
constexpr int kSkyWidth = 4096;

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
    {nullptr, 0.5f, {L"moon_01"}},
    {L"sunset", 0.58f, {L"weathered_planks"}},
    {nullptr, 0.5f,
     {L"oak_wood_planks", L"plastered_wall_02", L"brick_wall_02", L"fabric_pattern_05"}},
    {nullptr, 0.5f, {L"snow_02"}},
    {L"city", 0.62f, {L"large_grey_tiles"}},
    {L"beach", 0.02f, {L"sand_01", L"damp_beach_sand"}},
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
    files.push_back({folder + L"sky_" + scene.sky + L".jpg", kSkySlot, true, kSkyWidth});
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

bool DecodeSceneImage(const std::wstring& path, int max_width, SceneImage* image) {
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
  image->width = static_cast<int>(width);
  image->height = static_cast<int>(height);
  image->pixels.resize(static_cast<size_t>(width) * height * 4);
  hr = converter->CopyPixels(nullptr, width * 4, static_cast<UINT>(image->pixels.size()),
                             image->pixels.data());
  if (FAILED(hr)) {
    Log("surroundings: cannot decode %s (0x%08lx)", Utf8(path).c_str(),
        static_cast<unsigned long>(hr));
    image->pixels.clear();
    return false;
  }
  return true;
}

}  // namespace cbvr
