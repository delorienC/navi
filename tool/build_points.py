#!/usr/bin/env python3
"""Builds assets/roads/points.bin: traffic lights, zebra crossings and rail
crossings from OpenStreetMap extracts (data (c) OpenStreetMap contributors, ODbL).

  python3 tool/build_points.py assets/roads/points.bin germany.osm.pbf [more.osm.pbf ...]

Needs pyosmium. The file: "NAVIPNT2", number of squares (uint32, little
endian), for each square of 0.01 degrees the step from the last square and its
number of places (varints), then three bytes for each place:
kind * 1000000 + lat * 1000 + lon inside the square (1e-5 degrees).
Kinds: 0 lights for all directions or an unknown one, 1 zebra crossing, 2 rail
crossing, from 3 on lights for the cars that drive towards (kind - 3) * 30 degrees.
Read by OsmPoints; the older "NAVIPNT1" had the first three kinds only.
"""
import math
import struct
import sys

DIRECTED = 3  # the first kind with a direction
STEPS = 12
# A light that two roads see from directions farther apart (degrees) has none of its own.
AGREE = 60
ROADS = {k + end for k in ('motorway', 'trunk', 'primary', 'secondary', 'tertiary') for end in ('', '_link')} | {
    'unclassified', 'residential', 'living_street', 'service', 'road'}


def kind_of(tags):
    highway = tags.get('highway')
    if highway == 'traffic_signals' or (
            highway == 'crossing' and (tags.get('crossing') == 'traffic_signals' or tags.get('crossing:signals') == 'yes')):
        return 0
    if highway == 'crossing' and 'zebra' in (tags.get('crossing'), tags.get('crossing_ref'), tags.get('crossing:markings')):
        return 1
    if tags.get('railway') == 'level_crossing':
        return 2
    return None


def bearing(a, b):
    """Degrees from [a] to [b], both (lat, lon)."""
    east = (b[1] - a[1]) * math.cos(math.radians(a[0]))
    return math.degrees(math.atan2(east, b[0] - a[0])) % 360


def approach(nodes, i, tag, oneway):
    """From where to where (node ids) a car drives that the light at nodes[i] is for; None: unknown."""
    way = {'forward': 1, 'backward': -1}.get(tag)
    if way is None and tag is None:
        way = {'yes': 1, 'true': 1, '1': 1, '-1': -1}.get(oneway)
    if way is None or len(nodes) < 2:
        return None
    if 0 <= i - way < len(nodes):
        return nodes[i - way], nodes[i]
    return nodes[i], nodes[i + way]


def common(bearings):
    """The direction that all [bearings] agree on, None if they do not or one is unknown."""
    if not bearings or None in bearings:
        return None
    if any(abs((b - bearings[0] + 540) % 360 - 180) > AGREE for b in bearings):
        return None
    east = sum(math.sin(math.radians(b)) for b in bearings)
    north = sum(math.cos(math.radians(b)) for b in bearings)
    return math.degrees(math.atan2(east, north)) % 360


def with_direction(kind, towards):
    return kind if kind != 0 or towards is None else DIRECTED + round(towards / 360 * STEPS) % STEPS


def read(path):
    import osmium
    only = osmium.filter.KeyFilter
    points, lights = [], {}
    for node in osmium.FileProcessor(path, osmium.osm.NODE).with_filter(only('highway', 'railway')):
        kind = kind_of(node.tags)
        if kind is None:
            continue
        points.append((node.id, kind, node.location.lat, node.location.lon))
        if kind == 0:
            lights[node.id] = node.tags.get('traffic_signals:direction')
    drives = {}  # light -> how the roads through it are driven
    for way in osmium.FileProcessor(path, osmium.osm.WAY).with_filter(only('highway')):
        if way.tags.get('highway') not in ROADS:
            continue
        nodes = [n.ref for n in way.nodes]
        oneway = way.tags.get('oneway') or ('yes' if way.tags.get('junction') == 'roundabout' else None)
        for i, n in enumerate(nodes):
            if n in lights:
                drives.setdefault(n, []).append(approach(nodes, i, lights[n], oneway))
    wanted = {n for way in drives.values() for pair in way if pair for n in pair}
    at = {}
    for node in osmium.FileProcessor(path, osmium.osm.NODE):
        if node.id in wanted:
            at[node.id] = (node.location.lat, node.location.lon)
    for id, kind, lat, lon in points:
        pairs = [p if p and p[0] in at and p[1] in at else None for p in drives.get(id, [])]
        towards = common([bearing(at[p[0]], at[p[1]]) if p else None for p in pairs])
        yield id, with_direction(kind, towards), round(lat * 1e5), round(lon * 1e5)


def varint(n):
    out = bytearray()
    while n >= 0x80:
        out.append(n & 0x7F | 0x80)
        n >>= 7
    out.append(n)
    return bytes(out)


def encode(points):
    """[points]: (osm id, kind, lat, lon); one at the edge of two states counts once,
    with the direction if only one of them knows it."""
    squares = {}
    for _, kind, lat, lon in {p[0]: p for p in sorted(points)}.values():
        square = lat // 1000 * 2000 + lon // 1000
        squares.setdefault(square, set()).add(kind * 1000000 + lat % 1000 * 1000 + lon % 1000)
    head, body, last = bytearray(), bytearray(), 0
    for square in sorted(squares):
        head += varint(square - last) + varint(len(squares[square]))
        last = square
        for value in sorted(squares[square]):
            body += value.to_bytes(3, 'little')
    return b'NAVIPNT2' + struct.pack('<I', len(squares)) + bytes(head) + bytes(body)


if __name__ == '__main__':
    found = [p for path in sys.argv[2:] for p in read(path)]
    with open(sys.argv[1], 'wb') as f:
        f.write(encode(found))
    print(len(found), 'places')
