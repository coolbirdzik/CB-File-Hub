#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>

#include "common.h"
#include "layout.h"

namespace cbvr {

// Compare local contrast in corresponding regions. Black bars, fades and
// a common sky/ground gradient are poor evidence of a second eye.
struct StereoSample {
  static constexpr int kWidth = 128;
  static constexpr int kHeight = 96;
  uint8_t rgba[kHeight][kWidth][4]{};

  int Matches(bool horizontal) const {
    const int w = horizontal ? kWidth / 2 : kWidth;
    const int h = horizontal ? kHeight : kHeight / 2;
    const int dx = horizontal ? w : 0;
    const int dy = horizontal ? 0 : h;
    int matches = 0;
    for (int row = 0; row < 4; ++row) {
      for (int col = 0; col < 4; ++col) {
        // Parallax is horizontal even for top/bottom packing. Compare
        // each tile at small disparities, never crossing an eye boundary.
        const int margin = w / 20;
        const int start = std::max(margin, col * w / 4);
        const int end = std::min(w - margin, (col + 1) * w / 4);
        const double count = (end - start) * (h / 4);
        for (int step = 0; step <= margin * 2; ++step) {
          const int shift = step % 2 ? -(step + 1) / 2 : step / 2;
          double a = 0, b = 0, aa = 0, bb = 0, ab = 0;
          for (int y = row * h / 4; y < (row + 1) * h / 4; ++y) {
            for (int x = start; x < end; ++x) {
              const auto& left = rgba[y][x];
              const auto& right = rgba[y + dy][x + dx + shift];
              const double l = left[0] + 2 * left[1] + left[2];
              const double r = right[0] + 2 * right[1] + right[2];
              a += l;
              b += r;
              aa += l * l;
              bb += r * r;
              ab += l * r;
            }
          }
          const double va = aa - a * a / count;
          const double vb = bb - b * b / count;
          if (va < 36 * 16 * count) break;
          if (vb >= 36 * 16 * count && ab - a * b / count > 0.74 * std::sqrt(va * vb)) {
            ++matches;
            break;
          }
        }
      }
    }
    return matches;
  }

  bool Apply(float ratio, VideoMode& mode, int* previous = nullptr) const {
    const int lr = Matches(true);
    const int tb = Matches(false);
    const int score = std::max(lr, tb);
    if (score < 7 || std::abs(lr - tb) < 5) return false;
    const int candidate = lr > tb ? kSideBySide : kTopBottom;
    if (previous && score < 12 && *previous != candidate) {
      *previous = candidate;
      return false;
    }
    mode.stereo = candidate;
    // A ratio alone never turns a flat film into a sphere. Require two
    // matching eyes first, and preserve a projection supplied by the file.
    if (mode.projection == kFlat) {
      const float eye = ratio * (lr > tb ? 0.5f : 2.0f);
      if (std::abs(eye - 1.0f) < 0.025f) mode.projection = kEquirect180;
      if (std::abs(eye - 2.0f) < 0.05f) mode.projection = kEquirect360;
    }
    return true;
  }
};

}  // namespace cbvr
