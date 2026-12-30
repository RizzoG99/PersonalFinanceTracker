#!/usr/bin/env python3
"""Composes the App Store product page header and search results images from the iPhone
captures in .build/app-store/raw into .build/app-store/final/<lang>/.

Needs Pillow. Run after scripts/app-store-screenshots iphone.
  scripts/app-store-creative.py [--guides]     --guides outlines Apple's art safe area
Sizes and safe areas: App Store Connect Help, "Creative assets specifications".
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent / ".build/app-store"
TOP, BOTTOM, INK = (79, 70, 229), (49, 46, 129), (255, 255, 255)
# (size, art safe area as x, y, width, height)
HEADER = ((3840, 1646), (1097, 493, 1646, 661))
SEARCH = ((3840, 2560), (836, 765, 2168, 1030))
TEXT = {
    "it": ("Quanto puoi spendere fino allo stipendio", "Quanto puoi\nspendere fino\nallo stipendio"),
    "en": ("What you can spend until payday", "What you\ncan spend\nuntil payday"),
}
# Cards on the 1320x2868 captures: left, top, right, bottom.
SPENDABLE = ("home", (47, 546, 1272, 1155))
UPCOMING = ("home", (47, 1889, 1272, 2321))
BUDGETS = [("goals", (47, top, 1272, top + 187)) for top in (818, 1036, 1254, 1472, 1690)]
GOALS = [("goals", (47, 2124, 642, 2571)), ("goals", (677, 2124, 1272, 2571))]


def font(size):
    face = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    face.set_variation_by_name("Bold")
    return face


def rounded(image, radius):
    mask = Image.new("L", (image.width * 2, image.height * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), radius * 2, fill=255)
    image = image.convert("RGBA")
    image.putalpha(mask.resize(image.size, Image.LANCZOS))
    return image


def card(lang, spec, scale):
    name, box = spec
    crop = Image.open(ROOT / "raw" / lang / "iphone" / f"{name}.png").convert("RGB").crop(box)
    crop = rounded(crop, min(78, crop.height // 2))
    return crop.resize((round(crop.width * scale), round(crop.height * scale)), Image.LANCZOS)


def phone(lang, name, width):
    shot = Image.open(ROOT / "raw" / lang / "iphone" / f"{name}.png").convert("RGB")
    shot = rounded(shot.resize((width, round(shot.height * width / shot.width)), Image.LANCZOS), round(width * 0.125))
    bezel = round(width * 0.015)
    body = rounded(Image.new("RGB", (shot.width + 2 * bezel, shot.height + 2 * bezel), (17, 17, 24)), round(width * 0.125) + bezel)
    body.alpha_composite(shot, (bezel, bezel))
    return body


def place(canvas, image, center, angle=0, fade=0.0):
    """Pastes `image` centred on `center` with a soft shadow; `fade` blends it into the background."""
    if angle:
        image = image.rotate(angle, Image.BICUBIC, expand=True)
    x, y = round(center[0] - image.width / 2), round(center[1] - image.height / 2)
    alpha = Image.new("L", canvas.size, 0)
    alpha.paste(image.getchannel("A"), (x, y + 24))
    canvas.paste((20, 16, 70), (0, 0), alpha.filter(ImageFilter.GaussianBlur(36)).point(lambda v: round(v * 0.45)))
    canvas.paste(image.convert("RGB"), (x, y), image.getchannel("A").point(lambda v: round(v * (1 - fade))))


def background(size):
    column = Image.new("RGB", (1, size[1]))
    for y in range(size[1]):
        column.putpixel((0, y), tuple(round(a + (b - a) * y / size[1]) for a, b in zip(TOP, BOTTOM)))
    return column.resize(size)


def check_inside(box, safe, what):
    x, y, width, height = safe
    assert box[0] >= x and box[1] >= y and box[2] <= x + width and box[3] <= y + height, f"{what} {box} leaves {safe}"


def header(lang):
    size, safe = HEADER
    canvas = background(size)
    for spec, scale, center, angle in [
        (UPCOMING, 0.8, (430, 430), -7), (BUDGETS[3], 0.8, (390, 880), -7), (BUDGETS[4], 0.8, (415, 1090), -7),
        (BUDGETS[0], 0.8, (440, 1300), -7),
        (GOALS[0], 1.1, (3200, 420), 7), (GOALS[1], 1.1, (3500, 940), 7), (BUDGETS[2], 0.8, (3400, 1370), 7),
    ]:
        place(canvas, card(lang, spec, scale), center, angle, fade=0.35)

    draw = ImageDraw.Draw(canvas)
    middle = safe[0] + safe[2] / 2
    face = font(80)
    box = draw.textbbox((middle, safe[1] + 8), TEXT[lang][0], font=face, anchor="mt")
    check_inside(box, safe, "headline")
    draw.text((middle, safe[1] + 8), TEXT[lang][0], font=face, fill=INK, anchor="mt")
    hero = card(lang, SPENDABLE, 0.86)
    top = safe[1] + safe[3] - hero.height
    assert box[3] < top, "headline over the card"
    place(canvas, hero, (middle, top + hero.height / 2))
    return canvas, safe


def search(lang):
    size, safe = SEARCH
    canvas = background(size)
    place(canvas, phone(lang, "plan", 900), (190, 1900), fade=0.25)
    place(canvas, phone(lang, "insights", 900), (3640, 1900), fade=0.25)
    hero = phone(lang, "home", 1010)
    place(canvas, hero, (2470, 470 + hero.height / 2))

    draw = ImageDraw.Draw(canvas)
    at = (safe[0] + 10, safe[1] + safe[3] / 2)
    face = font(158)
    check_inside(draw.multiline_textbbox(at, TEXT[lang][1], font=face, anchor="lm", spacing=26), safe, "headline")
    draw.multiline_text(at, TEXT[lang][1], font=face, fill=INK, anchor="lm", spacing=26)
    return canvas, safe


guides = "--guides" in sys.argv
for lang in ("it", "en"):
    for name, make in (("header", header), ("search", search)):
        image, (x, y, width, height) = make(lang)
        out = ROOT / "final" / lang / f"{name}.png"
        if guides:
            ImageDraw.Draw(image).rectangle((x, y, x + width, y + height), outline=(255, 80, 80), width=8)
            out = ROOT / f"guides-{lang}-{name}.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        image.save(out)
        print(out.relative_to(ROOT), image.size, image.mode)
