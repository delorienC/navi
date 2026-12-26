#!/usr/bin/env python3
"""Builds assets/roads/points.bin: traffic lights, zebra crossings and rail
crossings from OpenStreetMap extracts (data (c) OpenStreetMap contributors, ODbL).

  python3 tool/build_points.py assets/roads/points.bin germany.osm.pbf [more.osm.pbf ...]

Needs pyosmium. The file: "NAVIPNT1", number of squares (uint32, little
endian), for each square of 0.01 degrees the step from the last square and its
number of places (varints), then three bytes for each place:
kind * 1000000 + lat * 1000 + lon inside the square (1e-5 degrees).
Kinds: 0 lights, 1 zebra crossing, 2 rail crossing. Read by OsmPoints.
"""
import struct
import sys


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


def read(path):
    import osmium
    nodes = osmium.FileProcessor(path, osmium.osm.NODE).with_filter(osmium.filter.KeyFilter('highway', 'railway'))
    for node in nodes:
        kind = kind_of(node.tags)
        if kind is not None:
            yield node.id, kind, round(node.location.lat * 1e5), round(node.location.lon * 1e5)


def varint(n):
    out = bytearray()
    while n >= 0x80:
        out.append(n & 0x7F | 0x80)
        n >>= 7
    out.append(n)
    return bytes(out)


def encode(points):
    """[points]: (osm id, kind, lat, lon); one at the edge of two states counts once."""
    squares = {}
    for _, kind, lat, lon in {p[0]: p for p in points}.values():
        square = lat // 1000 * 2000 + lon // 1000
        squares.setdefault(square, set()).add(kind * 1000000 + lat % 1000 * 1000 + lon % 1000)
    head, body, last = bytearray(), bytearray(), 0
    for square in sorted(squares):
        head += varint(square - last) + varint(len(squares[square]))
        last = square
        for value in sorted(squares[square]):
            body += value.to_bytes(3, 'little')
    return b'NAVIPNT1' + struct.pack('<I', len(squares)) + bytes(head) + bytes(body)


if __name__ == '__main__':
    found = [p for path in sys.argv[2:] for p in read(path)]
    with open(sys.argv[1], 'wb') as f:
        f.write(encode(found))
    print(len(found), 'places')
