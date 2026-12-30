"""Draws road signs as the sign net sees them, for tool/train_sign_net.py.

The photos have no 10, 40, 90, 110 and 130, so these are only learned from drawn
signs. The lettering is DINish (SIL Open Font License), which is close to that of
German road signs. Needs numpy and Pillow.
"""
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

SIZE = 32  # as patchSize in sign_patch.dart
BIG = 128
REACH = 1.12
FONTS = ["DINishCondensed-Medium.ttf", "DINish-Medium.ttf"]
# What stands on other round red signs, or on none at all.
OTHERS = ["3,5t", "7,5t", "2,8t", "5,5t", "12t", "16t", "6t", "2m", "2,3m", "3,8m", "4m", "10m",
          "35", "15", "25", "75", "0", "1", "00", "5", "8", "140", "150", "200", "101", "", ""]


def _write(draw, text, folder, middle):
    condensed = len(text) > 2 or random.random() < .35
    font = ImageFont.truetype(str(Path(folder) / FONTS[0 if condensed else 1]), 100)
    left, top, right, bottom = font.getbbox(text)
    ink = Image.new("L", (right - left + 8, bottom - top + 8), 0)
    ImageDraw.Draw(ink).text((4 - left, 4 - top), text, 255, font=font, stroke_width=random.choice([0, 1, 1, 2, 3]))
    ink = ink.crop(ink.getbbox())
    radius = BIG / 2 / REACH
    tall = radius * (random.uniform(.72, .92) if len(text) > 2 else random.uniform(.84, 1.02))
    wide = ink.width * tall / ink.height * random.uniform(.92, 1.08)
    if "," in text or text[-1:] in "tm":
        tall, wide = tall * .62, wide * .62
    most = radius * 1.36
    if wide > most:
        wide = most
    ink = ink.resize((max(1, round(wide)), max(1, round(tall))), Image.BILINEAR)
    draw.paste(ink, (round(middle - ink.width / 2), round(middle - ink.height / 2)))


def draw_sign(text, folder, background):
    """The patch of a sign that shows [text], on [background] (a BIG x BIG RGB picture)."""
    middle, radius = BIG / 2, BIG / 2 / REACH
    ring = Image.new("L", (BIG, BIG), 0)
    pen = ImageDraw.Draw(ring)
    inner = radius * random.uniform(.74, .82)
    pen.ellipse((middle - radius, middle - radius, middle + radius, middle + radius), fill=255)
    pen.ellipse((middle - inner, middle - inner, middle + inner, middle + inner), fill=0)
    plate = Image.new("L", (BIG, BIG), 0)
    edge = radius * random.uniform(1.0, 1.06)
    if random.random() < .12:  # a zone: white all around
        ImageDraw.Draw(plate).rectangle((0, 0, BIG, BIG), fill=255)
    else:
        ImageDraw.Draw(plate).ellipse((middle - edge, middle - edge, middle + edge, middle + edge), fill=255)
    ink = Image.new("L", (BIG, BIG), 0)
    if text:
        _write(ink, text, folder, middle)
    white, dark = random.randint(195, 250), random.randint(5, 60)
    red = (random.randint(140, 215), random.randint(15, 60), random.randint(20, 60))
    light = random.choice([1, 1, random.uniform(.12, 1)])
    haze = random.choice([0, 0, random.uniform(0, 90)])  # against the light
    tint = [random.uniform(.88, 1.08) for _ in range(3)]
    paint = lambda c: tuple(int(min(255, c[i] * light * tint[i] + haze)) for i in range(3))
    picture = background.convert("RGB")
    picture.paste(paint((white,) * 3), mask=plate)
    picture.paste(paint(red), mask=ring)
    picture.paste(paint((dark,) * 3), mask=ink)
    # Turned, seen from the side and not quite in the middle.
    a = np.deg2rad(random.gauss(0, 4))
    sx, sy = random.uniform(.9, 1.1), random.uniform(.9, 1.1)
    ox, oy = random.uniform(-.09, .09) * radius, random.uniform(-.09, .09) * radius
    c, s = np.cos(a), np.sin(a)
    m = (c * sx, s * sx, middle - (c * middle + s * middle) * sx + ox,
         -s * sy, c * sy, middle - (-s * middle + c * middle) * sy + oy)
    picture = picture.transform((BIG, BIG), Image.AFFINE, m, Image.BILINEAR)
    # As many pixels as the sign has in the photo, then blurred by the drive.
    width = random.choice([random.randint(18, 40), random.randint(18, 100)])
    small = max(12, round(width * REACH))
    picture = picture.filter(ImageFilter.GaussianBlur(BIG / small * random.uniform(.3, .95)))
    if random.random() < .3:
        by, up = random.uniform(-9, 9), random.uniform(-5, 5)
        steps = [ImageChops.offset(picture, round(by * k / 3), round(up * k / 3)) for k in range(4)]
        picture = Image.fromarray(np.mean([np.asarray(p, float) for p in steps], 0).astype(np.uint8))
    picture = picture.resize((small, small), Image.BILINEAR)
    grain = np.random.normal(0, random.uniform(0, 7), (small, small, 3))
    return as_patch(np.clip(np.asarray(picture, float) + grain, 0, 255)), min(255, width)


def as_patch(rgb):
    """The same as signPatch in sign_patch.dart."""
    y = rgb @ [.299, .587, .114]
    v = rgb @ [.5, -.419, -.081]
    # The camera has half as many pixels for the colour.
    half = [n // 2 * 2 for n in v.shape]
    v = v[:half[0], :half[1]].reshape(half[0] // 2, 2, half[1] // 2, 2).mean((1, 3))
    fit = lambda p: np.asarray(Image.fromarray(p.astype(np.float32)).resize((SIZE, SIZE), Image.BILINEAR), float)
    y, v = fit(y), fit(v)
    at = np.arange(SIZE) + .5 - SIZE / 2
    inside = np.sort(y[(at[:, None] ** 2 + at[None] ** 2) < 121])
    low, high = inside[len(inside) // 25], inside[len(inside) - 1 - len(inside) // 25]
    light = 40 + (y - low) / max(8, high - low) * 175
    red = v * 300 / (high + 12)
    return np.clip(np.round(np.stack([light, red])), 0, 255).astype(np.uint8)
