#!/usr/bin/env python3
"""Teaches the net that reads the number on a sign and writes sign_net_weights.dart.

    dart run tool/dump_sign_patches.dart <GTSDB folder> <GTSRB Images folder> <work folder>
    python3 tool/train_sign_net.py <GTSDB folder> <work folder> <folder with the DINish fonts>

Needs numpy, Pillow and torch (none of them is part of the app). The photos are the
German Traffic Sign Benchmarks, free for any purpose (Houben et al., Stallkamp et al.).
With "--without 7,12" those limits are learned from drawn signs only and measured on
photos: so well are read the limits of which there are no photos.
"""
import base64
import random
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from torch import nn

from draw_signs import BIG, OTHERS, draw_sign

KINDS = 14  # 0: no limit, else km/h / 10
OUT = Path(__file__).resolve().parent.parent / "lib/services/sign_reader/sign_net_weights.dart"


def load(path, planes=2):
    raw = np.fromfile(path, np.uint8).reshape(-1, 4 + planes * 32 * 32)
    track = raw[:, 2].astype(int) + raw[:, 3].astype(int) * 256
    return raw[:, 4:].reshape(-1, planes, 32, 32), raw[:, 0].astype(int), track, raw[:, 1].astype(int)


def _drawn(job):
    seed, count, photos, fonts = job
    random.seed(seed)
    np.random.seed(seed)
    grounds, xs, ys = [], [], []
    for _ in range(12):
        photo = Image.open(Path(photos) / ("%05d.ppm" % random.randrange(600)))
        for _ in range(25):
            s = random.randint(20, 200)
            x, y = random.randrange(photo.width - s), random.randrange(photo.height - s)
            grounds.append(photo.crop((x, y, x + s, y + s)).resize((BIG, BIG)))
    for _ in range(count):
        kind = random.randrange(KINDS + 2)
        kind = kind if kind < KINDS else random.choice([1, 4, 9, 11, 13])
        text = str(kind * 10) if kind else random.choice(OTHERS)
        xs.append(draw_sign(text, fonts, random.choice(grounds))[0])
        ys.append(kind)
    return np.array(xs), np.array(ys)


def drawn(count, photos, fonts, first=0):
    with Pool(12) as pool:
        parts = pool.map(_drawn, [(first + k, count // 24, photos, fonts) for k in range(24)])
    return np.concatenate([p[0] for p in parts]), np.concatenate([p[1] for p in parts])


def net(planes, hidden, kinds):
    layer = lambda a, b, k, s: [nn.Conv2d(a, b, k, s, k // 2, bias=False), nn.BatchNorm2d(b), nn.ReLU()]
    return nn.Sequential(
        *layer(planes, 12, 5, 2), *layer(12, 16, 3, 1), nn.MaxPool2d(2), *layer(16, 24, 3, 1), nn.MaxPool2d(2),
        nn.Flatten(), nn.Dropout(.2), nn.Linear(384, hidden), nn.ReLU(), nn.Linear(hidden, kinds))


def shaken(x):
    """A little moved, larger, turned, lighter: never the same picture twice."""
    n = len(x)
    a, s = torch.randn(n) * .05, 1 + (torch.rand(n, 2) - .5) * .16
    m = torch.zeros(n, 2, 3)
    m[:, 0, 0], m[:, 0, 1] = torch.cos(a) * s[:, 0], torch.sin(a)
    m[:, 1, 0], m[:, 1, 1] = -torch.sin(a), torch.cos(a) * s[:, 1]
    m[:, :, 2] = (torch.rand(n, 2) - .5) * .12
    x = nn.functional.grid_sample(x, nn.functional.affine_grid(m, x.shape, align_corners=False),
                                  padding_mode="border", align_corners=False)
    gain, lift = 1 + (torch.rand(n, x.shape[1], 1, 1) - .5) * .4, (torch.rand(n, x.shape[1], 1, 1) - .5) * .2
    return (x * gain + lift + torch.randn_like(x) * .03 * torch.rand(n, 1, 1, 1)).clamp(0, 1)


def learn(x, y, weight, epochs, planes=2, hidden=40, kinds=KINDS):
    model, batch = net(planes, hidden, kinds), 512
    steps = epochs * (len(x) // batch)
    best = torch.optim.AdamW(model.parameters(), 3e-3, weight_decay=2e-3)
    plan = torch.optim.lr_scheduler.OneCycleLR(best, 6e-3, total_steps=steps)
    pick = torch.utils.data.WeightedRandomSampler(weight, steps * batch)
    model.train()
    for at in torch.tensor(list(pick)).split(batch):
        loss = nn.functional.cross_entropy(model(shaken(x[at].float() / 255)), y[at], label_smoothing=.03)
        best.zero_grad()
        loss.backward()
        best.step()
        plan.step()
    return model.eval()


def folded(model):
    """Weights and biases of each layer, with the normalisation worked in."""
    parts, layers = [], list(model)
    for i, layer in enumerate(layers):
        if isinstance(layer, nn.Conv2d):
            norm = layers[i + 1]
            scale = norm.weight / torch.sqrt(norm.running_var + norm.eps)
            parts.append((layer.weight * scale[:, None, None, None], norm.bias - norm.running_mean * scale))
        elif isinstance(layer, nn.Linear):
            parts.append((layer.weight, layer.bias))
    return [(w.detach().numpy().reshape(len(w), -1), b.detach().numpy()) for w, b in parts]


def write(model, out=OUT, name="signNetWeights", by="tool/train_sign_net.py", used="sign_net.dart"):
    """Per output its scale and its bias (4 bytes each), then its weights in one byte each."""
    data = bytearray()
    for w, b in folded(model):
        for row, bias in zip(w, b):
            scale = max(abs(row).max(), 1e-9) / 127
            data += np.array([scale, bias], "<f4").tobytes() + np.round(row / scale).astype(np.int8).tobytes()
    text = base64.b64encode(bytes(data)).decode()
    lines = ["// Generated by %s; do not edit by hand." % by, "",
             "/// The weights of the net in %s, base64." % used, "const %s =" % name]
    lines += ["    '%s'" % text[i:i + 113] for i in range(0, len(text), 113)]
    lines[-1] += ";"
    out.write_text("\n".join(lines) + "\n")
    print("bytes", len(data), "lines", len(lines))


def main():
    photos, work, fonts = sys.argv[1:4]
    without = {int(k) for k in sys.argv[5].split(",")} if "--without" in sys.argv else set()
    torch.manual_seed(1)
    torch.set_num_threads(12)
    px, py, _, _ = load(Path(work) / "photos.bin")
    cx, cy, track, width = load(Path(work) / "crops.bin")
    held = track % 7 == 0  # whole tracks: pictures of one sign are alike
    dx, dy = drawn(72000, photos, fonts)
    keep_p = np.array([k not in without for k in py])
    keep_c = ~held & np.array([k not in without for k in cy])
    x = np.concatenate([px[keep_p], cx[keep_c], dx])
    y = np.concatenate([py[keep_p], cy[keep_c], dy])
    source = np.concatenate([np.full(keep_p.sum(), 0), np.full(keep_c.sum(), 1), np.full(len(dy), 2)])
    weight = np.zeros(len(y))
    for s, share in ((0, .3), (1, .35), (2, .35)):
        mine = source == s
        for kind in range(KINDS):
            some = mine & (y == kind)
            if some.any():
                weight[some] = share * (.45 if kind == 0 else .55 / 8) / some.sum()
    model = learn(torch.tensor(x), torch.tensor(y), weight, 14)
    with torch.no_grad():
        p = model(torch.tensor(cx[held]).float() / 255).softmax(1).numpy()
    truth, sure, said = cy[held], p.max(1), p.argmax(1)
    for least in (.5, .8, .9, .95):
        read = (sure >= least) & (said > 0)
        limit = truth > 0
        print("sure %.2f: read right %.1f %%, other limit %.2f %%, of no limits read as one %.2f %%" % (
            least, 100 * (read & limit & (said == truth)).sum() / limit.sum(),
            100 * (read & limit & (said != truth)).sum() / limit.sum(), 100 * (read & ~limit).sum() / (~limit).sum()))
    for kind in sorted(set(truth)):
        mine = truth == kind
        print(kind * 10, "n", mine.sum(), "right %.1f %%" % (100 * (said[mine] == kind).mean()))
    if not without:
        write(model)


if __name__ == "__main__":
    main()
