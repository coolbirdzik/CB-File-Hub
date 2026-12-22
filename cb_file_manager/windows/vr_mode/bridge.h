// Loopback connection between VR mode and the app that started it
// (lib/services/quest/link_vr_panel.dart). One text line per message, fields
// separated by tabs; x and y are physical pixels in the window's client area,
// sizes in metres, times in milliseconds.
//   VR -> app:
//     hello <token>
//     state <waiting|panel|video>
//     pointer <move|down|up|leave> <x> <y> [2 = right button]
//     scroll <x> <y> <dy>
//     open <x> <y>     (A/X: open what is there; the app double-clicks it,
//                       or clicks once with "Single-click to open")
//     video <positionMs> <durationMs> <paused 0|1> <projection> <stereo>
//     caption-clock <mediaId> <positionMs> <durationMs> <audioOrdinal> <speedPercent> <delayMs>
//     caption-enable <mediaId> <0|1>   (explicit AI subtitle preference)
//     screen <panel|video> <width> <distance> <height> <curved 0|1>
//         (after the controller moved or resized it)
//     controls <0|1>   (the remote under the video was shown or hidden)
//     surroundings     (stick click on the file browser screen: open or
//                       close the surroundings picker)
//     env <environment>   (picked in the floating menu, which already shows
//                          it: save it, do not send it back)
//     settings         (the floating menu's "VR settings": open the dialog)
//     passthrough <0|1>  (whether the headset can show the real room; before
//                          `state panel`, and when it changes)
//     error video
//   app -> VR:
//     play <projection> <stereo> <positionMs> <title> <source> [mediaId [playback [detectStereo]]]
//         playback: comma-separated numbers, see PlaybackSettings::Parse
//     caption <mediaId> <phase> <first line> [more lines separated by tabs]
//     mode <projection> <stereo> <swapEyes 0|1> <aspect, 0 = auto>
//          <stereoSize 0 auto|1 half|2 full>
//     screen <panel|video> <width> <distance> <height> <curved 0|1>
//     env <environment>   (layout.h)
//     pause <0|1> | seek <positionMs> | stop | controls <0|1>
//     recenter            (screens and surroundings to where the head faces)
//     labels <texts...>   (the floating menu's texts, xr_menu.h MenuLabels order)
//     menu <0|1>          (open or close the floating menu)

#pragma once

#include <string>
#include <vector>

namespace cbvr {

class Bridge {
 public:
  ~Bridge();

  bool Connect(int port, const std::string& token);
  bool connected() const { return socket_ != kInvalid; }
  void Send(const std::string& line);
  // Lines received since the last call; false when the app went away.
  bool Receive(std::vector<std::string>* lines);
  void Close();

 private:
  static constexpr unsigned long long kInvalid = ~0ull;
  unsigned long long socket_ = kInvalid;
  std::string pending_;
};

// Splits a bridge line at tabs.
std::vector<std::string> SplitFields(const std::string& line);

}  // namespace cbvr
