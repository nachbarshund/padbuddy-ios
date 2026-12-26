"""Draws the app icon (belt with two footprints) for iPhone and watch: pip install pillow && python3 Tools/make_icon.py"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SCALE = 4
ACCENT = (0xD2, 0xFF, 0x3C)


def icon(width):
    """The logo on black. Its own drawing space is 92 x 68, the belt is `width` of 1024 wide."""
    unit = width / 93 * SCALE
    size = 1024 * SCALE
    image = Image.new("RGB", (size, size), "black")

    def place(x, y):
        return size / 2 + (x - 64) * unit, size / 2 + (y - 64) * unit

    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle([place(17.5, 29.5), place(110.5, 98.5)], 34.5 * unit, fill=ACCENT)
    draw.rounded_rectangle([place(26.5, 38.5), place(101.5, 89.5)], 25.5 * unit, fill="black")
    for x, y in [(53, 59), (75, 69)]:
        mask = Image.new("L", (size, size), 0)
        left, top = place(x - 7, y - 11)
        ImageDraw.Draw(mask).rounded_rectangle([left, top, left + 14 * unit, top + 22 * unit], 7 * unit, fill=255)
        image.paste(ACCENT, mask=mask.rotate(8, Image.Resampling.BICUBIC, center=place(x, y)))
    return image.resize((1024, 1024), Image.Resampling.LANCZOS)


# The watch cuts the icon to a circle, so the logo is smaller there.
for folder, width in [("App", 740), ("Watch", 680)]:
    icon(width).save(ROOT / folder / "Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
