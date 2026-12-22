// Standalone unit test, no runtime, headset or Flutter engine required.
#include <cassert>
#include <chrono>

#include "../../vr_mode/video_controls.h"
#include "../../vr_mode/stereo_detection.h"

using namespace cbvr;
using namespace std::chrono_literals;

int main() {
  StereoSample sample;
  VideoMode automatic;
  assert(!sample.Apply(2, automatic));  // black intro
  auto fill = [&](int w, int h) {
    for (int y = 0; y < sample.kHeight; ++y) {
      for (int x = 0; x < sample.kWidth; ++x) {
        const int u = x % w, v = y % h;
        sample.rgba[y][x][1] = static_cast<uint8_t>((u * v + u * 7 + v * 11) % 251);
      }
    }
  };
  fill(128, 96);
  assert(!sample.Apply(2, automatic));  // a wide frame by itself proves nothing
  fill(64, 96);
  assert(sample.Apply(2, automatic));
  assert(automatic.projection == kEquirect180 && automatic.stereo == kSideBySide);
  automatic = {};
  assert(sample.Apply(4, automatic));
  assert(automatic.projection == kEquirect360 && automatic.stereo == kSideBySide);
  automatic = {};
  assert(sample.Apply(16.0f / 9, automatic));
  assert(automatic.projection == kFlat && automatic.stereo == kSideBySide);
  fill(128, 48);
  automatic = {};
  assert(sample.Apply(1, automatic));
  assert(automatic.projection == kEquirect360 && automatic.stereo == kTopBottom);
  automatic = {kEquirect180, kSideBySide};
  assert(sample.Apply(1, automatic));
  assert(automatic.projection == kEquirect180 && automatic.stereo == kTopBottom);
  fill(64, 48);
  assert(!sample.Apply(2, automatic));  // repetitive in both directions
  // Correspondence with real binocular disparity instead of identical copies.
  fill(64, 96);
  for (int y = 0; y < sample.kHeight; ++y) {
    for (int x = 0; x < 64; ++x) {
      sample.rgba[y][x + 64][1] = sample.rgba[y][(x + 62) % 64][1];
    }
  }
  automatic = {};
  int previous = kMono;
  assert(sample.Apply(2, automatic, &previous));
  assert(automatic.stereo == kSideBySide && automatic.projection == kEquirect180);
  // Half of the tiles obscured: require another independent observation.
  for (int y = 0; y < sample.kHeight / 2; ++y) {
    for (int x = 0; x < sample.kWidth; ++x) sample.rgba[y][x][1] = 0;
  }
  automatic = {};
  previous = kMono;
  assert(!sample.Apply(2, automatic, &previous));
  assert(automatic.stereo == kMono && previous == kSideBySide);
  assert(sample.Apply(2, automatic, &previous));
  assert(automatic.stereo == kSideBySide);
  PlaybackSettings settings;
  assert(settings.Parse("68,1,125,1,2,-10,0,20"));
  assert(settings.volume == 68 && settings.muted && settings.loop && settings.speed == 125);
  assert(settings.audio_id == 2 && settings.filters[0] == -10 && settings.filters[2] == 20);
  assert(!settings.Parse("68,1,125,1,2,-10,0"));
  assert(!settings.Parse("68,1,125,1,2,-10,0,20more"));
  assert(!settings.Parse("68,0,125,1,2,-10,0,101"));
  assert(settings.muted && settings.filters[2] == 20);  // rejected as a whole
  // VR180 SBS on Link needs only half the width of each 4096-pixel layer.
  auto bounds = PackedBounds(4096, 4096, {kEquirect180, kSideBySide}, true);
  assert(bounds.width == 4096 && bounds.height == 4096);
  bounds = PackedBounds(4096, 4096, {kEquirect360, kSideBySide}, true);
  assert(bounds.width == 8192 && bounds.height == 4096);
  bounds = PackedBounds(4096, 4096, {kEquirect180, kTopBottom}, true);
  assert(bounds.width == 2048 && bounds.height == 8192);
  bounds = PackedBounds(4096, 2048, {kEquirect180, kMono}, false);
  assert(bounds.width == 4096 && bounds.height == 2048);
  bounds = PackedBounds(4096, 2048, {kFlat, kMono}, true);
  assert(bounds.width == 4096 && bounds.height == 2048);

  for (const auto& button : VideoBar::kButtons) {
    assert(VideoBar::Hit((button.left + button.right) / 2, 67, true) == button.action);
  }
  assert(VideoBar::Hit(400, 45, true) == VideoAction::kNone);
  assert(VideoBar::Hit(512, 147, false) == VideoAction::kNone);
  assert(VideoBar::Hit(512, 147, true) == VideoAction::kSeek);
  assert(VideoBar::Hit(-1, 147, true) == VideoAction::kNone);
  assert(VideoBar::Hit(512, 292, true) == VideoAction::kMove);
  assert(VideoBar::Hit(512, 292, false, 2) == VideoAction::kMove);
  assert(VideoBar::Hit(108, 292, true) == VideoAction::kAi);
  for (int page = 0; page < 3; ++page) {
    assert(VideoBar::Hit(888, 286, false, page) == VideoAction::kSettings);
    assert(VideoBar::Hit(756, 286, true, page) == VideoAction::kNone);
  }
  assert(VideoBar::Hit(250, 292, true) == VideoAction::kNone);
  for (int page = 0; page < 3; ++page) {
    assert(VideoBar::Hit(350, 292, false, page) == VideoAction::kCaptionMode);
  }
  int current = 2;
  assert(!VideoBar::BackPage(false, current) && current == 2);
  assert(VideoBar::BackPage(true, current) && current == 1);
  assert(VideoBar::BackPage(true, current) && current == 0);
  assert(!VideoBar::BackPage(true, current) && current == 0);
  assert(VideoBar::Hit(120, 220, false) == VideoAction::kSubtitles);
  assert(VideoBar::Hit(316, 220, true) == VideoAction::kAudio);
  assert(VideoBar::Hit(512, 220, true) == VideoAction::kSpeed);
  assert(VideoBar::Hit(316, 220, true, 1) == VideoAction::kDelayMore);
  assert(VideoBar::Hit(512, 220, true, 1) == VideoAction::kSize);
  assert(VideoBar::Hit(708, 220, true, 2) == VideoAction::kSnapshot);
  for (int page = 0; page < 3; ++page) {
    for (int column = 0; column < 5; ++column) {
      assert(VideoBar::Hit(120 + VideoBar::kCell * column, 215, false, page) ==
             VideoBar::kRows[page][column]);
    }
  }
  assert(VideoBar::Fraction(0) == 0);
  assert(VideoBar::Fraction(512) == 0.5);
  assert(VideoBar::Fraction(1024) == 1);
  TimelineDrag drag;
  assert(!drag.Update(false, true, true, 512, 120));  // entered with trigger held
  assert(!drag.target);
  assert(!drag.Update(true, true, true, 40, 120));
  assert(drag.target == 0);
  assert(!drag.Update(false, true, true, 512, 120));
  assert(drag.target == 60);
  assert(drag.Update(false, false, false, 0, 120) == 60);
  assert(!drag.Update(false, false, true, 512, 120));
  assert(!drag.Update(true, true, true, 512, 0));
  assert(!drag.target);
  VideoBar bar;
  VideoBar same;
  assert(bar == same);
  bar.follow_captions = false;
  assert(!(bar == same));
  same = bar;
  bar.settings = L"VR settings";
  assert(!(bar == same));
  same = bar;
  bar.labels[0] = L"CC  AI";
  assert(!(bar == same));
  same = bar;
  bar.ai = L"AI  Loading";
  assert(!(bar == same));
  same = bar;
  bar.paused = true;
  assert(!(bar == same));

  int held = 0;
  std::chrono::steady_clock::time_point start{}, next{};
  SeekFeedback seek;
  assert(!seek.Visible(start));
  seek.Step(10, 40, 100, start);
  assert(seek.Visible(start) && seek.Label() == L"+10s" && seek.progress == 0.5);
  // The decoder still reports 40s when a held stick repeats.
  seek.Step(10, 40, 100, start + 400ms);
  assert(seek.Label() == L"+20s" && seek.target == 60);
  seek.Step(-10, 40, 100, start + 800ms);
  assert(seek.Label() == L"\u221210s" && seek.target == 50);
  assert(seek.Visible(start + 1999ms) && !seek.Visible(start + 2000ms));
  seek.Step(10, 97, 100, start + 2000ms);
  assert(seek.Label() == L"+3s" && seek.progress == 1);
  seek.Step(-10, 4, 100, start + 4000ms);
  assert(seek.Label() == L"\u22124s" && seek.progress == 0);
  seek.Step(60, 30, 0, start + 6000ms);
  assert(seek.Label() == L"+1:00" && seek.progress < 0);

  auto flick = [&](float x, float y, std::chrono::milliseconds elapsed) {
    return StickAction(x, y, start + elapsed, &held, &next);
  };
  assert(flick(0.1f, -0.2f, 0ms) == 0);
  assert(flick(0.9f, 0.1f, 1ms) == 1);
  assert(flick(0.9f, 0.1f, 400ms) == 0);
  assert(flick(0.9f, 0.1f, 401ms) == 1);
  assert(flick(-0.9f, 0.1f, 402ms) == -1);
  assert(flick(0, 0, 420ms) == 0);
  assert(flick(0.7f, 0.9f, 430ms) == 2);
  assert(flick(0.9f, 0.7f, 900ms) == 0);  // no accidental seek
  assert(flick(0, 0.9f, 910ms) == 2);
  assert(flick(0, 0.9f, 1039ms) == 0);
  assert(flick(0, 0.9f, 1040ms) == 2);
  assert(flick(0, -0.9f, 1050ms) == -2);
}
