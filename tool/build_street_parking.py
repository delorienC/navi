#!/usr/bin/env python3
"""Builds assets/roads/street_parking.bin: the stretches of road beside which one
may park, from OpenStreetMap extracts (data (c) OpenStreetMap contributors, ODbL).

  python3 tool/build_street_parking.py read hessen.osm.pbf hessen.street   (one per state)
  python3 tool/build_street_parking.py join assets/roads/street_parking.bin *.street

Needs pyosmium. The file: "NAVISTP2", number of squares (uint32, little endian),
per square of 0.1 x 0.1 degrees its key lat*10 * 1000 + lon*10, where it begins
(counted from the end of this list) and how many stretches it has (3 x uint32).
A square: number of names of streets and zones (uint16), each with its length
(uint8); number of weeks (uint16), each with the number of its parts (uint8) and
those: days as bits from Monday, from and to in quarters of an hour (3 x uint8);
then the stretches: lat and lon of the start in the square in 1e-5 degrees (2 x uint16),
the end counted from there (2 x int16), flags (uint8), number of the name from 1,
0 for none (uint16), and if the flags say so the longest stay in quarters of an
hour (uint8), when one may not park there, the zone, when it costs something
(uint16 each: week or name from 1, week 0 for hours not known). Flags: bits 0-1
fee (0 unknown, 1 free, 2 paid), 2 stay, 3 one-way, 4 not always, 5 but with a
permit, 6 zone, 7 hours that cost.
Read by StreetParkingFile.
"""
import math
import pickle
import struct
import sys
from collections import namedtuple

from build_parking import CLOSED, FREE, PAID, UNKNOWN, fee, metres2, stay
from parking_hours import WEEK, clauses, hours, spans

ROADS = {'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street'}
# separate: beside the road, but drawn as an area of its own.
BESIDE = {'lane', 'street_side', 'on_kerb', 'half_on_kerb', 'shoulder', 'yes', 'separate',
          'parallel', 'diagonal', 'perpendicular', 'marked'}
AREAS = {'lane', 'street_side', 'on_kerb', 'half_on_kerb', 'shoulder'}
# Longer stretches are cut (m); a shorter one is no more than a car or two.
LONGEST, SHORTEST = 150, 12


ALWAYS, UNSURE = WEEK, 'unsure'
# May one park: by whom not, and when (quarter hours of a week, or UNSURE).
Bar = namedtuple('Bar', 'permit zone when', defaults=(False, '', frozenset()))
NONE = Bar()


def _more(a, b):
    return UNSURE if UNSURE in (a, b) else a | b


def barred(get, zone):
    """The Bar of a side: only with a permit, or not at all. None: never."""
    permit = ban = frozenset()
    access, limit = get(':access') or '', get(':restriction') or ''
    if access in ('residents', 'permit') or access == 'private' and zone:
        permit = ALWAYS
    elif access in CLOSED:
        return None
    if limit and '@' not in limit and limit not in ('none', 'no'):
        return None  # no stopping, only loading, only taxis ...
    said = clauses(access) + clauses(get(':access:conditional'))
    for value, when in said:
        when = UNSURE if when is None else when
        if value in CLOSED:
            permit = _more(permit, when)
        elif value == 'yes' and (permit or '@' in access):
            permit = UNSURE if when == UNSURE else ALWAYS - when  # free only then
    for value, when in clauses(limit) + clauses(get(':restriction:conditional')):
        if value not in ('none', 'no'):
            when = UNSURE if when is None else when
            # With a zone these are the hours kept for those who live there.
            if zone and value == 'no_parking':
                permit = _more(permit, when)
            else:
                ban = _more(ban, when)
    # The old way to say it.
    old, times = get('', 'condition'), get(':time_interval', 'condition')
    if old:
        when = ALWAYS if not times else hours(times)
        when = UNSURE if when is None else when
        if old == 'residents':
            permit = _more(permit, when)
        elif old in CLOSED or old in ('no_parking', 'no_stopping', 'loading', 'loading_only', 'taxi'):
            ban = _more(ban, when)
    if ban:
        # Not to be told apart in one line: then nobody may park in either.
        both = _more(ban, permit)
        return None if both == ALWAYS else Bar(False, '', both)
    return Bar(True, zone, permit) if permit else NONE


def paying(get):
    """(fee, quarter hours that cost, None for no hours known)."""
    paid = fee({'fee': get(':fee') or ''})
    old, times = get('', 'condition'), get(':time_interval', 'condition')
    if old in ('ticket', 'residents_or_ticket') and paid == UNKNOWN:
        return PAID, hours(times) if times else None
    if old == 'free' and paid == UNKNOWN:
        return FREE, None
    for value, when in clauses(get(':fee')) + clauses(get(':fee:conditional')):
        if when and value == 'no':
            return PAID, ALWAYS - when
        if when and value == 'yes':
            return PAID, when
    return paid, None


def side(tags, which):
    """(fee, stay, Bar, paid hours) of one side of the road, None if one may not
    park there."""
    def get(what='', of=''):
        for s in (which, 'both'):
            value = tags.get(f'parking:{of}:{s}{what}' if of else f'parking:{s}{what}')
            if value:
                return value
        return None

    how = get() or get('', 'lane')
    if how not in BESIDE:
        return None
    zone = (get(':zone') or get(':residents', 'condition') or '').strip()
    bar = barred(get, zone if len(zone) <= 12 and zone not in ('yes', 'no') else '')
    if bar is None:
        return None
    paid, when = paying(get)
    return paid, stay(get(':maxstay')), bar, when


def _worse(s):
    """The better side of a road counts: open to all, free before unknown."""
    bar = s[2].when
    return (len(WEEK) if bar == UNSURE else len(bar)), (FREE, UNKNOWN, PAID).index(s[0]), -(s[1] or 1000)


def street(tags):
    """(fee, stay, name, one-way, Bar, paid hours) of a road beside which one may
    park, or None."""
    if tags.get('highway') not in ROADS or any(tags.get(k) in CLOSED for k in ('access', 'vehicle', 'motor_vehicle')):
        return None
    sides = [s for s in (side(tags, 'left'), side(tags, 'right')) if s]
    if not sides:
        return None
    paid, longest, bar, when = min(sides, key=_worse)
    name = (tags.get('name') or '').strip()
    oneway = tags.get('oneway') in ('yes', '1', '-1') or tags.get('junction') == 'roundabout'
    return paid, longest, name if len(name) <= 60 else '', oneway, bar, when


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
    """What street() says, of spaces beside a road drawn as an area, or None."""
    if tags.get('amenity') != 'parking' or tags.get('parking') not in AREAS:
        return None

    def get(what='', of=''):
        return tags.get(what[1:]) if what and not of else None

    bar = barred(get, (tags.get('zone') or '')[:12])
    if bar is None:
        return None
    paid, when = paying(get)
    return paid, stay(tags.get('maxstay')), '', False, bar, when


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
    names = sorted({n for s in stretches for n in (s[6], s[8].zone) if n})
    out = struct.pack('<H', len(names))
    for n in names:
        raw = n.encode()
        out += bytes([len(raw)]) + raw
    number = {n: i + 1 for i, n in enumerate(names)}
    # Number 0 is "at hours not known", ALWAYS is one like the others.
    weeks = sorted({w for s in stretches for w in (s[8].when, s[9]) if w and w != UNSURE}, key=sorted)
    out += struct.pack('<H', len(weeks))
    for w in weeks:
        parts = spans(w)
        out += bytes([len(parts)]) + b''.join(struct.pack('<BBB', *p) for p in parts)
    week = {UNSURE: 0, **{w: i + 1 for i, w in enumerate(weeks)}}
    for lat, lon, to_lat, to_lon, paid, longest, name, oneway, bar, pay in stretches:
        out += struct.pack('<HHhhBH', lat % 10000, lon % 10000, to_lat - lat, to_lon - lon,
                           paid | bool(longest) << 2 | bool(oneway) << 3 | bool(bar.when) << 4 | bar.permit << 5 | bool(bar.zone) << 6 | bool(pay) << 7, number.get(name, 0))
        out += bytes([longest]) if longest else b''
        out += struct.pack('<H', week[bar.when]) if bar.when else b''
        out += struct.pack('<H', number[bar.zone]) if bar.zone else b''
        out += struct.pack('<H', week[pay]) if pay else b''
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
        f.write(b'NAVISTP2' + struct.pack('<I', len(squares)) + index + body)


def join(target, parts):
    found = []
    for part in parts:
        with open(part, 'rb') as f:
            found += pickle.load(f)
    write(target, found)
    print(len(set(found)), 'stretches; unknown, free, paid:', [sum(s[4] == f for s in found) for f in range(3)],
          'with a permit, not at hours, hours not known:', sum(s[8].permit for s in found),
          sum(bool(s[8].when) and not s[8].permit for s in found), sum(s[8].when == UNSURE for s in found))


if __name__ == '__main__':
    if sys.argv[1] == 'read':
        with open(sys.argv[3], 'wb') as f:
            pickle.dump(read(sys.argv[2]), f)
    else:
        join(sys.argv[2], sys.argv[3:])
