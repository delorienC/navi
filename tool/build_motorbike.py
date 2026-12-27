#!/usr/bin/env python3
"""Builds assets/roads/motorbike.bin: roads that are open to cars but closed to
motorbikes, from OpenStreetMap extracts (data (c) OpenStreetMap contributors, ODbL).

  python3 tool/build_motorbike.py read hessen.osm.pbf hessen.part   (one per state)
  python3 tool/build_motorbike.py join assets/roads/motorbike.bin *.part

Needs pyosmium. The file: "NAVIBIK1", number of roads (uint32, little endian).
A road: when (uint8: 0 always, 1 on Saturdays, Sundays and holidays only),
number of points (uint16), the first in 1e-5 degrees (lat, lon as int32), the
others as the step from the one before (2 x int16). Read by MotorbikeBans.
"""
import pickle
import re
import struct
import sys

ALWAYS, WEEKEND = 0, 1
ROADS = {'motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'road'}
SHUT = {'no', 'private', 'agricultural', 'forestry', 'delivery', 'customers'}
WEEK_DAYS = re.compile(r'\b(mo|tu|we|th|fr)\b')


def when(tags):
    """ALWAYS, WEEKEND or None if motorbikes may drive there."""
    if tags.get('highway', '').replace('_link', '') not in ROADS:
        return None
    for key in ('motorcar', 'motor_vehicle', 'vehicle', 'access'):
        if key in tags:
            if tags[key] in SHUT:
                return None  # closed to cars as well: no route leads there
            break
    if tags.get('motorcycle') in SHUT:
        return ALWAYS
    times = (tags.get('motorcycle:conditional') or '').lower()
    if not re.match(r'\s*no\s*@', times):
        return None
    days = re.search(r'\b(sa|su|ph)\b', times) and not WEEK_DAYS.search(times.replace('we ', ' '))
    return WEEKEND if days else ALWAYS


def read(path):
    import osmium
    found = []
    # Two passes: only the places of the roads found are needed.
    ways = [(w.id, when(w.tags), [n.ref for n in w.nodes])
            for w in osmium.FileProcessor(path, osmium.osm.WAY)
            .with_filter(osmium.filter.KeyFilter('motorcycle', 'motorcycle:conditional')) if when(w.tags) is not None]
    wanted = {n for _, _, nodes in ways for n in nodes}
    at = {n.id: (round(n.location.lat * 1e5), round(n.location.lon * 1e5))
          for n in osmium.FileProcessor(path, osmium.osm.NODE).with_filter(osmium.filter.IdFilter(wanted))} if wanted else {}
    for way, time, nodes in ways:
        line = [at[n] for n in nodes if n in at]
        if len(line) > 1:
            found.append((way, time, line))
    return found


def record(time, line):
    out = struct.pack('<BHii', time, len(line), *line[0])
    for a, b in zip(line, line[1:]):
        out += struct.pack('<hh', b[0] - a[0], b[1] - a[1])
    return out


def write(target, found):
    roads = {way: (time, line) for way, time, line in found}  # on a border twice
    with open(target, 'wb') as f:
        f.write(b'NAVIBIK1' + struct.pack('<I', len(roads)))
        for way in sorted(roads):
            f.write(record(*roads[way]))
    return roads


def join(target, parts):
    found = []
    for part in parts:
        with open(part, 'rb') as f:
            found += pickle.load(f)
    roads = write(target, found)
    print(len(roads), 'roads,', sum(t == WEEKEND for t, _ in roads.values()), 'on weekends only')


if __name__ == '__main__':
    if sys.argv[1] == 'read':
        with open(sys.argv[3], 'wb') as f:
            pickle.dump(read(sys.argv[2]), f)
    else:
        join(sys.argv[2], sys.argv[3:])
