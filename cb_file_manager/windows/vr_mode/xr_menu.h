// The floating VR menu: a panel of its own in the headset, over every screen,
// with the surroundings as pictures, recenter, the screen's size, distance and
// curve, the app's VR settings and leave. Closed, it shrinks to a small
// "VR menu" button under the file browser screen. The left controller's menu
// button (three lines) opens and closes it; holding it recenters.
//
// Drawn with GDI+ into a premultiplied BGRA image (top row first) that
// XrPlayer::AddOverlay shows as a quad layer; vr_mode.cpp places it, hit-tests
// the ray and runs the actions. Labels come from the app (bridge line
// `labels`), English until then. See docs/features/13-meta-quest.md.

#pragma once

#include <cstdint>
#include <memory>
#include <string>
#include <vector>

#include "layout.h"

namespace cbvr {

enum class MenuAction {
  kNone,
  kEnvironment,  // MenuItem::environment
  kRecenter,
  kSmaller,
  kBigger,
  kNearer,
  kFarther,
  kCurved,
  kSettings,  // the app's VR settings dialog
  kBackToFiles,
  kLeave,
  kClose,
  kOpen,  // the closed menu's button
};

struct MenuItem {
  MenuAction action = MenuAction::kNone;
  int environment = -1;
  // Pixels in the image, top-left origin.
  int x0 = 0, y0 = 0, x1 = 0, y1 = 0;
  // Held down, the action repeats (size and distance steps).
  bool repeats = false;
};

// What the menu shows; a change redraws it.
struct MenuState {
  bool open = false;
  bool video = false;  // a video plays: "Back to files" instead of settings
  int environment = 0;
  bool curved = false;
  bool curved_available = true;  // the runtime draws cylinders
  int hover = -1;                // item index, or -1
  bool pressed = false;          // the trigger is held on [hover]

  bool operator==(const MenuState& other) const {
    return open == other.open && video == other.video && environment == other.environment &&
           curved == other.curved && curved_available == other.curved_available &&
           hover == other.hover && pressed == other.pressed;
  }
  bool operator!=(const MenuState& other) const { return !(*this == other); }
};

// Order of the fields of the `labels` bridge line (bridge.h).
struct MenuLabels {
  std::wstring title = L"VR menu";
  std::wstring surroundings = L"Surroundings";
  std::wstring recenter = L"Recenter";
  std::wstring size = L"Size";
  std::wstring distance = L"Distance";
  std::wstring curved = L"Curved";
  std::wstring settings = L"VR settings";
  std::wstring back = L"Back to files";
  std::wstring leave = L"Leave VR mode";
  std::wstring hint = L"Left menu button: open or close this menu \u00B7 hold it: recenter";
  std::wstring environments[kEnvCount] = {L"Black",  L"Cinema",           L"Space",
                                          L"Sunset lake", L"Loft",     L"Northern lights",
                                          L"Night city",  L"Beach",    L"Light",
                                          L"Passthrough"};
};

class VrMenu {
 public:
  // Size of the open menu's image and of the closed menu's button, in pixels.
  static constexpr int kMenuWidth = 1280;
  static constexpr int kMenuHeight = 800;
  static constexpr int kButtonWidth = 320;
  static constexpr int kButtonHeight = 88;

  VrMenu();
  ~VrMenu();
  VrMenu(const VrMenu&) = delete;
  VrMenu& operator=(const VrMenu&) = delete;

  // Starts GDI+ and loads the surroundings pictures shipped with the app
  // (data/flutter_assets/assets/images/vr_surroundings). False without GDI+;
  // missing pictures are drawn as plain tiles.
  bool Init();

  // From the `labels` line: [fields] from index [at] on, in MenuLabels order.
  void SetLabels(const std::vector<std::string>& fields, size_t at);
  const std::wstring& SettingsLabel() const { return labels_.settings; }

  // Lays the menu out for [state] (open or closed, video or not) so that
  // items(), width() and height() match it before it is drawn.
  void Prepare(const MenuState& state);
  // Draws the menu for [state] unless it already shows that. True when the
  // image changed.
  bool Update(const MenuState& state);
  const uint32_t* pixels() const { return pixels_.data(); }
  int width() const { return width_; }
  int height() const { return height_; }

  // The items of the image as last drawn.
  const std::vector<MenuItem>& items() const { return items_; }
  // The item at a pixel of the image, or -1.
  int ItemAt(double x, double y) const;

 private:
  struct Gdi;
  void Layout(const MenuState& state);
  void Draw(const MenuState& state);

  std::unique_ptr<Gdi> gdi_;
  MenuLabels labels_;
  bool labels_changed_ = true;
  bool cjk_ = false;  // a label needs a CJK font
  bool drawn_ = false;
  MenuState drawn_state_;
  bool laid_out_ = false;
  bool laid_out_open_ = false;
  bool laid_out_video_ = false;
  std::vector<MenuItem> items_;
  std::vector<uint32_t> pixels_;
  int width_ = 0;
  int height_ = 0;
};

}  // namespace cbvr
