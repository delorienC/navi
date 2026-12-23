"""Reads one extract into the cells of its state (see build_roads.py).

A part file holds two pickles: first the date, the outline and the cells on
the border (not wholly inside the outline), then the cells inside.
"""
import datetime
import math
import os
import pickle
import sys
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
    return [pts[i] for i in sorted(out)]


def outline(path):
    rings, ring = [], None
    with open(path) as lines:
        for line in lines:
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


def box(rings):
    lats = [p[0] for r in rings for p in r]
    lons = [p[1] for r in rings for p in r]
    return min(lats), min(lons), max(lats), max(lons)


def overlap(a, b):
    return a[0] <= b[2] + LAT and b[0] <= a[2] + LAT and a[1] <= b[3] + LON and b[1] <= a[3] + LON


class Corners:
    """Which cell corners lie inside one of several outlines."""
    def __init__(self, outlines):
        self.outlines = [(box(rings), rings) for rings in outlines]
        self.known = {}

    def at(self, y, x):
        if (y, x) not in self.known:
            lat, lon = y * LAT, x * LON
            self.known[y, x] = any(b[0] <= lat <= b[2] and b[1] <= lon <= b[3] and inside(rings, lat, lon)
                                   for b, rings in self.outlines)
        return self.known[y, x]

    def of(self, key):
        y, x = key
        return [self.at(y + a, x + b) for a in (0, 1) for b in (0, 1)]

    def complete(self, key):
        return all(self.of(key))

    def touched(self, key):
        return any(self.of(key))


class Roads(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.ways, self.rules, self.closed = {}, [], {}
        self.tags, self.names = {}, {}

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
        name, ref = w.tags.get('name', ''), w.tags.get('ref', '')
        self.ways[w.id] = (self.tags.setdefault(tags, tags), self.names.setdefault(name, name),
                           self.names.setdefault(ref, ref), pts)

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


def data_date(source):
    """Day of the OpenStreetMap data, from the extract itself."""
    with osmium.io.Reader(source) as reader:
        stamp = reader.header().get('osmosis_replication_timestamp', '')
    return stamp[:10] or datetime.date.fromtimestamp(os.path.getmtime(source)).isoformat()


def touched_cells(pts):
    touched = set()
    for k, (_, la, lo) in enumerate(pts):
        touched.add(cell(la, lo))
        if k:  # a long step passes through cells without a point there
            _, a, o = pts[k - 1]
            parts = int(max(abs(la - a) // 0.002, abs(lo - o) // 0.003))
            for t in range(1, parts):
                touched.add(cell(a + (la - a) * t / parts, o + (lo - o) * t / parts))
    return touched


def main(source, poly, target):
    roads = Roads()
    roads.apply_file(source, locations=True)
    rings = outline(poly)
    corners = Corners([rings])
    used, keep = set(), set(roads.closed)
    for *_, pts in roads.ways.values():
        for node, _, _ in pts:
            (keep if node in used else used).add(node)
    del used
    keep.update(node for _, node, _, _ in roads.rules)
    vias = {node for _, node, _, _ in roads.rules}
    where = {}
    cells = defaultdict(lambda: ({}, set(), set()))
    for i in list(roads.ways):
        tags, name, ref, pts = roads.ways[i]
        touched = touched_cells(pts)
        # A road at a border stays whole: the neighbour's extract may know a
        # junction on it that this one does not, and both must write it alike.
        if all(corners.complete(c) for c in touched):
            pts = thin(pts, keep)
        way = (tags, name, ref, tuple((unit(la), unit(lo)) for _, la, lo in pts))
        for node, la, lo in pts:
            if node in vias or node in roads.closed:
                where[node] = (unit(la), unit(lo))
        roads.ways[i] = None  # frees the memory while going on
        for c in touched:
            if corners.touched(c):
                cells[c][0][i] = way
    for a, node, b, only in roads.rules:
        if node in where and a in roads.ways and b in roads.ways:
            la, lo = where[node]
            cells_at = cell(la / UNIT, lo / UNIT)
            if corners.touched(cells_at):
                cells[cells_at][1].add((a, b, int(only), la, lo))
    for node, point in roads.closed.items():
        if node in where:
            c = cell(point[0] / UNIT, point[1] / UNIT)
            if corners.touched(c):
                cells[c][2].add(point)

    # Empty cells inside the outline count, too: nothing is missing there.
    south, west, north, east = box(rings)
    (y0, x0), (y1, x1) = cell(south, west), cell(north, east)
    border, inner = {}, {}
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if not corners.touched((y, x)):
                continue
            (inner if corners.complete((y, x)) else border)[y, x] = cells.get((y, x), ({}, set(), set()))
    with open(target + '.tmp', 'wb') as f:
        pickle.dump({'date': data_date(source), 'rings': rings, 'border': border}, f, pickle.HIGHEST_PROTOCOL)
        pickle.dump(inner, f, pickle.HIGHEST_PROTOCOL)
    os.replace(target + '.tmp', target)


if __name__ == '__main__':
    main(*sys.argv[1:])
