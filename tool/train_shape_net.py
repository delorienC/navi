#!/usr/bin/env python3
"""Teaches the net that tells the other signs apart and writes sign_shape_weights.dart.

    dart run tool/dump_shape_patches.dart <GTSDB folder> <GTSRB Images folder> <work folder>
    python3 tool/train_shape_net.py <work folder>

Needs numpy and torch. Only photos: the German Traffic Sign Benchmarks, see
tool/train_sign_net.py. The kinds are those of SeenSign.
"""
import sys
from pathlib import Path

import numpy as np
import torch

from train_sign_net import learn, load, write

KINDS, PLANES, HIDDEN = 26, 3, 48
OUT = Path(__file__).resolve().parent.parent / "lib/services/sign_reader/sign_shape_weights.dart"


def main():
    work = Path(sys.argv[1])
    torch.manual_seed(1)
    torch.set_num_threads(14)
    px, py, _, _ = load(work / "shape_photos.bin", PLANES)
    cx, cy, track, _ = load(work / "shape_crops.bin", PLANES)
    held = track % 7 == 0  # whole tracks: pictures of one sign are alike
    x, y = np.concatenate([px, cx[~held]]), np.concatenate([py, cy[~held]])
    source = np.concatenate([np.zeros(len(py), int), np.ones((~held).sum(), int)])
    weight = np.zeros(len(y))
    for s, none, share in ((0, .38, .2), (1, .12, .3)):
        mine = source == s
        weight[mine & (y == 0)] = none / (mine & (y == 0)).sum()
        there = [k for k in range(1, KINDS) if (mine & (y == k)).any()]
        for kind in there:
            some = mine & (y == kind)
            weight[some] = share / len(there) / some.sum()
    model = learn(torch.tensor(x), torch.tensor(y), weight, 9, PLANES, HIDDEN, KINDS)
    with torch.no_grad():
        p = torch.cat([model(part.float() / 255).softmax(1) for part in torch.tensor(cx[held]).split(4096)]).numpy()
    truth, sure, said = cy[held], p.max(1), p.argmax(1)
    for least in (.8, .9, .95):
        read, sign = (sure >= least) & (said > 0), truth > 0
        print("sure %.2f: right %.1f %%, other sign %.2f %%, of none read as one %.2f %%" % (
            least, 100 * (read & sign & (said == truth)).sum() / sign.sum(),
            100 * (read & sign & (said != truth)).sum() / sign.sum(), 100 * (read & ~sign).sum() / (~sign).sum()))
    for kind in range(1, KINDS):
        mine = truth == kind
        print(kind, "n", mine.sum(), "right %.1f %%" % (100 * (said[mine] == kind).mean()))
    write(model, OUT, "signShapeWeights", "tool/train_shape_net.py", "sign_shape_net.dart")


if __name__ == "__main__":
    main()
