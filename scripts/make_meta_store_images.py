#!/usr/bin/env python3
"""Covers, icon and logo for Meta's two stores (store/horizon, store/link-pcvr).

Sizes: https://developers.meta.com/vr/resources/asset-guidelines/
Covers show only the logo and the exact app name: Meta rejects taglines and
badges. Needs Pillow:  python scripts/make_meta_store_images.py
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

from make_promo_images import (
    LOGO_PATH,
    ROOT,
    STORE_HERO_CARD_STYLES,
    contain_resize,
    create_background,
    draw_shadow,
    load_font,
)

TITLE = "CB File Hub"
OUTPUT = ROOT / "store" / "meta-assets"
BLUE = (54, 166, 255)

# File cards around the centre: offset (share of width, height) and size
# (share of the short side). The colours and tilt come from the shared hero art.
CARDS = [
    (-0.36, -0.27, 0.20),
    (-0.40, 0.27, 0.17),
    (0.37, -0.29, 0.18),
    (0.39, 0.25, 0.21),
    (-0.13, -0.42, 0.12),
    (0.14, 0.43, 0.13),
]


def background(size: tuple[int, int]) -> Image.Image:
    """The promo background, drawn small and enlarged: it is a soft gradient."""
    small = create_background((size[0] // 4, size[1] // 4), BLUE)
    return small.resize(size, Image.Resampling.BICUBIC)


def add_cards(image: Image.Image) -> None:
    width, height = image.size
    short = min(width, height)
    for (dx, dy, scale), (color, tilt) in zip(CARDS, STORE_HERO_CARD_STYLES, strict=True):
        if width <= height and abs(dx) > 0.3:
            dy = 0.40 if dy > 0 else -0.34  # keep the side cards clear of the title
        card_w, card_h = round(short * scale * 1.4), round(short * scale)
        pad = card_h // 4
        card = Image.new("RGBA", (card_w + pad * 2, card_h + pad * 2), (0, 0, 0, 0))
        draw = ImageDraw.Draw(card)
        radius = card_h // 7
        draw.rounded_rectangle(
            (pad, pad, pad + card_w, pad + card_h), radius, fill=(*color, 70), outline=(*color, 150), width=max(2, short // 360)
        )
        draw.rounded_rectangle((pad, pad, pad + card_w // 2, pad + card_h // 5), radius // 2, fill=(*color, 120))
        card = card.rotate(tilt, resample=Image.Resampling.BICUBIC, expand=True)
        layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
        layer.paste(card, (round(width * (0.5 + dx)) - card.width // 2, round(height * (0.5 + dy)) - card.height // 2))
        image.alpha_composite(layer)


def cover(size: tuple[int, int], stacked: bool, max_title_width: int | None = None) -> Image.Image:
    """Logo above the title (stacked) or beside it, centred in the safe area."""
    width, height = size
    image = background(size)
    add_cards(image)
    logo_size = round(min(width * 0.42, height * 0.36)) if stacked else round(height * 0.50)
    logo = Image.open(LOGO_PATH).convert("RGBA")
    logo = logo.resize((round(logo.width * logo_size / logo.height), logo_size), Image.Resampling.LANCZOS)

    font_size = round(min(width * 0.13, height * 0.16)) if stacked else round(height * 0.26)
    font = load_font(font_size, bold=True)
    draw = ImageDraw.Draw(image)
    left, top, right, bottom = draw.textbbox((0, 0), TITLE, font=font)
    if max_title_width is not None and right - left > max_title_width:
        font = load_font(round(font_size * max_title_width / (right - left)), bold=True)
        left, top, right, bottom = draw.textbbox((0, 0), TITLE, font=font)
    text_w, text_h = right - left, bottom - top

    if stacked:
        gap = round(height * 0.06)
        y = (height - logo.height - gap - text_h) // 2
        logo_xy = ((width - logo.width) // 2, y)
        text_xy = ((width - text_w) // 2 - left, y + logo.height + gap - top)
    else:
        gap = round(height * 0.11)
        x = (width - logo.width - gap - text_w) // 2
        logo_xy = (x, (height - logo.height) // 2)
        text_xy = (x + logo.width + gap - left, (height - text_h) // 2 - top)

    x, y = logo_xy
    inset = logo.width // 12
    draw_shadow(image, (x + inset, y + inset, x + logo.width - inset, y + logo.height), logo.width // 2, logo.width // 11, 140)
    image.alpha_composite(logo, logo_xy)
    ImageDraw.Draw(image).text(text_xy, TITLE, font=font, fill=(255, 255, 255))
    return image


def icon_layers() -> tuple[Image.Image, Image.Image]:
    """Spatialized icon: opaque background, artwork inside the 392 px safe area."""
    back = Image.new("RGBA", (512, 512))
    draw = ImageDraw.Draw(back)
    for y in range(512):
        t = y / 511
        draw.line((0, y, 511, y), fill=(round(250 - 42 * t), round(252 - 24 * t), round(255 - 9 * t), 255))
    mark = Image.open(ROOT / "cb_file_manager" / "assets" / "images" / "logo1440.png").convert("RGBA")
    mark = contain_resize(mark.crop(mark.getchannel("A").getbbox()), (380, 380))
    front = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    front.alpha_composite(mark, ((512 - mark.width) // 2, (512 - mark.height) // 2))
    return back, front


def wordmark() -> Image.Image:
    """Transparent logo, outlined so it reads on light and dark backgrounds."""
    logo = contain_resize(Image.open(LOGO_PATH).convert("RGBA"), (512, 512))
    font = load_font(300, bold=True)
    stroke = 14
    left, top, right, bottom = ImageDraw.Draw(logo).textbbox((0, 0), TITLE, font=font, stroke_width=stroke)
    image = Image.new("RGBA", (logo.width + 90 + right - left, logo.height), (0, 0, 0, 0))
    image.alpha_composite(logo)
    ImageDraw.Draw(image).text(
        (logo.width + 90 - left, (image.height - (bottom - top)) // 2 - top),
        TITLE, font=font, fill=(255, 255, 255), stroke_width=stroke, stroke_fill=(24, 45, 84),
    )
    return image


def main() -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    back, front = icon_layers()
    images = {
        # Meta center-crops this source into 1008 px for the portrait cover.
        "cover_source": cover((2560, 1440), stacked=True, max_title_width=800).convert("RGB"),
        "hero_cover": cover((3000, 900), stacked=False).convert("RGB"),
        "cover_landscape": cover((2560, 1440), stacked=True).convert("RGB"),
        "cover_square": cover((1440, 1440), stacked=True).convert("RGB"),
        "cover_portrait": cover((1008, 1440), stacked=True).convert("RGB"),
        "mini_landscape": cover((1080, 360), stacked=False).convert("RGB"),
        "icon": Image.alpha_composite(back, front).convert("RGB"),
        "icon_background": back.convert("RGB"),
        "icon_foreground": front,
        "logo": wordmark(),
    }
    for name, image in images.items():
        path = OUTPUT / f"{name}.png"
        image.save(path, optimize=True)
        print(f"{path.relative_to(ROOT)} {image.width}x{image.height} {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
