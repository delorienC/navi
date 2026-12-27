#!/usr/bin/env python3
"""Builds assets/roads/scenery.bin: what the land beside the roads looks like and
the places worth seeing, from OpenStreetMap extracts (data (c) OpenStreetMap
contributors, ODbL). For the scenic route.

  python3 tool/build_scenery.py read hessen.osm.pbf hessen.part   (one per state)
  python3 tool/build_scenery.py join assets/roads/scenery.bin *.part

Needs pyosmium. The file: "NAVISCN1", number of tiles and of places (uint32,
little endian). A tile is 0.1 x 0.1 degrees: its key lat*10 * 1000 + lon*10
(uint32), then 40 rows (south first) of 25 cells, two cells in a byte, the
western one in the low half. Then the places: kind (uint8), lat and lon in 1e-5
degrees (int32), the directions a view opens to, clockwise from .. to in degrees
(uint16, 65535: unknown), length and bytes of the UTF-8 name (uint8).
Read by Scenery.
"""
import pickle
import re
import struct
import sys

ROWS, COLS = 40, 25
UP, RIGHT = ROWS * 10, COLS * 10  # cells in a degree
FOREST, VINEYARD, WATER, MEADOW, BUILT, INDUSTRY, SCENIC = 1, 2, 3, 4, 5, 6, 7
# What counts if a cell has several.
RANK = {0: 0, MEADOW: 1, FOREST: 2, BUILT: 3, INDUSTRY: 4, VINEYARD: 5, WATER: 6, SCENIC: 7}
VIEW, CASTLE, TOWN, MONUMENT = 0, 1, 2, 3
UNKNOWN = 65535
POINTS = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW']
# An old town: at least this many monuments within this many units of its middle.
OLD, AROUND = 25, 450
SMALL = {'wayside_cross', 'wayside_shrine', 'boundary_stone', 'memorial', 'milestone', 'tomb', 'grave', 'stone',
         'stolperstein', 'no', 'bomb_crater', 'charcoal_pile', 'railway', 'mine', 'mine_shaft', 'adit'}


def land_of(t):
    if t.get('natural') == 'water' or t.get('waterway') == 'riverbank':
        return WATER
    use = t.get('landuse')
    if use == 'vineyard':
        return VINEYARD
    if use == 'forest' or t.get('natural') == 'wood':
        return FOREST
    if use in ('industrial', 'quarry', 'landfill', 'commercial', 'railway', 'depot'):
        return INDUSTRY
    if use in ('residential', 'retail', 'construction'):
        return BUILT
    if use in ('meadow', 'orchard') or t.get('natural') in ('heath', 'grassland'):
        return MEADOW
    return None


def degrees(text):
    text = text.strip().upper().replace('O', 'E')
    if text in POINTS:
        return POINTS.index(text) * 22.5
    try:
        return float(text) % 360
    except ValueError:
        return None


def direction(text):
    """'W', '270', '200-310', 'NW-SE' (clockwise); one direction opens 45 to each side."""
    parts = re.split(r'\s*-\s*', (text or '').split(';')[0])
    d = [degrees(p) for p in parts]
    if not text or None in d or len(d) > 2:
        return UNKNOWN, UNKNOWN
    if len(d) == 1:
        return round(d[0] - 45) % 360, round(d[0] + 45) % 360
    if '-' in text and d[0] % 360 == d[1] % 360:
        return 0, 360
    a, b = round(d[0]) % 360, round(d[1])
    return a, b if b == 360 else b % 360


def paint(cells, rings, value):
    """Every cell whose middle lies in the rings (outer and inner together)."""
    crossings = {}
    for ring in rings:
        for (x1, y1), (x2, y2) in zip(ring, ring[1:]):
            if y1 == y2:
                continue
            if y1 > y2:
                x1, y1, x2, y2 = x2, y2, x1, y1
            for row in range(int(y1 * UP + 0.5), int(y2 * UP + 0.5)):
                lat = (row + 0.5) / UP
                crossings.setdefault(row, []).append(x1 + (lat - y1) / (y2 - y1) * (x2 - x1))
    for row, xs in crossings.items():
        xs.sort()
        for a, b in zip(xs[::2], xs[1::2]):
            for col in range(int(a * RIGHT + 0.5), int(b * RIGHT + 0.5)):
                put(cells, row, col, value)


def put(cells, row, col, value):
    key = row * 10000 + col
    if RANK[value] > RANK[cells.get(key, 0)]:
        cells[key] = value


def draw(cells, line, value):
    for (x1, y1), (x2, y2) in zip(line, line[1:]):
        n = int(max(abs(x2 - x1) * RIGHT, abs(y2 - y1) * UP) * 2) + 1
        for i in range(n + 1):
            put(cells, int((y1 + (y2 - y1) * i / n) * UP), int((x1 + (x2 - x1) * i / n) * RIGHT), value)


def read(path):
    import osmium
    cells, places, monuments, towns = {}, {}, [], []
    keys = osmium.filter.KeyFilter('landuse', 'natural', 'waterway', 'historic', 'heritage', 'tourism', 'place', 'scenic')
    for o in osmium.FileProcessor(path).with_locations().with_areas(keys).with_filter(keys):
        t = o.tags
        line, rings = None, None
        try:
            if o.is_node():
                line = [(o.location.lon, o.location.lat)]
            elif o.is_way():
                line = [(n.lon, n.lat) for n in o.nodes if n.location.valid()]
            elif o.is_area():
                rings = []
                for outer in o.outer_rings():
                    rings.append([(n.lon, n.lat) for n in outer])
                    rings += [[(n.lon, n.lat) for n in inner] for inner in o.inner_rings(outer)]
        except osmium.InvalidLocationError:
            continue
        if not line and not rings:
            continue
        if rings:
            land = land_of(t)
            if land:
                paint(cells, rings, land)
                if land == WATER and rings[0]:
                    lon, lat = zip(*rings[0])
                    if (max(lat) - min(lat)) * 111 > 0.5 or (max(lon) - min(lon)) * 71 > 0.5:
                        for ring in rings:
                            draw(cells, ring, WATER)  # the banks, too
        elif o.is_way():
            if t.get('waterway') == 'river':
                draw(cells, line, WATER)
            if t.get('scenic') == 'yes' and 'highway' in t:
                draw(cells, line, SCENIC)
        if o.is_way() and o.is_closed():
            continue  # comes again as an area
        ring = rings[0] if rings else line
        lon, lat = (sum(v) / len(ring) for v in zip(*ring))
        spot = (round(lat * 1e5), round(lon * 1e5))
        name = (t.get('name') or '').strip()
        history = t.get('historic')
        if t.get('tourism') == 'viewpoint':
            places[(o.id, o.is_area())] = (VIEW, *spot, *direction(t.get('direction')), name)
        elif name and (history in ('castle', 'monastery') or (history == 'ruins' and t.get('ruins') in ('castle', 'monastery'))) \
                and t.get('castle_type') not in ('manor', 'fortress_wall', 'hillfort'):
            places[(o.id, o.is_area())] = (CASTLE, *spot, UNKNOWN, UNKNOWN, name)
        elif name and history == 'monument' and ('wikidata' in t or 'wikipedia' in t or t.get('tourism') == 'attraction'):
            # Known ones only: every village has a stone with a name.
            places[(o.id, o.is_area())] = (MONUMENT, *spot, UNKNOWN, UNKNOWN, name)
        if o.is_node() and name and t.get('place') in ('city', 'town', 'village', 'suburb', 'quarter', 'neighbourhood'):
            towns.append((*spot, name, t.get('place')))
        if 'heritage' in t or (history and history not in SMALL):
            monuments.append(spot)
    squares = {}
    for lat, lon in monuments:
        squares.setdefault((lat // 500, lon // 800), []).append((lat, lon))
    for lat, lon, name, kind in towns:
        near = 0
        for y in range(lat // 500 - 1, lat // 500 + 2):
            for x in range(lon // 800 - 1, lon // 800 + 2):
                near += sum((a - lat) ** 2 + ((b - lon) * 0.64) ** 2 < AROUND ** 2 for a, b in squares.get((y, x), ()))
        if near >= OLD:
            places[(lat, lon, name)] = (TOWN, lat, lon, near, kind, name)
    return cells, places


def join(target, parts):
    cells, places = {}, {}
    for part in parts:
        with open(part, 'rb') as f:
            c, p = pickle.load(f)
        for key, value in c.items():
            if RANK[value] > RANK[cells.get(key, 0)]:
                cells[key] = value
        places.update(p)
    # One old town counts once: the place with the most monuments, a town before its quarters.
    towns = sorted((p for p in places.values() if p[0] == TOWN),
                   key=lambda p: (p[4] not in ('city', 'town', 'village'), -p[3]))
    kept = []
    for p in towns:
        if all((p[1] - q[1]) ** 2 + ((p[2] - q[2]) * 0.64) ** 2 > 900 ** 2 for q in kept):
            kept.append(p)
    out = [p for p in places.values() if p[0] != TOWN] + [(TOWN, p[1], p[2], UNKNOWN, UNKNOWN, p[5]) for p in kept]
    out = sorted(set(out))
    tiles = {}
    for key, value in cells.items():
        row, col = divmod(key, 10000)
        tile = tiles.setdefault(row // ROWS * 1000 + col // COLS, bytearray(ROWS * COLS // 2))
        at = row % ROWS * COLS + col % COLS
        tile[at >> 1] |= value << (at % 2 * 4)
    with open(target, 'wb') as f:
        f.write(b'NAVISCN1' + struct.pack('<II', len(tiles), len(out)))
        for key in sorted(tiles):
            f.write(struct.pack('<I', key) + tiles[key])
        for kind, lat, lon, a, b, name in out:
            raw = name.encode()[:200].decode(errors='ignore').encode()
            f.write(struct.pack('<BiiHHB', kind, lat, lon, a, b, len(raw)) + raw)
    print(len(tiles), 'tiles,', {k: sum(p[0] == k for p in out) for k in (VIEW, CASTLE, TOWN, MONUMENT)})
    print('towns:', ', '.join(p[5] for p in kept[:80]))


if __name__ == '__main__':
    if sys.argv[1] == 'read':
        with open(sys.argv[3], 'wb') as f:
            pickle.dump(read(sys.argv[2]), f)
    else:
        join(sys.argv[2], sys.argv[3:])
