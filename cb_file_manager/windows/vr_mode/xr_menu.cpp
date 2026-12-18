// Drawing and layout of the floating VR menu (xr_menu.h).

#include "xr_menu.h"

#include <windows.h>

#include <algorithm>
#include <cstring>

// GDI+ headers want min and max, which NOMINMAX removes.
namespace Gdiplus {
using std::max;
using std::min;
}  // namespace Gdiplus
#include <objidl.h>
#include <gdiplus.h>

#include "common.h"

namespace cbvr {

namespace {

using Gdiplus::Color;
using Gdiplus::RectF;

// File names of the surroundings pictures, in Environment order (layout.h);
// the same as LinkVrEnvironment's names in the app.
constexpr const wchar_t* kEnvironmentFiles[kEnvCount] = {
    L"none",   L"cinema", L"space", L"sunset", L"studio",
    L"aurora", L"city",   L"beach", L"light",  L"passthrough"};

// Segoe Fluent Icons / Segoe MDL2 Assets code points.
constexpr wchar_t kIconMenu[] = L"\uE700";
constexpr wchar_t kIconClose[] = L"\uE711";
constexpr wchar_t kIconSettings[] = L"\uE713";
constexpr wchar_t kIconRecenter[] = L"\uE72C";
constexpr wchar_t kIconBack[] = L"\uE72B";
constexpr wchar_t kIconLeave[] = L"\uE7E8";
constexpr wchar_t kIconScreen[] = L"\uE7F4";
constexpr wchar_t kIconMinus[] = L"\uE738";
constexpr wchar_t kIconPlus[] = L"\uE710";

const Color kBackground(238, 20, 22, 28);
const Color kBorder(60, 255, 255, 255);
const Color kSurface(22, 255, 255, 255);
const Color kHover(48, 255, 255, 255);
const Color kAccent(255, 90, 150, 255);
const Color kAccentSoft(90, 90, 150, 255);
const Color kDanger(70, 255, 90, 90);
const Color kDangerHover(130, 255, 90, 90);
const Color kText(255, 242, 244, 248);
const Color kDim(255, 170, 176, 188);

constexpr int kPad = 40;
constexpr int kGap = 16;

std::wstring AssetFolder() {
  wchar_t path[MAX_PATH];
  const DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
  std::wstring dir(path, size);
  dir = dir.substr(0, dir.find_last_of(L"\\/") + 1);
  return dir + L"data\\flutter_assets\\assets\\images\\vr_surroundings\\";
}

void RoundRect(Gdiplus::GraphicsPath* path, float x, float y, float w, float h, float r) {
  r = std::min({r, w / 2.0f, h / 2.0f});
  const float d = r * 2.0f;
  path->Reset();
  path->AddArc(x, y, d, d, 180.0f, 90.0f);
  path->AddArc(x + w - d, y, d, d, 270.0f, 90.0f);
  path->AddArc(x + w - d, y + h - d, d, d, 0.0f, 90.0f);
  path->AddArc(x, y + h - d, d, d, 90.0f, 90.0f);
  path->CloseFigure();
}

}  // namespace

struct VrMenu::Gdi {
  ULONG_PTR token = 0;
  std::unique_ptr<Gdiplus::FontFamily> text_family;
  // For Chinese labels: GDI+ does not fall back to another font itself.
  std::unique_ptr<Gdiplus::FontFamily> cjk_family;
  std::unique_ptr<Gdiplus::FontFamily> icon_family;
  std::unique_ptr<Gdiplus::Bitmap> pictures[kEnvCount];
  // The pictures cropped and scaled to a tile once, so a redraw (the ray
  // moving onto another item) only copies them.
  std::unique_ptr<Gdiplus::Bitmap> tiles[kEnvCount];

  ~Gdi() {
    for (auto& tile : tiles) tile.reset();
    for (auto& picture : pictures) picture.reset();
    text_family.reset();
    cjk_family.reset();
    icon_family.reset();
    if (token != 0) Gdiplus::GdiplusShutdown(token);
  }
};

VrMenu::VrMenu() = default;
VrMenu::~VrMenu() = default;

bool VrMenu::Init() {
  auto gdi = std::make_unique<Gdi>();
  Gdiplus::GdiplusStartupInput input;
  if (Gdiplus::GdiplusStartup(&gdi->token, &input, nullptr) != Gdiplus::Ok) {
    Log("menu: GDI+ did not start");
    return false;
  }
  gdi->text_family = std::make_unique<Gdiplus::FontFamily>(L"Segoe UI");
  for (const wchar_t* name : {L"Microsoft YaHei UI", L"Microsoft YaHei"}) {
    auto family = std::make_unique<Gdiplus::FontFamily>(name);
    if (family->IsAvailable()) {
      gdi->cjk_family = std::move(family);
      break;
    }
  }
  for (const wchar_t* name : {L"Segoe Fluent Icons", L"Segoe MDL2 Assets"}) {
    auto family = std::make_unique<Gdiplus::FontFamily>(name);
    if (family->IsAvailable()) {
      gdi->icon_family = std::move(family);
      break;
    }
  }
  if (!gdi->icon_family) Log("menu: no icon font");
  const std::wstring folder = AssetFolder();
  int loaded = 0;
  for (int i = 0; i < kEnvCount; i++) {
    auto picture = std::make_unique<Gdiplus::Bitmap>((folder + kEnvironmentFiles[i] + L".jpg").c_str());
    if (picture->GetLastStatus() == Gdiplus::Ok && picture->GetWidth() > 0) {
      gdi->pictures[i] = std::move(picture);
      loaded++;
    }
  }
  Log("menu: %d of %d surroundings pictures", loaded, kEnvCount);
  gdi_ = std::move(gdi);
  return true;
}

void VrMenu::SetLabels(const std::vector<std::string>& fields, size_t at) {
  std::wstring* targets[] = {&labels_.title,    &labels_.surroundings, &labels_.recenter,
                             &labels_.size,     &labels_.distance,     &labels_.curved,
                             &labels_.settings, &labels_.back,         &labels_.leave,
                             &labels_.hint};
  size_t index = at;
  for (std::wstring* target : targets) {
    if (index >= fields.size()) break;
    if (!fields[index].empty()) *target = Wide(fields[index]);
    index++;
  }
  for (std::wstring& name : labels_.environments) {
    if (index >= fields.size()) break;
    if (!fields[index].empty()) name = Wide(fields[index]);
    index++;
  }
  // Segoe UI has Latin, Vietnamese and Turkish, not CJK.
  cjk_ = false;
  auto has_cjk = [](const std::wstring& text) {
    for (wchar_t c : text) {
      if (c >= 0x2E80 && c <= 0xFFEF && !(c >= 0xE000 && c <= 0xF8FF)) return true;
    }
    return false;
  };
  for (const std::wstring* label : targets) cjk_ = cjk_ || has_cjk(*label);
  for (const std::wstring& name : labels_.environments) cjk_ = cjk_ || has_cjk(name);
  labels_changed_ = true;
}

int VrMenu::ItemAt(double x, double y) const {
  for (size_t i = 0; i < items_.size(); i++) {
    const MenuItem& item = items_[i];
    if (x >= item.x0 && x < item.x1 && y >= item.y0 && y < item.y1) return static_cast<int>(i);
  }
  return -1;
}

void VrMenu::Layout(const MenuState& state) {
  items_.clear();
  if (!state.open) {
    width_ = kButtonWidth;
    height_ = kButtonHeight;
    items_.push_back({MenuAction::kOpen, -1, 0, 0, kButtonWidth, kButtonHeight});
    return;
  }
  width_ = kMenuWidth;
  height_ = kMenuHeight;
  const int inner = kMenuWidth - 2 * kPad;
  // Header: the close button on the right.
  items_.push_back({MenuAction::kClose, -1, kMenuWidth - kPad - 64, 36, kMenuWidth - kPad, 100});
  // The surroundings, five to a row, a shorter last row centred.
  constexpr int kColumns = 5;
  const int tile_width = (inner - (kColumns - 1) * kGap) / kColumns;
  constexpr int kTileHeight = 168;
  constexpr int kTilesTop = 160;
  for (int i = 0; i < kEnvCount; i++) {
    const int row = i / kColumns;
    const int column = i % kColumns;
    const int in_row = std::min(kColumns, kEnvCount - row * kColumns);
    const int row_width = in_row * tile_width + (in_row - 1) * kGap;
    const int left = kPad + (inner - row_width) / 2;
    const int x0 = left + column * (tile_width + kGap);
    const int y0 = kTilesTop + row * (kTileHeight + kGap);
    items_.push_back({MenuAction::kEnvironment, i, x0, y0, x0 + tile_width, y0 + kTileHeight});
  }
  // Screen row: recenter, curved, size -/+, distance -/+.
  constexpr int kRowA = 540;
  constexpr int kRowHeight = 84;
  const int cell = (inner - 3 * kGap) / 4;
  auto cell_x = [&](int index) { return kPad + index * (cell + kGap); };
  items_.push_back({MenuAction::kRecenter, -1, cell_x(0), kRowA, cell_x(0) + cell, kRowA + kRowHeight});
  items_.push_back({MenuAction::kCurved, -1, cell_x(1), kRowA, cell_x(1) + cell, kRowA + kRowHeight});
  constexpr int kStep = 56;
  for (int pair = 0; pair < 2; pair++) {
    const int right = cell_x(2 + pair) + cell;
    const MenuAction minus = pair == 0 ? MenuAction::kSmaller : MenuAction::kNearer;
    const MenuAction plus = pair == 0 ? MenuAction::kBigger : MenuAction::kFarther;
    const int top = kRowA + (kRowHeight - kStep) / 2;
    items_.push_back({minus, -1, right - 2 * kStep - 8, top, right - kStep - 8, top + kStep, true});
    items_.push_back({plus, -1, right - kStep, top, right, top + kStep, true});
  }
  // Settings (or back to files while a video plays) and leave.
  constexpr int kRowB = kRowA + kRowHeight + kGap;
  const int half = (inner - kGap) / 2;
  items_.push_back({state.video ? MenuAction::kBackToFiles : MenuAction::kSettings, -1, kPad, kRowB,
                    kPad + half, kRowB + kRowHeight});
  items_.push_back({MenuAction::kLeave, -1, kPad + half + kGap, kRowB, kPad + 2 * half + kGap,
                    kRowB + kRowHeight});
}

void VrMenu::Prepare(const MenuState& state) {
  if (laid_out_ && laid_out_open_ == state.open && laid_out_video_ == state.video) return;
  Layout(state);
  laid_out_ = true;
  laid_out_open_ = state.open;
  laid_out_video_ = state.video;
}

bool VrMenu::Update(const MenuState& state) {
  if (drawn_ && !labels_changed_ && state == drawn_state_) return false;
  Prepare(state);
  Draw(state);
  drawn_ = true;
  drawn_state_ = state;
  labels_changed_ = false;
  return true;
}

void VrMenu::Draw(const MenuState& state) {
  pixels_.assign(static_cast<size_t>(width_) * height_, 0);
  if (!gdi_) return;
  Gdiplus::Bitmap bitmap(width_, height_, width_ * 4, PixelFormat32bppPARGB,
                         reinterpret_cast<BYTE*>(pixels_.data()));
  Gdiplus::Graphics g(&bitmap);
  g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
  g.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHighQuality);
  g.SetInterpolationMode(Gdiplus::InterpolationModeHighQualityBicubic);
  g.SetTextRenderingHint(Gdiplus::TextRenderingHintAntiAliasGridFit);
  g.Clear(Color(0, 0, 0, 0));

  Gdiplus::GraphicsPath path;
  Gdiplus::SolidBrush brush(kText);
  Gdiplus::StringFormat centred;
  centred.SetAlignment(Gdiplus::StringAlignmentCenter);
  centred.SetLineAlignment(Gdiplus::StringAlignmentCenter);
  centred.SetTrimming(Gdiplus::StringTrimmingEllipsisCharacter);
  centred.SetFormatFlags(Gdiplus::StringFormatFlagsNoWrap);
  Gdiplus::StringFormat leading;
  leading.SetAlignment(Gdiplus::StringAlignmentNear);
  leading.SetLineAlignment(Gdiplus::StringAlignmentCenter);
  leading.SetTrimming(Gdiplus::StringTrimmingEllipsisCharacter);
  leading.SetFormatFlags(Gdiplus::StringFormatFlagsNoWrap);

  auto fill_round = [&](float x, float y, float w, float h, float r, const Color& color) {
    RoundRect(&path, x, y, w, h, r);
    brush.SetColor(color);
    g.FillPath(&brush, &path);
  };
  auto text = [&](const std::wstring& value, const RectF& box, float size, int style,
                  const Color& color, const Gdiplus::StringFormat& format) {
    Gdiplus::FontFamily* family =
        cjk_ && gdi_->cjk_family ? gdi_->cjk_family.get() : gdi_->text_family.get();
    // Longer translations shrink, down to three quarters, before the
    // ellipsis cuts them.
    const float smallest = size * 0.75f;
    for (;;) {
      Gdiplus::Font font(family, size, style, Gdiplus::UnitPixel);
      RectF needed;
      g.MeasureString(value.c_str(), -1, &font, Gdiplus::PointF(0, 0), &needed);
      if (needed.Width <= box.Width || size <= smallest) {
        brush.SetColor(color);
        g.DrawString(value.c_str(), -1, &font, box, &format, &brush);
        return;
      }
      size = std::max(smallest, size - 1.0f);
    }
  };
  auto icon = [&](const wchar_t* glyph, const RectF& box, float size, const Color& color) {
    if (!gdi_->icon_family) return;
    Gdiplus::Font font(gdi_->icon_family.get(), size, Gdiplus::FontStyleRegular,
                       Gdiplus::UnitPixel);
    brush.SetColor(color);
    g.DrawString(glyph, -1, &font, box, &centred, &brush);
  };
  auto item_color = [&](int index, const Color& normal) {
    if (index != state.hover) return normal;
    return state.pressed ? kAccent : kHover;
  };

  if (!state.open) {
    // The closed menu: a pill under the file browser screen.
    const bool hover = state.hover == 0;
    fill_round(2, 2, static_cast<float>(width_ - 4), static_cast<float>(height_ - 4),
               height_ / 2.0f, hover ? Color(245, 48, 52, 62) : Color(225, 24, 26, 32));
    Gdiplus::Pen pen(hover ? kAccent : kBorder, 2.0f);
    g.DrawPath(&pen, &path);
    icon(kIconMenu, RectF(26, 0, 48, static_cast<float>(height_)), 30, kText);
    text(labels_.title, RectF(84, 0, static_cast<float>(width_ - 84 - 28), static_cast<float>(height_)),
         30, Gdiplus::FontStyleBold, kText, leading);
  } else {
    fill_round(1, 1, static_cast<float>(width_ - 2), static_cast<float>(height_ - 2), 36,
               kBackground);
    Gdiplus::Pen border(kBorder, 2.0f);
    g.DrawPath(&border, &path);

    icon(kIconMenu, RectF(kPad - 6.0f, 36, 56, 64), 32, kAccent);
    text(labels_.title, RectF(kPad + 58.0f, 36, 800, 64), 38, Gdiplus::FontStyleBold, kText,
         leading);
    text(labels_.surroundings, RectF(kPad, 116, 800, 36), 24, Gdiplus::FontStyleRegular, kDim,
         leading);

    for (size_t i = 0; i < items_.size(); i++) {
      const MenuItem& item = items_[i];
      const int index = static_cast<int>(i);
      const float x = static_cast<float>(item.x0);
      const float y = static_cast<float>(item.y0);
      const float w = static_cast<float>(item.x1 - item.x0);
      const float h = static_cast<float>(item.y1 - item.y0);
      switch (item.action) {
        case MenuAction::kClose:
          fill_round(x, y, w, h, h / 2, item_color(index, kSurface));
          icon(kIconClose, RectF(x, y, w, h), 24, kText);
          break;
        case MenuAction::kEnvironment: {
          const bool selected = item.environment == state.environment;
          fill_round(x, y, w, h, 18,
                     selected ? kAccentSoft : item_color(index, kSurface));
          if (index == state.hover && state.pressed) fill_round(x, y, w, h, 18, kAccentSoft);
          const float picture_height = h - 44;
          RoundRect(&path, x + 6, y + 6, w - 12, picture_height - 6, 13);
          const int bw = static_cast<int>(w) - 12;
          const int bh = static_cast<int>(picture_height) - 6;
          auto& tile = gdi_->tiles[item.environment];
          Gdiplus::Bitmap* picture = gdi_->pictures[item.environment].get();
          if (picture != nullptr && (!tile || static_cast<int>(tile->GetWidth()) != bw ||
                                     static_cast<int>(tile->GetHeight()) != bh)) {
            // Cover the tile, cropping the picture's longer side.
            tile = std::make_unique<Gdiplus::Bitmap>(bw, bh, PixelFormat32bppPARGB);
            Gdiplus::Graphics scaler(tile.get());
            scaler.SetInterpolationMode(Gdiplus::InterpolationModeHighQualityBicubic);
            scaler.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHighQuality);
            const float pw = static_cast<float>(picture->GetWidth());
            const float ph = static_cast<float>(picture->GetHeight());
            const float scale = std::max(bw / pw, bh / ph);
            const float sw = bw / scale;
            const float sh = bh / scale;
            scaler.DrawImage(picture, RectF(0, 0, static_cast<float>(bw), static_cast<float>(bh)),
                             (pw - sw) / 2, (ph - sh) / 2, sw, sh, Gdiplus::UnitPixel);
          }
          if (tile) {
            g.SetClip(&path);
            g.DrawImage(tile.get(),
                        Gdiplus::Rect(static_cast<int>(x) + 6, static_cast<int>(y) + 6, bw, bh));
            g.ResetClip();
          } else {
            brush.SetColor(Color(255, 40, 44, 54));
            g.FillPath(&brush, &path);
          }
          if (selected || index == state.hover) {
            Gdiplus::Pen ring(selected ? kAccent : Color(160, 255, 255, 255),
                              selected ? 4.0f : 2.0f);
            RoundRect(&path, x + 2, y + 2, w - 4, h - 4, 17);
            g.DrawPath(&ring, &path);
          }
          text(labels_.environments[item.environment], RectF(x + 8, y + picture_height, w - 16, 44),
               22, selected ? Gdiplus::FontStyleBold : Gdiplus::FontStyleRegular, kText, centred);
          break;
        }
        case MenuAction::kRecenter:
        case MenuAction::kSettings:
        case MenuAction::kBackToFiles:
        case MenuAction::kLeave:
        case MenuAction::kCurved: {
          const bool leave = item.action == MenuAction::kLeave;
          const bool on = item.action == MenuAction::kCurved && state.curved;
          Color background = item_color(index, leave ? kDanger : kSurface);
          if (leave && index == state.hover && !state.pressed) background = kDangerHover;
          if (on && index != state.hover) background = kAccentSoft;
          fill_round(x, y, w, h, 20, background);
          const wchar_t* glyph = item.action == MenuAction::kRecenter  ? kIconRecenter
                                 : item.action == MenuAction::kSettings ? kIconSettings
                                 : item.action == MenuAction::kBackToFiles ? kIconBack
                                 : item.action == MenuAction::kLeave       ? kIconLeave
                                                                          : kIconScreen;
          const std::wstring& label = item.action == MenuAction::kRecenter  ? labels_.recenter
                                      : item.action == MenuAction::kSettings ? labels_.settings
                                      : item.action == MenuAction::kBackToFiles ? labels_.back
                                      : item.action == MenuAction::kLeave       ? labels_.leave
                                                                               : labels_.curved;
          float label_left = x + 70;
          float label_width = w - 84;
          if (item.action == MenuAction::kCurved) {
            // A switch on the right instead of an icon on the left: room for
            // longer translations (Vietnamese "curved screen").
            label_left = x + 22;
            label_width = w - 22 - 92;
            const float sx = x + w - 78;
            const float sy = y + h / 2 - 16;
            fill_round(sx, sy, 60, 32, 16, on ? kAccent : Color(90, 255, 255, 255));
            brush.SetColor(kText);
            g.FillEllipse(&brush, on ? sx + 32 : sx + 4, sy + 4, 24.0f, 24.0f);
          } else {
            icon(glyph, RectF(x + 14, y, 52, h), 28, kText);
          }
          text(label, RectF(label_left, y, label_width, h), 26, Gdiplus::FontStyleRegular,
               state.curved_available || item.action != MenuAction::kCurved ? kText : kDim,
               leading);
          break;
        }
        default:  // size and distance steps: below
          break;
      }
    }
    // Size and distance: a labelled cell with its two step buttons.
    for (size_t i = 0; i < items_.size(); i++) {
      const MenuItem& item = items_[i];
      if (item.action != MenuAction::kSmaller && item.action != MenuAction::kNearer) continue;
      const MenuItem& plus = items_[i + 1];
      const MenuItem& recenter = items_[1 + kEnvCount];  // same width as every cell
      const float cell_width = static_cast<float>(recenter.x1 - recenter.x0);
      const float right = static_cast<float>(plus.x1);
      const float left = right - cell_width;
      const float top = static_cast<float>(recenter.y0);
      const float h = static_cast<float>(recenter.y1 - recenter.y0);
      fill_round(left, top, cell_width, h, 20, kSurface);
      text(item.action == MenuAction::kSmaller ? labels_.size : labels_.distance,
           RectF(left + 18, top, static_cast<float>(item.x0) - left - 22, h), 24,
           Gdiplus::FontStyleRegular, kText, leading);
      for (int k = 0; k < 2; k++) {
        const MenuItem& step = items_[i + k];
        const int index = static_cast<int>(i) + k;
        const float sx = static_cast<float>(step.x0);
        const float sy = static_cast<float>(step.y0);
        const float sw = static_cast<float>(step.x1 - step.x0);
        const float sh = static_cast<float>(step.y1 - step.y0);
        fill_round(sx, sy, sw, sh, 16, item_color(index, Color(30, 255, 255, 255)));
        icon(k == 0 ? kIconMinus : kIconPlus, RectF(sx, sy, sw, sh), 22, kText);
      }
    }
    icon(kIconMenu, RectF(kPad, kMenuHeight - 58.0f, 32, 40), 20, kDim);
    text(labels_.hint, RectF(kPad + 38.0f, kMenuHeight - 58.0f, kMenuWidth - 2.0f * kPad - 38, 40),
         21, Gdiplus::FontStyleRegular, kDim, leading);
  }
  g.Flush(Gdiplus::FlushIntentionSync);
}

}  // namespace cbvr
