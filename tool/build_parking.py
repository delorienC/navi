#!/usr/bin/env python3
"""Builds assets/roads/parking.bin: public car parks and places for motorbikes
from OpenStreetMap extracts (data (c) OpenStreetMap contributors, ODbL).

  python3 tool/build_parking.py read hessen.osm.pbf hessen.part   (one per state)
  python3 tool/build_parking.py join assets/roads/parking.bin *.part

Needs pyosmium. The file: "NAVIPRK1", number of squares (uint32, little endian),
per square of 0.1 x 0.1 degrees its key lat*10 * 1000 + lon*10, where its places
begin (counted from the end of this list) and how many they are (3 x uint32).
A place: lat and lon in the square in 1e-5 degrees (2 x uint16), flags (uint8),
then what the flags say: price of an hour and of a day in cents (uint16 each),
longest stay in quarters of an hour (uint8), length and bytes of the name.
Flags: bits 0-1 kind (0 open, 1 multi-storey, 2 underground, 3 motorbikes),
bits 2-3 fee (0 unknown, 1 free, 2 paid), 4 hour, 5 day, 6 stay, 7 name.
A multi-storey or underground one that takes motorbikes has a second record of
kind 3. Many garages below a house are mapped only by their entrance: one that
is open to all for sure is a place of its own. Read by ParkingFile.
"""
import pickle
import re
import struct
import sys

OPEN, MULTI, UNDER, BIKE = range(4)
UNKNOWN, FREE, PAID = range(3)
CLOSED = {'private', 'no', 'customers', 'permit', 'residents', 'employees', 'delivery', 'military', 'forestry',
          'agricultural', 'staff', 'members', 'disabled'}
# Along a street there is no place to lead to.
STREET = {'street_side', 'lane', 'on_kerb', 'half_on_kerb', 'shoulder', 'carports', 'garage_boxes', 'sheds'}
NUMBER = r'(\d{1,3}(?:[.,]\d{1,2})?)'
MONEY = rf'(?:(?:€|eur|euro)\s*{NUMBER}|{NUMBER}\s*(?:€|eur|euro))'
PER = r'\s*(?:max\.?\s*)?(?:/|per|pro|je|p\.)\s*'
HOUR = re.compile(MONEY + PER + r'(?:1\s*)?(?:h\b|hour|hr|std|stunde)')
HALF = re.compile(MONEY + PER + r'(?:30\s*min|half|halbe)')
DAY = re.compile(MONEY + PER + r'(?:1\s*)?(?:d\b|day|tag|24\s*h)')


def cents(match):
    if not match:
        return None
    value = round(float((match.group(1) or match.group(2)).replace(',', '.')) * 100)
    return value if 0 < value <= 10000 else None


def prices(text):
    """(an hour, a day) in cents from the free text of charge; None if not sure."""
    t = (text or '').lower()
    hour, half = cents(HOUR.search(t)), cents(HALF.search(t))
    return hour or (half * 2 if half else None), cents(DAY.search(t))


def stay(text):
    """The longest stay in quarters of an hour; None if there is none."""
    m = re.fullmatch(r'\s*(\d+(?:[.,]\d+)?)\s*(m|min|minutes?|minuten|h|hr|hours?|stunden?|std\.?)\s*', (text or '').lower())
    if not m:
        return None
    quarters = float(m.group(1).replace(',', '.')) * (4 if m.group(2)[0] in 'hs' else 1 / 15)
    return round(quarters) if 1 <= quarters <= 96 else None


def fee(tags):
    f = (tags.get('fee') or '').lower()
    if f == 'no':
        return FREE
    return PAID if f and f not in ('unknown', 'donation') else UNKNOWN


def place(tags):
    """(kind, fee, hour, day, stay, name, takes motorbikes) or None."""
    what = tags.get('amenity')
    if what not in ('parking', 'motorcycle_parking') or tags.get('access') in CLOSED:
        return None
    if tags.get('parking') in STREET and what == 'parking':
        return None
    kind = BIKE if what == 'motorcycle_parking' else {
        'multi-storey': MULTI, 'underground': UNDER}.get(tags.get('parking'), OPEN)
    paid = fee(tags)
    hour, day = prices(tags.get('charge')) if paid != FREE else (None, None)
    if hour or day:
        paid = PAID
    name = (tags.get('name') or '').strip()
    if len(name) > 60:
        name = ''
    return kind, paid, hour, day, stay(tags.get('maxstay')), name, tags.get('motorcycle') in ('yes', 'designated')


def entrance(tags):
    """The garage behind an entrance that is mapped alone, as place(); None if it
    is not said to be open to all: most of them belong to those who live there."""
    if tags.get('parking') not in ('underground', 'multi-storey'):
        return None
    if tags.get('access') not in ('yes', 'permissive', 'public') and not (tags.get('fee') or tags.get('name')):
        return None
    return place({**{t: tags.get(t) for t in ('parking', 'access', 'fee', 'charge', 'maxstay', 'name', 'motorcycle')},
                  'amenity': 'parking'})


def read(path):
    import osmium
    found, entrances = [], []
    keys = osmium.filter.KeyFilter('amenity')
    for o in osmium.FileProcessor(path).with_locations().with_areas(keys).with_filter(keys):
        t = o.tags
        if t.get('amenity') == 'parking_entrance' and o.is_node() and t.get('access') not in CLOSED:
            entrances.append((round(o.location.lat * 1e5), round(o.location.lon * 1e5), entrance(t)))
            continue
        p = place(t)
        if p is None or (o.is_way() and o.is_closed()):
            continue  # a closed way comes again as an area
        try:
            if o.is_node():
                ring = [(o.location.lat, o.location.lon)]
            elif o.is_area():
                ring = [(n.lat, n.lon) for n in max(o.outer_rings(), key=len)]
            else:
                continue
        except osmium.InvalidLocationError:
            continue
        lat, lon = (sum(v) / len(ring) for v in zip(*ring))
        found.append((round(lat * 1e5), round(lon * 1e5), *p))
    return found, entrances


def metres2(a, b):
    return ((a[0] - b[0]) * 1.11) ** 2 + ((a[1] - b[1]) * 0.71) ** 2


def at_entrance(found, entrances):
    """Into a garage one drives where its entrance is, not in its middle. Then
    the garages of which only the entrance is mapped."""
    squares = {}
    for e in entrances:
        squares.setdefault((e[0] // 200, e[1] // 300), []).append(e)
    garages = {}
    for p in found:
        if p[2] in (MULTI, UNDER):
            garages.setdefault((p[0] // 200, p[1] // 300), []).append(p)
            near = [e for y in (-1, 0, 1) for x in (-1, 0, 1)
                    for e in squares.get((p[0] // 200 + y, p[1] // 300 + x), ())]
            best = min(near, key=lambda e: metres2(p, e), default=None)
            if best and metres2(p, best) <= 120 ** 2:
                p = (*best[:2], *p[2:])
        yield p
    for e in entrances:
        square = garages.setdefault((e[0] // 200, e[1] // 300), [])
        near = [p for y in (-1, 0, 1) for x in (-1, 0, 1)
                for p in garages.get((e[0] // 200 + y, e[1] // 300 + x), ())]
        if e[2] and all(metres2(p, e) > 120 ** 2 for p in near):
            alone = (e[0], e[1], *e[2])
            square.append(alone)  # its other entrances are the same garage
            yield alone


def record(lat, lon, kind, paid, hour, day, longest, name):
    flags = kind | paid << 2 | bool(hour) << 4 | bool(day) << 5 | bool(longest) << 6 | bool(name) << 7
    out = struct.pack('<HHB', lat % 10000, lon % 10000, flags)
    out += struct.pack('<H', hour) if hour else b''
    out += struct.pack('<H', day) if day else b''
    out += bytes([longest]) if longest else b''
    raw = name.encode()
    return out + (bytes([len(raw)]) + raw if name else b'')


def write(target, found):
    squares = {}
    for lat, lon, kind, paid, hour, day, longest, name, bikes in sorted(set(found), key=str):
        own = squares.setdefault(lat // 10000 * 1000 + lon // 10000, [])
        own.append(record(lat, lon, kind, paid, hour, day, longest, name))
        if bikes and kind in (MULTI, UNDER):
            own.append(record(lat, lon, BIKE, paid, hour, day, longest, name))
    index, body = b'', b''.join(b''.join(squares[k]) for k in sorted(squares))
    at = 0
    for key in sorted(squares):
        index += struct.pack('<III', key, at, len(squares[key]))
        at += sum(map(len, squares[key]))
    with open(target, 'wb') as f:
        f.write(b'NAVIPRK1' + struct.pack('<I', len(squares)) + index + body)


def join(target, parts):
    found = []
    for part in parts:
        with open(part, 'rb') as f:
            found += at_entrance(*pickle.load(f))
    write(target, found)
    count = lambda i, v: sum(p[i] == v for p in found)
    print(len(found), 'places; open, multi, under, bikes:', [count(2, k) for k in range(4)],
          'unknown, free, paid:', [count(3, k) for k in range(3)], 'with price:', sum(bool(p[4] or p[5]) for p in found))


if __name__ == '__main__':
    if sys.argv[1] == 'read':
        with open(sys.argv[3], 'wb') as f:
            pickle.dump(read(sys.argv[2]), f)
    else:
        join(sys.argv[2], sys.argv[3:])
