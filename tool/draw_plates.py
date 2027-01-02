"""Draws the plates below road signs as the plate net sees them, for tool/train_plate_net.py.

What a plate says is written with the letters of ALPHABET: "^" is an arrow up (the limit
holds that far), "N" the words "bei Nässe", "T" a lorry, "<" and ">" an arrow to the left
or right (for those who turn off), "?" any other words or picture.
Needs numpy and Pillow; the lettering is DINish (SIL Open Font License).
"""
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

WIDE, TALL = 128, 64
# The part of the picture below a sign, in radii of the sign: from its middle to each
# side, and from its middle down.
SIDE, FROM, TO = 1.5, .85, 2.35
ALPHABET = "0123456789,-kmh^NT?<>"  # new letters at the end, for --more
WORDS = ["Lärmschutz", "Schule", "Ende", "frei", "Zone", "Anlieger frei", "Straßenschäden", "Kindergarten", "Rollsplitt",
         "Radfahrer", "Luftreinhaltung", "Unfallgefahr", "Ölspur", "Bus", "Krötenwanderung", "auf dem Seitenstreifen", "Mo - Fr",
         "Straßen- schäden", "Bau- arbeiten", "Umleitung", "Baustellen- ausfahrt", "Holz- abfuhr", "Bahn- übergang"]
# Hours and distances as they are common on the road. Others are drawn too, but less often:
# the net shall lean to the likely one where a letter is blurred.
HOURS = ["22-6h"] * 6 + ["6-22h", "6-20h", "6-19h", "6-18h", "7-17h", "7-18h", "7-16h", "8-17h", "8-18h", "20-6h", "7-19h", "8-16h", "22-5h", "6-17h"]
METRES = [50, 80, 100, 100, 150, 200, 200, 250, 300, 300, 400, 400, 500, 500, 600, 700, 800, 800, 900]
SCALE = 3  # drawn so much larger


def say():
    """A plate: what the net shall read, and the lines to draw."""
    kind = random.random()
    far = random.choice([f"{random.choice([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 15])} km", f"{random.randrange(5, 100) * 10} m",
                         f"{random.choice(METRES)} m", f"{random.choice(METRES)} m", f"{random.randrange(1, 9)},{random.randrange(1, 10)} km"])
    if kind < .1:
        side = random.choice("<>")
        return side, [side]
    if kind < .34:
        return "^" + far.replace(" ", "") + "^", ["^ " + far + " ^"]
    if kind < .57:
        return far.replace(" ", ""), [random.choice(["", "", "", "in ", "nach "]) + far.replace(" ", random.choice([" ", ""]))]
    if kind < .8:
        text = random.choice(HOURS) if random.random() < .6 else f"{random.randrange(0, 25)}-{random.randrange(1, 25)}h"
        return text, [text.replace("-", random.choice([" - ", "-", "-", " – "])).replace("h", random.choice([" h", "h", "h", " Uhr"]))]
    if kind < .88:
        return "N", random.choice([["bei Nässe"], ["bei", "Nässe"], ["bei", "Nässe", "CAR"], ["bei", "Nässe", "CAR"], ["bei Nässe", "CAR"]])
    if kind < .93:
        return "T", ["T"]
    if kind < .95:
        return "?", [random.choice(["Mo - Fr", "Mo - Sa", "Mo-Fr", "werktags"]), f"{random.randrange(5, 10)} - {random.randrange(12, 23)} h"]
    if kind < .97:
        return "?", random.choice([["CAR"], ["BOTH"], ["WAY"], ["WAY"], ["T", random.choice(["frei", "7,5 t", "Durchgangsverkehr"])]])
    word = random.choice(WORDS)
    return "?", word.split(" ", 1) if len(word) > 11 and " " in word else [word]


def _arrow(pen, x, y, tall, slim=1.0):
    w = tall * .22 * slim
    pen.polygon([(x, y), (x - w * 1.3, y + tall * .42), (x - w * .35, y + tall * .36), (x - w * .35, y + tall),
                 (x + w * .35, y + tall), (x + w * .35, y + tall * .36), (x + w * 1.3, y + tall * .42)], fill=255)


def _lorry(pen, x, y, tall):
    w = tall * 1.9
    pen.rectangle((x - w / 2, y + tall * .1, x + w * .2, y + tall * .75), fill=255)
    pen.polygon([(x + w * .24, y + tall * .28), (x + w * .4, y + tall * .28), (x + w * .5, y + tall * .52),
                 (x + w * .5, y + tall * .75), (x + w * .24, y + tall * .75)], fill=255)
    for at in (-.32, -.15, .36):
        r = tall * .13
        pen.ellipse((x + w * at - r, y + tall * .75 - r, x + w * at + r, y + tall * .75 + r), fill=255)


def _car(pen, x, y, tall):
    """A car from behind, as on the plate for wet roads."""
    w = tall * 1.25
    pen.polygon([(x - w * .3, y), (x + w * .3, y), (x + w * .42, y + tall * .32), (x - w * .42, y + tall * .32)], outline=255, width=max(1, round(tall * .09)))
    pen.rectangle((x - w * .5, y + tall * .32, x + w * .5, y + tall * .62), fill=255)
    for side in (-1, 1):
        pen.rectangle((x + side * w * .38 - w * .1, y + tall * .62, x + side * w * .38 + w * .1, y + tall * .74), fill=255)
        # The marks of its tyres.
        track = [(x + side * w * (.36 + .1 * np.sin(k)) + w * .06, y + tall * (.8 + k * .05)) for k in range(6)]
        pen.line(track, fill=255, width=max(1, round(tall * .05)))


def _side(pen, x, y, tall, side):
    """An arrow to one side: straight, rising, or bent as where a road turns off."""
    way, style = (1 if side == ">" else -1), random.random()
    long, thick, head = tall * random.uniform(1, 2.2), tall * random.uniform(.12, .24), tall * random.uniform(.28, .48)
    low = y + tall * .5
    if style < .45:  # straight
        line, out = [(x - long / 2, low), (x + long / 2, low)], 0
    elif style < .65:  # rising
        out = random.uniform(.3, .8)
        line = [(x - long * .4, low + long * .4 * np.tan(out) * .7), (x + long * .4, low - long * .4 * np.tan(out) * .7)]
    else:  # bent
        line, out = [(x - long * .35, y + tall * 1.1), (x - long * .35, y + tall * .35), (x + long * .4, y + tall * .35)], 0
    (ax, ay), (ex, ey) = line[-2], line[-1]
    far = np.hypot(ex - ax, ey - ay)
    dx, dy = (ex - ax) / far, (ey - ay) / far
    tip = (ex + dx * head * .9, ey + dy * head * .9)
    wings = [(ex - dy * head * .75, ey + dx * head * .75), (ex + dy * head * .75, ey - dx * head * .75)]
    turned = lambda p: (x + way * (p[0] - x), p[1])
    pen.line([turned(p) for p in line], fill=255, width=max(1, round(thick)), joint="curve")
    pen.polygon([turned(p) for p in (tip, *wings)], fill=255)


def _both(pen, x, y, tall):
    """An arrow to both sides: for nobody who turns off."""
    for side in (-1, 1):
        pen.line([(x, y + tall * .5), (x + side * tall * .6, y + tall * .5)], fill=255, width=max(1, round(tall * .18)))
        pen.polygon([(x + side * tall * .95, y + tall * .5), (x + side * tall * .55, y + tall * .15), (x + side * tall * .55, y + tall * .85)], fill=255)


def _way(pen, x, y, tall):
    """One arrow in the middle, as on signs for a detour: not a length."""
    _arrow(pen, x + tall * random.uniform(-.6, .6), y - tall * .3, tall * random.uniform(1.2, 1.8), random.uniform(.4, 1))


PICTURES = {"T": _lorry, "CAR": _car, "BOTH": _both, "WAY": _way, "<": lambda *at: _side(*at, "<"), ">": lambda *at: _side(*at, ">")}


def _ink(lines, fonts, w, h):
    """The writing in the middle of a plate of [w] x [h]."""
    ink = Image.new("L", (w, h), 0)
    pen = ImageDraw.Draw(ink)
    # The picture of a car takes the lower half, the words above it the rest.
    words = [line for line in lines if line != "CAR"]
    if "CAR" in lines:
        _car(pen, w / 2, h * (.5 if words else .2), h * random.uniform(.36, .44) * (1 if words else 1.4))
    lines, room_h = words, h * (.5 if "CAR" in lines else 1)
    tall = room_h * (random.uniform(.34, .6) if len(lines) == 1 else random.uniform(.24, .36))
    # The arrows are higher than the letters between them, and slim.
    arrow, slim = min(h * .84, tall * random.uniform(1.1, 2.1)), random.uniform(.5, 1)
    if lines and lines[0].startswith("^"):
        tall *= random.uniform(.75, 1)
    for n, line in enumerate(lines):
        y = room_h * (n + .5) / len(lines) + (0 if len(lines) == 1 else (.5 - n) * room_h * .12)
        if line in PICTURES:
            PICTURES[line](pen, w / 2, y - tall * .6, tall * 1.2)
            continue
        text = line.strip("^ ")
        font = ImageFont.truetype(random.choice(fonts), 100)
        l, t, r, b = font.getbbox("0")
        ls, _, rs, _ = font.getbbox(text)
        wide = tall * (rs - ls) / (b - t)
        room = w * (.58 if line.startswith("^") else .88)
        wide, high = min(wide * random.uniform(.85, 1.3), room), tall
        part = Image.new("L", (rs - ls + 8, 150), 0)
        ImageDraw.Draw(part).text((4 - ls, 25 - t), text, 255, font=font, stroke_width=random.choice([0, 1, 2]))
        zoom = high / (b - t)
        part = part.resize((max(1, round(wide)), max(1, round(150 * zoom))), Image.BILINEAR)
        ink.paste(part, (round(w / 2 - wide / 2), round(y - tall / 2 - 25 * zoom)), part)
        if line.startswith("^"):
            out = wide / 2 + (w / 2 - wide / 2) * random.uniform(.4, .8)
            for side in (-1, 1):
                _arrow(pen, w / 2 + side * out, y - arrow / 2, arrow, slim)
    return ink


def _plate(picture, lines, fonts, middle, top, radius, light):
    # The plate for wet roads is a tall one: its lower part may lie outside the picture.
    tall = "CAR" in lines
    w = round(radius * 2 * (random.uniform(.55, .95) if tall else random.uniform(.5, 1.08)))
    h = round(w * (random.uniform(.85, 1.4) if tall else random.uniform(.36, .6)))
    white, dark = [round(v * light) for v in (random.randint(200, 250), random.randint(5, 60))]
    plate = Image.new("L", (w, h), white)
    pen = ImageDraw.Draw(plate)
    edge = max(1, round(h * random.uniform(.02, .05)))
    line = round(white + (dark - white) * random.choice([1, 1, random.uniform(0, .5)]))
    pen.rounded_rectangle((edge, edge, w - 1 - edge, h - 1 - edge), h * .1, outline=line, width=edge)
    plate.paste(dark, mask=_ink(lines, fonts, w, h))
    picture.paste(plate, (round(middle - w / 2), round(top)))
    return h


def draw(ground, fonts, text=True):
    """The patch below a sign on [ground] (an "L" picture), and what stands there."""
    ground = ground.convert("L").resize((WIDE * SCALE, TALL * SCALE))
    radius = WIDE * SCALE / 2 / SIDE
    light = random.choice([1, 1, random.uniform(.25, 1)])
    middle = WIDE * SCALE / 2
    pen = ImageDraw.Draw(ground)
    if random.random() < .7:  # the post
        thick = radius * random.uniform(.04, .1)
        pen.rectangle((middle - thick, 0, middle + thick, TALL * SCALE), fill=round(random.randint(70, 190) * light))
    if random.random() < .15:  # a second plate is read, too: then another one hangs above it
        w, edge = radius * random.uniform(.5, 1.08), radius * random.uniform(.05, .3)
        pen.rounded_rectangle((middle - w, -radius, middle + w, edge - radius * .1), radius * .08, fill=round(random.randint(190, 250) * light), outline=40, width=3)
    else:
        pen.ellipse((middle - radius, -radius * (1 + FROM), middle + radius, radius * (1 - FROM)), fill=round(random.randint(60, 230) * light))
    said = ""
    if text:
        said, lines = say()
        top = radius * (1 - FROM) + radius * random.uniform(.0, .3)
        h = _plate(ground, lines, fonts, middle + radius * random.uniform(-.06, .06), top, radius, light)
        if random.random() < .25:  # a second plate: read by a look of its own
            _plate(ground, say()[1], fonts, middle, top + h + radius * random.uniform(.02, .1), radius, light)
    return blurred(ground), said


def _mosaic(ground):
    """As a sensor sees it: each pixel only one colour, the others guessed from beside it."""
    grey = np.asarray(ground, float)
    y, x = np.indices(grey.shape)
    red, blue = (y % 2 == 0) & (x % 2 == 0), (y % 2 == 1) & (x % 2 == 1)
    out = 0
    for has, share in ((red, .299), (~red & ~blue, .587), (blue, .114)):
        total, weight = np.zeros_like(grey), np.zeros_like(grey)
        for dy, dx, v in [(0, 0, 4), (0, 1, 2), (0, -1, 2), (1, 0, 2), (-1, 0, 2), (1, 1, 1), (1, -1, 1), (-1, 1, 1), (-1, -1, 1)]:
            seen = np.roll(has, (dy, dx), (0, 1))
            total += v * seen * np.roll(grey, (dy, dx), (0, 1))
            weight += v * seen
        out = out + share * np.where(has, grey, total / weight)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def blurred(ground):
    """Turned a little, moved, and with as many pixels as the camera has for it."""
    w, h = ground.size
    a, zoom = np.deg2rad(random.gauss(0, 4)), random.uniform(.86, 1.18)
    c, s, squeeze = np.cos(a) * zoom, np.sin(a) * zoom, random.uniform(.95, 1.2)
    ox, oy = random.uniform(-.07, .07) * w, random.uniform(-.1, .1) * h
    m = (c * squeeze, s, w / 2 - c * squeeze * w / 2 - s * h / 2 + ox, -s * squeeze, c, h / 2 + s * squeeze * w / 2 - c * h / 2 + oy)
    ground = ground.transform((w, h), Image.AFFINE, m, Image.BILINEAR, fillcolor=int(np.asarray(ground).mean()))
    # The sign is so many pixels wide in the picture.
    pixels = random.choice([random.randint(40, 70), random.randint(44, 90), random.randint(60, 200)])
    small = (max(24, round(pixels * SIDE)), max(12, round(pixels * SIDE * TALL / WIDE)))
    ground = ground.filter(ImageFilter.GaussianBlur(w / small[0] * random.uniform(.1, .8))).resize(small, Image.BILINEAR)
    if random.random() < .5:
        ground = _mosaic(ground)
    if random.random() < .3:  # most cameras make the edges harder
        ground = ground.filter(ImageFilter.UnsharpMask(random.uniform(.6, 1.5), random.randint(40, 160), 0))
    grain = np.random.normal(0, random.uniform(0, 7), (small[1], small[0]))
    bright = random.uniform(1, 2.2) if random.random() < .2 else 1  # too much light: the white runs over
    return as_patch(np.clip(np.asarray(ground, float) * bright + grain, 0, 255))


def as_patch(grey):
    """The same as platePatch in sign_plate.cpp."""
    fit = np.asarray(Image.fromarray(grey.astype(np.float32)).resize((WIDE, TALL), Image.BILINEAR), float)
    low, high = np.percentile(fit, [4, 96])
    return np.clip(np.round(40 + (fit - low) / max(12, high - low) * 175), 0, 255).astype(np.uint8)


def fonts_in(folder):
    return [str(p) for p in Path(folder).rglob("DINish*-*.ttf") if p.stem.split("-")[1] in ("Medium", "Regular", "SemiBold", "Bold")]
