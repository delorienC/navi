#!/usr/bin/env python3
"""Builds assets/roads/accidents.bin: places where cars and motorbikes often had
accidents with injured people, from the Unfallatlas of the statistical offices
(licence dl-de/by-2-0, the data is changed by this script).

  python3 tool/build_accidents.py assets/roads/accidents.bin Unfallorte2023.zip [more.zip ...]

Takes the zip files with the CSV as they are published. A place counts from
MANY accidents, or SEVERE ones with killed or seriously injured people, within
RADIUS metres and all years given; every accident counts for one place only.
The file has the format of build_points.py with "NAVIACC1" and kind 0. Read by
AccidentSpots.
"""
import csv
import io
import math
import sys
import zipfile

from build_points import encode

RADIUS = 50.0
MANY = 12
SEVERE = 5
LAT_M = 111195.0


def rows(path):
    """(lat, lon, severe) of the accidents with a car or motorbike in one zip."""
    with zipfile.ZipFile(path) as archive:
        name = next(n for n in archive.namelist() if n.lower().endswith('.csv'))
        with archive.open(name) as raw:
            yield from accidents(io.TextIOWrapper(raw, 'utf-8-sig'))


def accidents(lines):
    for row in csv.DictReader(lines, delimiter=';'):
        if row['IstPKW'] == '1' or row['IstKrad'] == '1':
            yield (float(row['YGCSWGS84'].replace(',', '.')), float(row['XGCSWGS84'].replace(',', '.')),
                   row['UKATEGORIE'] in ('1', '2'))


def spots(found):
    """The places of [found], the one with the most accidents first."""
    cells = {}
    size = RADIUS / LAT_M
    for i, (lat, lon, _) in enumerate(found):
        # A square is at least RADIUS wide everywhere up to 60 degrees north.
        cells.setdefault((math.floor(lat / size), math.floor(lon / (2 * size))), []).append(i)

    def near(i):
        lat, lon, _ = found[i]
        y, x = math.floor(lat / size), math.floor(lon / (2 * size))
        shrink = math.cos(math.radians(lat))
        return [j for dy in (-1, 0, 1) for dx in (-1, 0, 1) for j in cells.get((y + dy, x + dx), ())
                if math.hypot(found[j][0] - lat, (found[j][1] - lon) * shrink) <= size]

    def weight(group):
        return len(group), sum(found[j][2] for j in group)

    def enough(group):
        many, severe = weight(group)
        return many >= MANY or severe >= SEVERE

    groups = []
    for i in range(len(found)):
        group = near(i)
        if enough(group):
            groups.append((weight(group), i, group))
    groups.sort(key=lambda g: (-g[0][0], -g[0][1], g[1]))
    used, out = set(), []
    for _, _, group in groups:
        rest = [j for j in group if j not in used]
        if enough(rest):
            used.update(rest)
            out.append((sum(found[j][0] for j in rest) / len(rest), sum(found[j][1] for j in rest) / len(rest)))
    return out


def write(places):
    points = [(n, 0, round(lat * 1e5), round(lon * 1e5)) for n, (lat, lon) in enumerate(places)]
    return b'NAVIACC1' + encode(points)[8:]


if __name__ == '__main__':
    places = spots([a for path in sys.argv[2:] for a in rows(path)])
    with open(sys.argv[1], 'wb') as f:
        f.write(write(places))
    print(len(places), 'places')
