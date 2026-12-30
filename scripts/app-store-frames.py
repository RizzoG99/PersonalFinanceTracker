#!/usr/bin/env python3
"""Adds captions to .build/app-store/raw and writes upload-ready PNGs to .build/app-store/final.

Needs Pillow. Run after scripts/app-store-screenshots.
  scripts/app-store-frames.py [iphone] [ipad]     default: both
"""
import shutil
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent / ".build/app-store"
# In upload order: the first three can show in search results.
SHOTS = {
    "iphone": ["home", "plan", "insights", "add", "goals", "trip", "activity"],
    "ipad": ["home", "insights", "recurring", "activity", "budgets"],
}
CAPTIONS = {
    "home": ("Quanto puoi spendere\nfino allo stipendio", "What you can spend\nuntil payday"),
    "plan": ("Le spese in arrivo,\nsenza sorprese", "Upcoming bills,\nno surprises"),
    "recurring": ("Le spese in arrivo,\nsenza sorprese", "Upcoming bills,\nno surprises"),
    "insights": ("Capisci dove vanno\ni tuoi soldi", "See where\nyour money goes"),
    "add": ("Una spesa registrata\nin pochi secondi", "Log an expense\nin seconds"),
    "goals": ("Metti da parte\nper ciò che conta", "Save for\nwhat matters"),
    "trip": ("Quanto è costato\ndavvero il viaggio", "What the trip\nreally cost"),
    "budgets": ("Un budget per\nogni categoria", "A budget for\nevery category"),
    "activity": ("Ogni movimento,\nfacile da ritrovare", "Every transaction,\neasy to find"),
}
# Canvas sizes App Store Connect accepts; the first is the capture's own size.
SIZES = {"iphone": [(1320, 2868), (1206, 2622)], "ipad": [(2064, 2752)]}
FOLDER = {(1320, 2868): "iphone-large", (1206, 2622): "iphone-medium", (2064, 2752): "ipad-13"}
TOP, BOTTOM, INK = (79, 70, 229), (49, 46, 129), (255, 255, 255)


def compose(raw: Path, caption: str, device: str) -> Image.Image:
    shot = Image.open(raw).convert("RGB")
    width, height = SIZES[device][0]
    assert shot.size == (width, height), f"{raw}: {shot.size}"
    canvas = Image.new("RGB", (1, height))
    for y in range(height):
        canvas.putpixel((0, y), tuple(round(a + (b - a) * y / height) for a, b in zip(TOP, BOTTOM)))
    canvas = canvas.resize((width, height))
    draw = ImageDraw.Draw(canvas)

    font = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", round(width * (0.083 if device == "iphone" else 0.062)))
    font.set_variation_by_name("Bold")
    text_area = round(height * 0.175)
    box = draw.multiline_textbbox((0, 0), caption, font=font, align="center", spacing=12)
    assert box[2] - box[0] < width * 0.94, f"caption too wide: {caption!r}"
    draw.multiline_text(
        # From the font size, not the text's own box: that shifts with accents and descenders.
        ((width - box[2] - box[0]) / 2, (text_area - font.size * 2.4) / 2 + height * 0.008),
        caption, font=font, fill=INK, align="center", spacing=12,
    )

    scale = (height - text_area - height * 0.02) / height
    inner = shot.resize((round(width * scale), round(height * scale)), Image.LANCZOS)
    radius = round(width * (0.1 if device == "iphone" else 0.03))
    bezel = round(width * 0.012)
    x = (width - inner.width) // 2
    draw.rounded_rectangle(
        (x - bezel, text_area - bezel, x + inner.width + bezel, text_area + inner.height + bezel),
        radius + bezel, fill=(17, 17, 24),
    )
    mask = Image.new("L", (inner.width * 2, inner.height * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *mask.size), radius * 2, fill=255)
    canvas.paste(inner, (x, text_area), mask.resize(inner.size, Image.LANCZOS))
    return canvas


for index, lang in enumerate(["it", "en"]):
    for device, names in SHOTS.items():
        if device not in (sys.argv[1:] or SHOTS):
            continue
        for size in SIZES[device]:
            shutil.rmtree(ROOT / "final" / lang / FOLDER[size], ignore_errors=True)
        for number, name in enumerate(names, 1):
            image = compose(ROOT / "raw" / lang / device / f"{name}.png", CAPTIONS[name][index], device)
            for size in SIZES[device]:
                out = ROOT / "final" / lang / FOLDER[size] / f"{number:02}-{name}.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                (image if image.size == size else image.resize(size, Image.LANCZOS)).save(out)
        print(f"{lang} {device}: {len(names)}")
