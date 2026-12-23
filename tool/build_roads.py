"""Builds one road pack per German state from free OpenStreetMap extracts.

    pip install osmium
    python tool/build_roads.py RAW_DIR OUT_DIR hessen bayern ...

RAW_DIR holds <state>.osm.pbf and <state>.poly from
https://download.geofabrik.de/europe/germany/ (no account, no key; ODbL,
(c) OpenStreetMap contributors). OUT_DIR gets <state>.roads, index.json,
states.json (for the app's assets) and README.md. See
lib/services/road_pack.dart for the reader.

Cells on a border are put together from the state and its neighbours and are
written whole into both files, so no drive across a border meets a gap. Build
a state together with all neighbours whose extract lies in RAW_DIR: a border
cell that no extract covers completely is left out.

Layout, little endian:
  8 bytes  b"NAVIRD02"
  u32 n, n bytes   zlib JSON: date, tags (list of tag sets), names
  u32 count, then per cell i32 y, i32 x, u32 offset, u32 length (sorted)
  the cells, offsets counted from here: each zlib of varints
    number of ways, by id; per way: step to its id, tag set, name, ref,
    points, first point and steps (lat, lon) in 1e-5 degrees, zigzag
    number of turn rules; per rule: from way, to way, only, lat, lon
    number of closed points; per point: lat, lon
Field and forest tracks are left out, and points that move the line by less
than a metre (not on roads at a border): both together are two thirds of the
size. Points where roads meet always stay.
"""
import json
import os
import pickle
import struct
import subprocess
import sys
import zlib

import road_extract
import road_index


def varint(out, v):
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    out.append(v)


def signed(out, v):
    varint(out, v << 1 if v >= 0 else (-v << 1) - 1)


class Table(dict):
    """Gives every value a number; 0 is the empty one."""
    def __init__(self, first):
        super().__init__({first: 0})

    def number(self, v):
        return self.setdefault(v, len(self))


def write(target, date, cells):
    """[cells]: (y, x) -> (ways by id, set of rules, set of closed points)."""
    tags, names = Table(()), Table('')
    body, index = bytearray(), bytearray()
    for y, x in sorted(cells):
        ways, rules, closed = cells[y, x]
        out = bytearray()
        varint(out, len(ways))
        last = 0
        for i in sorted(ways):
            kinds, name, ref, pts = ways[i]
            for v in (i - last, tags.number(kinds), names.number(name), names.number(ref), len(pts)):
                varint(out, v)
            last = i
            a = o = 0
            for la, lo in pts:
                signed(out, la - a)
                signed(out, lo - o)
                a, o = la, lo
        varint(out, len(rules))
        for rule in sorted(rules):
            for v in rule:
                varint(out, v)
        varint(out, len(closed))
        for point in sorted(closed):
            for v in point:
                varint(out, v)
        packed = zlib.compress(bytes(out), 9)
        index += struct.pack('<iiII', y, x, len(body), len(packed))
        body += packed
    head = zlib.compress(json.dumps({'date': date, 'tags': [dict(t) for t in tags], 'names': list(names)},
                                    ensure_ascii=False, separators=(',', ':')).encode(), 9)
    with open(target + '.tmp', 'wb') as f:
        f.write(b'NAVIRD02' + struct.pack('<I', len(head)) + head + struct.pack('<I', len(cells)) + index + body)
    os.replace(target + '.tmp', target)


def join(target, own, others):
    """Writes the pack of the state of the part [own]; [others] are the parts
    of the neighbours, of which only the cells on the common border are used."""
    with open(own, 'rb') as f:
        head = pickle.load(f)
        cells = pickle.load(f)
    border, whole = [head], {}
    for path in others:
        with open(path, 'rb') as f:
            border.append(pickle.load(f))
            # A cell that lies wholly inside the neighbour is taken as it is.
            inner = pickle.load(f)
            for key in head['border'].keys() & inner.keys():
                whole.setdefault(key, inner[key])
            del inner
    covered = road_extract.Corners([p['rings'] for p in border])
    for key in head['border']:
        if key in whole:
            cells[key] = whole[key]
            continue
        if not covered.complete(key):
            continue  # a part of the cell is in no extract given
        ways, rules, closed = {}, set(), set()
        for part in border:
            found = part['border'].get(key)
            if found is None:
                continue
            for i, way in found[0].items():
                if i not in ways or len(way[3]) > len(ways[i][3]):
                    ways[i] = way
            rules |= found[1]
            closed |= found[2]
        cells[key] = (ways, rules, closed)
    write(target, head['date'], cells)
    return len(cells)


def main(raw, out, *states):
    os.makedirs(out, exist_ok=True)
    parts = os.path.join(raw, 'parts')
    os.makedirs(parts, exist_ok=True)
    there = [s for s in road_index.NAMES if os.path.exists(os.path.join(raw, s + '.osm.pbf'))]
    boxes = {s: road_extract.box(road_extract.outline(os.path.join(raw, s + '.poly'))) for s in there}
    near = {s: [o for o in there if o != s and road_extract.overlap(boxes[s], boxes[o])] for s in states}
    for s in sorted(set(states).union(*near.values())):
        source, part = os.path.join(raw, s + '.osm.pbf'), os.path.join(parts, s + '.part')
        if os.path.exists(part) and os.path.getmtime(part) > os.path.getmtime(source):
            continue
        print('reading', s, flush=True)
        # An own process: the memory of one state is free before the next.
        subprocess.run([sys.executable, road_extract.__file__, source,
                        os.path.join(raw, s + '.poly'), part], check=True)
    for s in states:
        target = os.path.join(out, s + '.roads')
        count = join(target, os.path.join(parts, s + '.part'), [os.path.join(parts, o + '.part') for o in near[s]])
        print(f'{s}: {count} cells, {os.path.getsize(target)} bytes', flush=True)
    road_index.write(raw, out)


if __name__ == '__main__':
    main(*sys.argv[1:])
