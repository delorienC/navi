"""Builds the road pack of the app from a free OpenStreetMap extract.

    pip install osmium
    python tool/build_roads.py hessen.osm.pbf hessen.poly assets/roads/hessen.roads

Extracts: https://download.geofabrik.de (no account, no key; ODbL,
(c) OpenStreetMap contributors). See lib/services/road_pack.dart for the reader.

Layout, little endian:
  8 bytes  b"NAVIRD02"
  u32 n, n bytes   zlib JSON: date, tags (list of tag sets), names
  u32 count, then per cell i32 y, i32 x, u32 offset, u32 length (sorted)
  the cells, offsets counted from here: each zlib of varints
    number of ways, by id; per way: step to its id, tag set, name, ref,
    points, first point and steps (lat, lon) in 1e-5 degrees, zigzag
    number of turn rules; per rule: from way, to way, only, lat, lon
    number of closed points; per point: lat, lon
Only cells that lie completely inside the outline are written. Field and forest
tracks are left out, and points that move the line by less than a metre: both
together are two thirds of the size. Points where roads meet always stay.
"""
import datetime
import json
import math
import struct
import sys
import zlib
from collections import defaultdict

import osmium

KEPT = ('highway', 'maxspeed', 'maxspeed:forward', 'maxspeed:backward', 'maxspeed:conditional',
        'oneway', 'junction', 'zone:traffic', 'access', 'vehicle', 'motor_vehicle')
SKIPPED = set('footway path steps cycleway pedestrian bridleway corridor platform proposed construction '
              'raceway bus_guideway elevator track'.split())
YARDS = {'driveway', 'parking_aisle', 'drive-through', 'emergency_access'}
OPEN_BARRIERS = {'no', 'entrance', 'toll_booth', 'border_control', 'height_restrictor', 'cattle_grid', 'kerb'}
LAT, LON = 0.01, 0.015  # as WayCells
UNIT = 1e5  # steps per degree, about a metre
TOLERANCE = 1.0  # metres


def cell(lat, lon):
    return math.floor(lat / LAT), math.floor(lon / LON)


def varint(out, v):
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    out.append(v)


def signed(out, v):
    varint(out, v << 1 if v >= 0 else (-v << 1) - 1)


def unit(v):
    return round(v * UNIT)


def thin(pts, keep):
    """Leaves out points less than TOLERANCE metres off the line (Douglas-Peucker)."""
    out = {0, len(pts) - 1} | {i for i, p in enumerate(pts) if p[0] in keep}
    marks = sorted(out)
    stack = list(zip(marks, marks[1:]))
    wide = math.cos(math.radians(pts[0][1])) * 111195
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        ay, ax = pts[a][1] * 111195, pts[a][2] * wide
        dy, dx = pts[b][1] * 111195 - ay, pts[b][2] * wide - ax
        size = dy * dy + dx * dx
        worst, at = 0, 0
        for i in range(a + 1, b):
            y, x = pts[i][1] * 111195 - ay, pts[i][2] * wide - ax
            t = max(0, min(1, (y * dy + x * dx) / size)) if size else 0
            d = math.hypot(y - t * dy, x - t * dx)
            if d > worst:
                worst, at = d, i
        if worst > TOLERANCE:
            out.add(at)
            stack += [(a, at), (at, b)]
    return [(pts[i][0], unit(pts[i][1]), unit(pts[i][2])) for i in sorted(out)]


class Table(dict):
    """Gives every value a number; 0 is the empty one."""
    def __init__(self, first):
        super().__init__({first: 0})

    def number(self, v):
        return self.setdefault(v, len(self))


def outline(path):
    rings, ring = [], None
    for line in open(path):
        p = line.split()
        if len(p) == 2:
            ring.append((float(p[1]), float(p[0])))
        elif p and p[0] == 'END':
            if ring:
                rings.append(ring)
            ring = None
        else:
            ring = []
    return rings


def inside(rings, lat, lon):
    hit = False
    for r in rings:
        for (a, b), (c, d) in zip(r, r[1:] + r[:1]):
            if (a > lat) != (c > lat) and lon < (d - b) * (lat - a) / (c - a) + b:
                hit = not hit
    return hit


class Roads(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.ways, self.rules, self.closed = {}, [], {}
        self.tags, self.names = Table(()), Table('')

    def node(self, n):
        b = n.tags.get('barrier')
        if b and b not in OPEN_BARRIERS:
            may = n.tags.get('motor_vehicle') or n.tags.get('vehicle') or n.tags.get('access')
            if may in ('no', 'private') or (may is None and b in ('bollard', 'block', 'jersey_barrier', 'cycle_barrier')):
                self.closed[n.id] = (unit(n.location.lat), unit(n.location.lon))

    def way(self, w):
        kind = w.tags.get('highway')
        if not kind or kind in SKIPPED or w.tags.get('service') in YARDS or w.tags.get('area') == 'yes':
            return
        pts = [(n.ref, n.lat, n.lon) for n in w.nodes if n.location.valid()]
        if len(pts) < 2:
            return
        tags = tuple((k, w.tags[k]) for k in KEPT if k in w.tags)
        self.ways[w.id] = (self.tags.number(tags), self.names.number(w.tags.get('name', '')),
                           self.names.number(w.tags.get('ref', '')), pts)

    def relation(self, r):
        if r.tags.get('type') != 'restriction':
            return
        rule = r.tags.get('restriction') or r.tags.get('restriction:motorcar') or ''
        if not rule.startswith(('no_', 'only_')) or 'motorcar' in r.tags.get('except', ''):
            return
        part = defaultdict(list)
        for m in r.members:
            part[m.role].append((m.type, m.ref))
        via = part['via']
        if len(via) == 1 and via[0][0] == 'n':  # rules over a whole road between are left out
            for _, a in part['from']:
                for _, b in part['to']:
                    self.rules.append((a, via[0][1], b, rule.startswith('only_')))


def main(source, poly, target):
    roads = Roads()
    roads.apply_file(source, locations=True)
    rings = outline(poly)
    used, keep = set(), set(roads.closed)
    for *_, pts in roads.ways.values():
        for node, _, _ in pts:
            (keep if node in used else used).add(node)
    keep.update(node for _, node, _, _ in roads.rules)
    for i, (tags, name, ref, pts) in roads.ways.items():
        roads.ways[i] = (tags, name, ref, thin(pts, keep))
    good = {}

    def complete(c):
        if c not in good:
            y, x = c
            good[c] = all(inside(rings, (y + a) * LAT, (x + b) * LON) for a in (0, 1) for b in (0, 1))
        return good[c]

    cells, where = defaultdict(list), {}
    for i, (tags, name, ref, pts) in roads.ways.items():
        touched = set()
        for k, (node, la, lo) in enumerate(pts):
            where[node] = (la, lo)
            touched.add(cell(la / UNIT, lo / UNIT))
            if k:  # a long step passes through cells without a point there
                _, a, o = pts[k - 1]
                parts = max(abs(la - a) // 200, abs(lo - o) // 300)
                for t in range(1, parts):
                    touched.add(cell((a + (la - a) * t / parts) / UNIT, (o + (lo - o) * t / parts) / UNIT))
        for c in touched:
            if complete(c):
                cells[c].append(i)
    rules, closed = defaultdict(list), defaultdict(list)
    for a, node, b, only in roads.rules:
        if node in where and a in roads.ways and b in roads.ways:
            la, lo = where[node]
            rules[cell(la / UNIT, lo / UNIT)].append((a, b, only, la, lo))
    for node, (la, lo) in roads.closed.items():
        if node in where:
            closed[cell(la / UNIT, lo / UNIT)].append((la, lo))

    # Empty cells inside the outline count, too: nothing is missing there.
    lats = [p[0] for r in rings for p in r]
    lons = [p[1] for r in rings for p in r]
    (y0, x0), (y1, x1) = cell(min(lats), min(lons)), cell(max(lats), max(lons))
    keys = [c for c in ((y, x) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)) if complete(c)]
    body, index = bytearray(), bytearray()
    for y, x in keys:
        out = bytearray()
        varint(out, len(cells[y, x]))
        last = 0
        for i in sorted(cells[y, x]):
            tags, name, ref, pts = roads.ways[i]
            for v in (i - last, tags, name, ref, len(pts)):
                varint(out, v)
            last = i
            a = o = 0
            for _, la, lo in pts:
                signed(out, la - a)
                signed(out, lo - o)
                a, o = la, lo
        varint(out, len(rules[y, x]))
        for a, b, only, la, lo in rules[y, x]:
            for v in (a, b, int(only), la, lo):
                varint(out, v)
        varint(out, len(closed[y, x]))
        for la, lo in closed[y, x]:
            varint(out, la)
            varint(out, lo)
        packed = zlib.compress(bytes(out), 9)
        index += struct.pack('<iiII', y, x, len(body), len(packed))
        body += packed
    head = zlib.compress(json.dumps({
        'date': datetime.date.today().isoformat(),
        'tags': [dict(t) for t in roads.tags],
        'names': list(roads.names),
    }, ensure_ascii=False, separators=(',', ':')).encode(), 9)
    with open(target, 'wb') as f:
        f.write(b'NAVIRD02' + struct.pack('<I', len(head)) + head + struct.pack('<I', len(keys)) + index + body)
    print(f'{len(roads.ways)} ways, {len(keys)} cells, {sum(map(len, rules.values()))} turn rules, '
          f'{sum(map(len, closed.values()))} closed points, head {len(head)}, cells {len(body)} bytes')


if __name__ == '__main__':
    main(*sys.argv[1:])
