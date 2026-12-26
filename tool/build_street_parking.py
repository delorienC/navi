#!/usr/bin/env python3
"""Builds assets/roads/street_parking.bin: the stretches of road beside which one
may park, from OpenStreetMap extracts (data (c) OpenStreetMap contributors, ODbL).

  python3 tool/build_street_parking.py read hessen.osm.pbf hessen.street   (one per state)
  python3 tool/build_street_parking.py join assets/roads/street_parking.bin *.street

Needs pyosmium. The file: "NAVISTP1", number of squares (uint32, little endian),
per square of 0.1 x 0.1 degrees its key lat*10 * 1000 + lon*10, where it begins
(counted from the end of this list) and how many stretches it has (3 x uint32).
A square: number of street names (uint16), each with its length (uint8), then the
stretches: lat and lon of the start in the square in 1e-5 degrees (2 x uint16),
the end counted from there (2 x int16), flags (uint8), number of the name from 1,
0 for none (uint16), and if the flags say so the longest stay in quarters of an
hour (uint8). Flags: bits 0-1 fee (0 unknown, 1 free, 2 paid), 2 stay, 3 one-way.
Read by StreetParkingFile.
"""
import math
import pickle
import struct
import sys

from build_parking import CLOSED, FREE, PAID, UNKNOWN, fee, metres2, stay

ROADS = {'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street'}
# separate: beside the road, but drawn as an area of its own.
BESIDE = {'lane', 'street_side', 'on_kerb', 'half_on_kerb', 'shoulder', 'yes', 'separate',
          'parallel', 'diagonal', 'perpendicular', 'marked'}
AREAS = {'lane', 'street_side', 'on_kerb', 'half_on_kerb', 'shoulder'}
# Longer stretches are cut (m); a shorter one is no more than a car or two.
LONGEST, SHORTEST = 150, 12


def side(tags, which):
    """(fee, stay) of one side of the road, None if one may not park there."""
    def get(what=''):
        for s in (which, 'both'):
            value = tags.get(f'parking:{s}{what}')
            if value:
                return value
        return None

    how = get() or tags.get(f'parking:lane:{which}') or tags.get('parking:lane:both')
    if how not in BESIDE or get(':access') in CLOSED:
        return None
    if get(':restriction') not in (None, 'none', 'no'):
        return None  # no stopping, only loading, only taxis ...
    return fee({'fee': get(':fee') or ''}), stay(get(':maxstay'))


def street(tags):
    """(fee, stay, name, one-way) of a road beside which one may park, or None."""
    if tags.get('highway') not in ROADS or any(tags.get(k) in CLOSED for k in ('access', 'vehicle', 'motor_vehicle')):
        return None
    sides = [s for s in (side(tags, 'left'), side(tags, 'right')) if s]
    if not sides:
        return None
    # The better side counts: free before unknown before paid.
    best = min(sides, key=lambda s: ((FREE, UNKNOWN, PAID).index(s[0]), -(s[1] or 1000)))
    name = (tags.get('name') or '').strip()
    return (*best, name if len(name) <= 60 else '', tags.get('oneway') in ('yes', '1', '-1') or tags.get('junction') == 'roundabout')


def cut(points):
    """Stretches of at most [LONGEST] metres, as (start, end), in 1e-5 degrees."""
    out, first, length = [], points[0], 0.0
    for a, b in zip(points, points[1:]):
        step = math.sqrt(metres2(a, b))
        parts = max(1, math.ceil(step / LONGEST))
        for i in range(1, parts + 1):
            to = tuple(round(a[k] + (b[k] - a[k]) * i / parts) for k in (0, 1))
            if length and length + step / parts > LONGEST:
                out.append((first, last, length))
                first, length = last, 0.0
            length += step / parts
            last = to
    out.append((first, last, length))
    return [(a, b) for a, b, m in out if m >= SHORTEST]


def bay(tags):
    """(fee, stay, '', False) of spaces beside a road drawn as an area, or None."""
    if tags.get('amenity') != 'parking' or tags.get('parking') not in AREAS or tags.get('access') in CLOSED:
        return None
    return fee(tags), stay(tags.get('maxstay')), '', False


def with_bays(roads, bays):
    """[roads] and those of [bays] with no road of them nearby: most stand twice."""
    squares = {}
    for r in roads:
        steps = max(1, math.ceil(math.sqrt(metres2(r[:2], r[2:4])) / 30))
        for i in range(steps + 1):
            p = tuple(round(r[k] + (r[k + 2] - r[k]) * i / steps) for k in (0, 1))
            squares.setdefault((p[0] // 100, p[1] // 150), []).append(p)
    for b in bays:
        near = [p for y in (-1, 0, 1) for x in (-1, 0, 1) for p in squares.get((b[0] // 100 + y, b[1] // 150 + x), ())]
        if all(metres2(p, b) > 50 ** 2 for p in near):
            squares.setdefault((b[0] // 100, b[1] // 150), []).append(b[:2])
            roads.append(b)
    return roads


def read(path):
    import osmium
    found, bays = [], []
    ways = osmium.FileProcessor(path, osmium.osm.NODE | osmium.osm.WAY).with_locations().with_filter(
        osmium.filter.EntityFilter(osmium.osm.WAY)).with_filter(osmium.filter.KeyFilter('highway', 'amenity'))
    for w in ways:
        points = [(round(n.lat * 1e5), round(n.lon * 1e5)) for n in w.nodes if n.location.valid()]
        b = bay(w.tags)
        if b and points:
            middle = tuple(round(sum(v) / len(points)) for v in zip(*points))
            bays.append((*middle, *middle, *b))
            continue
        if not any(t.k.startswith('parking:') for t in w.tags):
            continue
        s = street(w.tags)
        if s is None:
            continue
        if w.tags.get('oneway') == '-1':
            points.reverse()
        if len(points) > 1:
            found += [(*a, *b, *s) for a, b in cut(points)]
    return with_bays(found, bays)


def square(stretches):
    names = sorted({s[6] for s in stretches if s[6]})
    out = struct.pack('<H', len(names))
    for n in names:
        raw = n.encode()
        out += bytes([len(raw)]) + raw
    number = {n: i + 1 for i, n in enumerate(names)}
    for lat, lon, to_lat, to_lon, paid, longest, name, oneway in stretches:
        out += struct.pack('<HHhhBH', lat % 10000, lon % 10000, to_lat - lat, to_lon - lon,
                           paid | bool(longest) << 2 | bool(oneway) << 3, number.get(name, 0))
        out += bytes([longest]) if longest else b''
    return out


def write(target, found):
    squares = {}
    for s in sorted(set(found), key=str):
        squares.setdefault(s[0] // 10000 * 1000 + s[1] // 10000, []).append(s)
    index, body = b'', b''
    for key in sorted(squares):
        index += struct.pack('<III', key, len(body), len(squares[key]))
        body += square(squares[key])
    with open(target, 'wb') as f:
        f.write(b'NAVISTP1' + struct.pack('<I', len(squares)) + index + body)


def join(target, parts):
    found = []
    for part in parts:
        with open(part, 'rb') as f:
            found += pickle.load(f)
    write(target, found)
    print(len(set(found)), 'stretches; unknown, free, paid:', [sum(s[4] == f for s in found) for f in range(3)])


if __name__ == '__main__':
    if sys.argv[1] == 'read':
        with open(sys.argv[3], 'wb') as f:
            pickle.dump(read(sys.argv[2]), f)
    else:
        join(sys.argv[2], sys.argv[3:])
