#!/usr/bin/env python3
"""Builds <state>.land: what the map shows besides the roads, so Navi can draw
it without a network, from an OpenStreetMap extract (data (c) OpenStreetMap
contributors, ODbL).

  python3 tool/build_map.py cut hessen.osm.pbf hessen.cut.pbf        (one per state)
  python3 tool/build_map.py build hessen.osm.pbf hessen.poly hessen.land *.cut.pbf

A lake or river on a border is whole in no extract: "cut" takes out the areas
made of several ways, "build" puts them together from all states. Needs pyosmium and shapely. The file, little endian:
  8 bytes  b"NAVILND1"
  u32 n, n bytes   zlib JSON: date
  u32 count, then per tile u32 zoom, u32 x, u32 y, u32 offset, u32 length (sorted)
  the tiles, offsets counted from here: each zlib of varints
    number of shapes; per shape: kind, name (length, UTF-8), number of lines,
    per line: points, first point and steps (x, y), zigzag
    number of places; per place: kind, name, x, y
Tiles are those of web maps (x east, y south). A tile is EXTENT units wide;
shapes reach MARGIN units beyond it, so no seam shows. Areas are filled by the
direction of their lines (nonzero). The kinds stand in SHAPES
and PLACES. Read by LandPack.
"""
import json
import math
import os
import struct
import sys
import tempfile
import zlib

import osmium
import shapely
from shapely.geometry import box

EXTENT, MARGIN = 4096, 48
BUILT, INDUSTRY, FOREST, GREEN, WATER, RIVER, STREAM, RAIL, MOTORWAY, TRUNK, PRIMARY, SECONDARY, TERTIARY = range(13)
CITY, TOWN, VILLAGE, SUBURB, HAMLET = range(5)
AREAS = 5  # kinds below this are filled
# Zoom of the tiles: tolerance (units), smallest area (units squared), shortest line (units), the kinds, the places.
LEVELS = {
    6: (3, 500, 40, {FOREST, WATER, BUILT, MOTORWAY}, {CITY}),
    9: (3, 250, 40, {FOREST, WATER, BUILT, INDUSTRY, RIVER, MOTORWAY, TRUNK, PRIMARY}, {CITY, TOWN}),
    12: (2.5, 200, 0, set(range(13)), {CITY, TOWN, VILLAGE, SUBURB, HAMLET}),
}
ROADS = {'motorway': MOTORWAY, 'trunk': TRUNK, 'primary': PRIMARY, 'secondary': SECONDARY, 'tertiary': TERTIARY}
SPOTS = {'city': CITY, 'town': TOWN, 'village': VILLAGE, 'suburb': SUBURB, 'hamlet': HAMLET}


def area_kind(t):
    if t.get('natural') == 'water' or t.get('waterway') == 'riverbank' or t.get('landuse') in ('reservoir', 'basin'):
        return WATER
    use = t.get('landuse')
    if use == 'forest' or t.get('natural') == 'wood':
        return FOREST
    if use in ('industrial', 'commercial', 'railway', 'quarry', 'depot') or t.get('aeroway') == 'aerodrome':
        return INDUSTRY
    if use in ('residential', 'retail'):
        return BUILT
    if use in ('recreation_ground', 'cemetery', 'village_green', 'allotments', 'vineyard') or \
            t.get('leisure') in ('park', 'golf_course', 'nature_reserve') and use is None and t.get('leisure') != 'nature_reserve':
        return GREEN
    return None


def line_kind(t):
    if t.get('tunnel') in ('yes', 'culvert') and 'highway' not in t:
        return None
    if t.get('waterway') in ('river', 'canal'):
        return RIVER
    if t.get('waterway') == 'stream':
        return STREAM
    if t.get('railway') in ('rail', 'light_rail') and 'service' not in t:
        return RAIL
    return ROADS.get(t.get('highway'))


def project(geometry):
    """Degrees to the unit square of web maps."""
    def turn(c):
        import numpy as np
        out = np.empty_like(c)
        out[:, 0] = c[:, 0] / 360 + 0.5
        s = np.sin(np.radians(c[:, 1]))
        out[:, 1] = 0.5 - np.log((1 + s) / (1 - s)) / (4 * math.pi)
        return out
    return shapely.transform(geometry, turn)


def varint(out, v):
    while v > 127:
        out.append(v & 127 | 128)
        v >>= 7
    out.append(v)


def signed(out, v):
    varint(out, v << 1 if v >= 0 else (-v << 1) - 1)


def text(out, s):
    raw = s.encode()[:120].decode(errors='ignore').encode()
    varint(out, len(raw))
    out += raw


class Tiles:
    def __init__(self, land):
        self.land, self.known = land, {}
        self.shapes, self.places = {}, {}

    def mine(self, zoom, x, y):
        """Whether the tile touches the state."""
        key = zoom, x, y
        if key not in self.known:
            n = 1 << zoom
            self.known[key] = self.land.intersects(box(x / n, y / n, (x + 1) / n, (y + 1) / n))
        return self.known[key]

    def add(self, kind, name, geometry):
        west, north, east, south = geometry.bounds
        for zoom, (tolerance, least, shortest, kinds, _) in LEVELS.items():
            if kind not in kinds:
                continue
            unit = 1 / (1 << zoom) / EXTENT
            if kind < AREAS and geometry.area < least * unit * unit:
                continue
            if kind >= AREAS and shortest and max(east - west, south - north) < shortest * unit and kind not in (MOTORWAY, TRUNK, PRIMARY):
                continue
            g = shapely.simplify(geometry, tolerance * unit, preserve_topology=False)
            if g.is_empty:
                continue
            n, m = 1 << zoom, MARGIN * unit
            for x in range(math.floor((west - m) * n), math.floor((east + m) * n) + 1):
                for y in range(math.floor((north - m) * n), math.floor((south + m) * n) + 1):
                    if not self.mine(zoom, x, y):
                        continue
                    part = shapely.clip_by_rect(g, x / n - m, y / n - m, (x + 1) / n + m, (y + 1) / n + m)
                    lines = self.lines(part, x / n, y / n, unit, kind < AREAS)
                    if lines:
                        self.shapes.setdefault((zoom, x, y), []).append((kind, name if kind >= AREAS or kind == WATER else '', lines))

    @staticmethod
    def lines(g, x0, y0, unit, closed):
        out = []
        for part in shapely.get_parts(g):
            if part.geom_type == 'Polygon':
                # Holes run the other way round: an area that is in the files
                # of two states may then be drawn twice.
                part = shapely.geometry.polygon.orient(part)
                found = [part.exterior, *part.interiors]
            elif part.geom_type == 'LineString' and not closed:
                found = [part]
            else:
                continue
            for line in found:
                pts, last = [], None
                for px, py in line.coords:
                    p = (round((px - x0) / unit), round((py - y0) / unit))
                    if p != last:
                        pts.append(p)
                        last = p
                if closed and len(pts) > 1 and pts[0] == pts[-1]:
                    pts.pop()
                if len(pts) >= (3 if closed else 2):
                    out.append(pts)
        return out

    def place(self, kind, name, lon, lat):
        p = project(shapely.Point(lon, lat))
        for zoom, (_, _, _, _, kinds) in LEVELS.items():
            if kind in kinds:
                n = 1 << zoom
                x, y = math.floor(p.x * n), math.floor(p.y * n)
                self.places.setdefault((zoom, x, y), []).append(
                    (kind, name, int((p.x * n - x) * EXTENT), int((p.y * n - y) * EXTENT)))

    def write(self, target, date):
        body, index = bytearray(), bytearray()
        keys = sorted(self.shapes.keys() | self.places.keys())
        sizes = {}
        for key in keys:
            out = bytearray()
            shapes = sorted(self.shapes.get(key, ()), key=lambda s: s[0])
            varint(out, len(shapes))
            for kind, name, lines in shapes:
                varint(out, kind)
                text(out, name)
                varint(out, len(lines))
                for pts in lines:
                    varint(out, len(pts))
                    a = b = 0
                    for x, y in pts:
                        signed(out, x - a)
                        signed(out, y - b)
                        a, b = x, y
            places = sorted(self.places.get(key, ()))
            varint(out, len(places))
            for kind, name, x, y in places:
                varint(out, kind)
                text(out, name)
                varint(out, x)
                varint(out, y)
            packed = zlib.compress(bytes(out), 9)
            sizes[key[0]] = sizes.get(key[0], 0) + len(packed)
            index += struct.pack('<IIIII', *key, len(body), len(packed))
            body += packed
        head = zlib.compress(json.dumps({'date': date}).encode(), 9)
        with open(target, 'wb') as f:
            f.write(b'NAVILND1' + struct.pack('<I', len(head)) + head + struct.pack('<I', len(keys)) + index + body)
        print(target, len(keys), 'tiles, bytes by zoom', sizes, flush=True)


TAGGED = 'natural', 'waterway', 'landuse', 'leisure', 'aeroway'


def cut(source, target):
    """The areas of several ways with everything they consist of."""
    with osmium.BackReferenceWriter(target, ref_src=source, overwrite=True) as out:
        for o in osmium.FileProcessor(source, osmium.osm.RELATION).with_filter(osmium.filter.KeyFilter(*TAGGED)):
            if o.tags.get('type') == 'multipolygon' and area_kind(o.tags) is not None:
                out.add(o)


def outline(path):
    """The state, as Geofabrik cuts it, on the map."""
    rings, ring = [], []
    with open(path) as lines:
        for p in map(str.split, lines):
            if len(p) == 2:
                ring.append((float(p[0]), float(p[1])))
            elif p and p[0] == 'END' and ring:
                rings.append(shapely.Polygon(ring))
                ring = []
    land = project(shapely.make_valid(shapely.union_all(rings)))
    shapely.prepare(land)
    return land


def add_area(tiles, wkb, o):
    kind = area_kind(o.tags)
    if kind is not None:
        tiles.add(kind, o.tags.get('name', '') if kind == WATER else '',
                  project(shapely.from_wkb(bytes.fromhex(wkb.create_multipolygon(o)))))


def build(source, poly, target, *cuts):
    tiles = Tiles(outline(poly))
    wkb = osmium.geom.WKBFactory()
    broken = osmium.InvalidLocationError, RuntimeError, shapely.errors.GEOSException
    with tempfile.TemporaryDirectory() as folder:
        whole = os.path.join(folder, 'whole.pbf')
        merged = osmium.MergeInputReader()
        for path in cuts:
            merged.add_file(path)
        with osmium.SimpleWriter(whole) as out:
            merged.apply(out, simplify=True)
        for o in osmium.FileProcessor(whole).with_areas(osmium.filter.KeyFilter(*TAGGED)):
            if o.is_area() and not o.from_way():
                try:
                    add_area(tiles, wkb, o)
                except broken:
                    continue
    wanted = osmium.filter.KeyFilter(*TAGGED, 'railway', 'highway', 'place')
    reader = osmium.FileProcessor(source).with_areas(osmium.filter.KeyFilter(*TAGGED)).with_filter(wanted)
    roads = {}
    for o in reader:
        t = o.tags
        try:
            if o.is_node():
                kind = SPOTS.get(t.get('place'))
                if kind is not None and t.get('name'):
                    tiles.place(kind, t['name'], o.lon, o.lat)
            elif o.is_area():
                if o.from_way():
                    add_area(tiles, wkb, o)
            elif o.is_way():
                kind = line_kind(t)
                if kind is None:
                    continue
                line = shapely.from_wkb(bytes.fromhex(wkb.create_linestring(o)))
                name = t.get('ref', '') if kind >= MOTORWAY else (t.get('name', '') if kind == RIVER else '')
                roads.setdefault((kind, name), []).append(line)
        except broken:
            continue
    # Ways end at every junction: joined, a few long lines remain.
    for (kind, name), lines in roads.items():
        joined = shapely.line_merge(shapely.multilinestrings(lines))
        for line in shapely.get_parts(joined):
            tiles.add(kind, name, project(line))
    date = osmium.io.Reader(source).header().get('osmosis_replication_timestamp')[:10]
    tiles.write(target, date)


if __name__ == '__main__':
    {'cut': cut, 'build': build}[sys.argv[1]](*sys.argv[2:])
