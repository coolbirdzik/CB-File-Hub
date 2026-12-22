// Run from cb_file_manager. Link scene_textures.cpp, common.cpp, ole32.lib
// and windowscodecs.lib. The cinema fixtures ship in the repository.
#include <algorithm>
#include <cassert>
#include <utility>

#include "../../vr_mode/scene_textures.h"

using namespace cbvr;

int main() {
  for (const auto* path : {L"windows/vr_mode/cinema/cinema_room_lamps.jpg",
                           L"windows/vr_mode/cinema/cinema_chair_depth.png"}) {
    // Compare the scaled WIC output with a single CopyPixels call.
    SceneImage reference;
    assert(DecodeSceneImage(path, 512, 512 * 512 * 4, reference, [] { return true; }));
    assert(reference.row == 0 && reference.rows == reference.height);
    constexpr size_t budget = 512 * 4 * 37;  // leaves a shorter final strip
    SceneImage image, previous;
    int next_row = 0;
    assert(DecodeSceneImage(path, 512, budget, image, [&] {
      assert(image.width == reference.width && image.height == reference.height);
      assert(image.row == next_row && image.rows > 0);
      const size_t stride = image.width * 4;
      const size_t bytes = stride * image.rows;
      assert(bytes <= budget && image.pixels.size() >= bytes);
      assert(std::equal(image.pixels.data(), image.pixels.data() + bytes,
                        reference.pixels.data() + stride * image.row));
      next_row += image.rows;
      std::swap(previous, image);
      return true;
    }));
    assert(next_row == reference.height);

    int calls = 0;
    assert(!DecodeSceneImage(path, 512, budget, image, [&] { return ++calls < 2; }));
    assert(calls == 2);
  }
}
