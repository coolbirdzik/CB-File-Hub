// VR mode of CB File Hub on Windows: `cb_file_hub.exe --vr --source <video>
// ...` plays the video in a PC VR headset (Meta Quest Link / Air Link, or any
// OpenXR runtime with OpenGL) instead of starting the Flutter UI. The app
// starts it as a second process of itself, so the headset and Meta Horizon
// Link see CB File Hub. See docs/features/13-meta-quest.md, "PC VR mode".

#pragma once

#include <windows.h>

#include <optional>

namespace cbvr {

// The exit code when this process was started in VR mode, otherwise nullopt.
// A --vr start that the app did not make (no kStartedByAppVariable), such as
// Meta Horizon Link relaunching a command line it saw before, plays nothing:
// it sets *open_app_in_vr and returns nullopt, so the app opens and shows
// itself in the headset instead.
std::optional<int> TryRunVrMode(HINSTANCE instance, bool* open_app_in_vr);

// Set by the app (link_vr_player.dart, link_vr_panel.dart) on the VR processes
// it starts.
inline constexpr wchar_t kStartedByAppVariable[] = L"CB_FILE_HUB_VR_FROM_APP";

}  // namespace cbvr
