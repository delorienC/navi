"""Real photos of signs with the answer of the driver, for tool/train_plate_net.py.

A folder holds upright photos and answers.json: {"photo.png": {"sign": [left, top, right,
bottom], "plate": "^2km^"}, ...}. [sign] is the outer edge of the sign, not of the plate;
what a plate says is written with ALPHABET of tool/draw_plates.py, "" for no plate. A plate
nobody could read is left out. The photos stay on this computer and in no repository.
"""
import hashlib
import json
from pathlib import Path

HELD = 4  # one photo of so many is never learned from


def is_held(name):
    """Always the same answer for a photo, whatever others come later."""
    return hashlib.sha256(name.encode()).digest()[0] % HELD == 0


def answers(folder, alphabet):
    """(path, sign, text) of each photo: those to learn from, and those only for measuring."""
    learn, held = [], []
    for name, a in sorted(json.loads((Path(folder) / "answers.json").read_text()).items()):
        text, sign = a["plate"], tuple(a["sign"])
        if Path(name).name != name or not (Path(folder) / name).is_file():
            raise ValueError("no such photo: " + name)
        if set(text) - set(alphabet):
            raise ValueError("%s: cannot be written: %r" % (name, text))
        if len(sign) != 4 or sign[2] <= sign[0] or sign[3] <= sign[1]:
            raise ValueError("%s: no place of a sign: %r" % (name, sign))
        (held if is_held(name) else learn).append((Path(folder) / name, sign, text))
    return learn, held
