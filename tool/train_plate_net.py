#!/usr/bin/env python3
"""Teaches the net that reads the plate below a sign and writes plate_weights.inc.

    python3 tool/train_plate_net.py <GTSDB folder> <folder with the DINish fonts> [steps] [--more] [--last]
        [--photos <folder>]

Needs numpy, Pillow and torch (none of them is part of the app). It learns from drawn
plates (tool/draw_plates.py) on photos of the German Traffic Sign Detection Benchmark,
and from the places below its signs that have no plate, see tool/plates.json. With
--photos also from real ones with the answers of the driver, see tool/real_plates.py.
"""
import json
import random
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from torch import nn

from draw_plates import ALPHABET, FROM, SIDE, TALL, TO, WIDE, as_patch, blurred, draw, fonts_in
from real_plates import answers
from train_sign_net import folded

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "android/app/src/main/cpp/plate_weights.inc"
KINDS = len(ALPHABET) + 1  # 0: nothing here
LAST = 599  # the photos after it are only for measuring
OWN = .15  # the share of the pictures that come from the photos of the driver


def below(photo, box):
    """The part of the photo below the sign in [box]: left, top, right, bottom."""
    l, t, r, b = box
    x, y, radius = (l + r) / 2, (t + b) / 2, (b - t) / 2
    return photo.crop((round(x - SIDE * radius), round(y + FROM * radius), round(x + SIDE * radius), round(y + TO * radius)))


def boxes(photos):
    out = {}
    for line in (Path(photos) / "gt.txt").read_text().split():
        name, *n = line.split(";")
        out.setdefault(int(name[:5]), []).append(tuple(map(int, n[:4])))
    return out


def _some(job):
    seed, count, photos, fonts, own = job
    random.seed(seed)
    np.random.seed(seed)
    signs, plates = boxes(photos), json.loads((HERE / "plates.json").read_text())
    grounds, bare = [], []
    for n in random.sample(range(LAST + 1), 40):
        photo = Image.open(Path(photos) / ("%05d.ppm" % n)).convert("L")
        for _ in range(12):
            w = random.randint(40, 300)
            x, y = random.randrange(photo.width - w), random.randrange(photo.height - w // 2)
            grounds.append(photo.crop((x, y, x + w, y + w // 2)))
        for k, box in enumerate(signs.get(n, [])):
            if box[3] - box[1] >= 24 and "%d.%d" % (n, k) not in plates:
                bare.append(below(photo, box))
    own = [(below(Image.open(path).convert("L"), sign), text) for path, sign, text in random.sample(own, min(len(own), 200))]
    xs, ys = [], []
    for _ in range(count):
        if own and random.random() < OWN:
            part, text = random.choice(own)
            xs.append(blurred(part.resize((WIDE * 3, TALL * 3))))
            ys.append(text)
            continue
        kind = random.random()
        if kind < .1 and bare:
            xs.append(blurred(random.choice(bare).resize((WIDE * 3, TALL * 3))))
            ys.append("")
        else:
            patch, said = draw(random.choice(grounds), fonts, kind > .22)
            xs.append(patch)
            ys.append(said)
    return np.array(xs), ys


def net():
    fold = lambda a, b, k, s: [nn.Conv2d(a, b, k, s, k // 2, bias=False), nn.BatchNorm2d(b), nn.ReLU()]
    low = lambda: nn.MaxPool2d((2, 1))
    return nn.Sequential(*fold(1, 20, 5, 2), *fold(20, 32, 3, 1), low(), *fold(32, 48, 3, 1), low(),
                         *fold(48, 64, 3, 1), low(), nn.Dropout2d(.05),
                         nn.Conv2d(64, 96, (4, 5), 1, (0, 2), bias=False), nn.BatchNorm2d(96), nn.ReLU(), nn.Conv2d(96, KINDS, 1))


def said(out):
    """What the net reads in each patch, and how sure it is of the least sure letter."""
    p = out.softmax(1)[:, :, 0].permute(0, 2, 1)
    texts = []
    for part in p.numpy():
        text, least, before = "", 1.0, 0
        for column in part:
            k = int(column.argmax())
            if k and k != before:
                text += ALPHABET[k - 1]
                least = min(least, float(column[k]))
            elif k and k == before:
                pass
            before = k
        texts.append((text, least))
    return texts


def measure(model, x, y, name):
    with torch.no_grad():
        got = [t for part in torch.tensor(x).split(2048) for t in said(model(part[:, None].float() / 255))]
    right = sum(g == t for (g, _), t in zip(got, y))
    print(name, "n", len(y), "right %.1f %%" % (100 * right / len(y)), flush=True)
    return got


def driven(model, held):
    """How it reads the photos of the driver that it has never learned from."""
    if held:
        xs = [as_patch(np.asarray(below(Image.open(path).convert("L"), sign), float)) for path, sign, _ in held]
        measure(model, np.array(xs), [text for *_, text in held], "own photos, held back")


def go_on(model, old):
    """Takes over the net [old]; letters that are new since then begin with nothing."""
    now = model.state_dict()
    for name, of in old.items():
        if now[name].shape != of.shape:
            now[name].zero_()
            now[name][:of.shape[0]] = of
            if name.endswith("bias"):
                now[name][of.shape[0]:] = -6
        else:
            now[name] = of
    model.load_state_dict(now)


def real(model, photos, first, last):
    """How it reads the real plates of the photos [first] to [last], and the signs without one."""
    plates = json.loads((HERE / "plates.json").read_text())
    xs, names, truth = [], [], []
    for n, found in sorted(boxes(photos).items()):
        for k, box in enumerate(found):
            name = "%d.%d" % (n, k)
            if first <= n <= last and box[3] - box[1] >= 40 and plates.get(name, "") is not None:
                xs.append(as_patch(np.asarray(below(Image.open(Path(photos) / ("%05d.ppm" % n)).convert("L"), box), float)))
                names.append(name)
                truth.append(plates.get(name, ""))
    got = measure(model, np.array(xs), truth, "real %d-%d" % (first, last))
    tally = {}
    for name, t, (g, sure) in zip(names, truth, got):
        taken = g if sure >= .4 else "?"
        says = "right" if taken == t else "silent" if taken in ("", "?") else "WRONG"
        kind = "none" if t == "" else "other" if t == "?" else "plate"
        tally[kind, says] = tally.get((kind, says), 0) + 1
        if kind == "plate" and says != "right" or says == "WRONG":
            print("  ", name, repr(t), "read as", repr(g), "%.2f" % sure)
    print("  ", tally, flush=True)


def write(model):
    data = bytearray()
    for w, b in folded(model):
        for row, bias in zip(w, b):
            scale = max(abs(row).max(), 1e-9) / 127
            data += np.array([scale, bias], "<f4").tobytes() + np.round(row / scale).astype(np.int8).tobytes()
    lines, line = ["// Generated by tool/train_plate_net.py; do not edit by hand."], ""
    for v in data:
        if len(line) + len(str(v)) + 1 > 113:
            lines.append(line)
            line = ""
        line += "%d," % v
    OUT.write_text("\n".join(lines + [line]) + "\n")
    print("bytes", len(data))


def main():
    photos, fonts = sys.argv[1], fonts_in(sys.argv[2])
    steps = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else 8000
    learn, held = answers(sys.argv[sys.argv.index("--photos") + 1], ALPHABET) if "--photos" in sys.argv else ([], [])
    torch.manual_seed(1)
    torch.set_num_threads(6)
    model, batch, rate = net(), 128, 4e-3
    if "--more" in sys.argv:  # goes on with the net of the last time
        go_on(model, torch.load(Path(sys.argv[2]) / "plate_net.pt"))
        rate = 1.5e-3
    best = torch.optim.AdamW(model.parameters(), 2e-3, weight_decay=1e-3)
    plan = torch.optim.lr_scheduler.OneCycleLR(best, rate, total_steps=steps)
    lose = nn.CTCLoss(zero_infinity=True)
    with Pool(4) as pool:
        tx, ty = _some((10 ** 6, 2000, photos, fonts, []))
        first = 10 ** 5 * ("--more" in sys.argv)  # other pictures than the last time
        jobs = ((first + k, 2048, photos, fonts, learn) for k in range(steps * batch // 2048 + 1))
        at = 0
        for x, y in pool.imap_unordered(_some, jobs):
            for part in range(0, len(y), batch):
                if at == steps:
                    break
                model.train()
                out = model(torch.tensor(x[part:part + batch])[:, None].float() / 255)[:, :, 0].permute(2, 0, 1).log_softmax(2)
                texts = y[part:part + batch]
                goal = torch.tensor([ALPHABET.index(c) + 1 for t in texts for c in t])
                loss = lose(out, goal, torch.full((len(texts),), out.shape[0]), torch.tensor([len(t) for t in texts]))
                best.zero_grad()
                loss.backward()
                nn.utils.clip_grad_norm_(model.parameters(), 5)
                best.step()
                plan.step()
                at += 1
                if at % 500 == 0:
                    print(at, "loss %.3f" % loss.item(), flush=True)
                    torch.save(model.state_dict(), Path(sys.argv[2]) / "plate_net.pt")  # nothing is lost if it is stopped
                    measure(model.eval(), tx, ty, "drawn")
    model.eval()
    torch.save(model.state_dict(), Path(sys.argv[2]) / "plate_net.pt")
    write(model)
    driven(model, held)
    real(model, photos, 0, LAST)
    if "--last" in sys.argv:  # only for the net that is kept
        real(model, photos, LAST + 1, 899)


if __name__ == "__main__":
    main()
