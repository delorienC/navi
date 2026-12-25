"""The list beside the packs of roads and land: index.json for the download, states.json
for the app's assets (which states a route goes through, known without asking
any server) and the README with the licence."""
import hashlib
import json
import os
import struct
import zlib

import road_extract

NAMES = {
    'baden-wuerttemberg': 'Baden-Württemberg', 'bayern': 'Bayern', 'berlin': 'Berlin',
    'brandenburg': 'Brandenburg', 'bremen': 'Bremen', 'hamburg': 'Hamburg', 'hessen': 'Hessen',
    'mecklenburg-vorpommern': 'Mecklenburg-Vorpommern', 'niedersachsen': 'Niedersachsen',
    'nordrhein-westfalen': 'Nordrhein-Westfalen', 'rheinland-pfalz': 'Rheinland-Pfalz',
    'saarland': 'Saarland', 'sachsen': 'Sachsen', 'sachsen-anhalt': 'Sachsen-Anhalt',
    'schleswig-holstein': 'Schleswig-Holstein', 'thueringen': 'Thüringen',
}

README = """# Straßendaten für Navi, je Bundesland

Diese Dateien (*.roads, *.land, index.json, states.json) sind eine abgeleitete
Datenbank aus OpenStreetMap und stehen unter der
Open Database License (ODbL) 1.0: https://opendatacommons.org/licenses/odbl/1-0/

- Daten: © OpenStreetMap-Mitwirkende, https://www.openstreetmap.org/copyright
- Auszüge: Geofabrik GmbH, https://download.geofabrik.de
- Stand der Daten: {date}
- Änderungen (*.roads): nur Straßen für Autos mit wenigen Merkmalen (Tempolimit, Name,
  Einbahnstraße, Zufahrt, Abbiegeverbote, Sperrpfosten), ohne Feld- und
  Waldwege, Linien leicht vereinfacht, in Zellen von etwa 1 km in ein eigenes
  Format gepackt; Zellen an Landesgrenzen aus beiden Ländern zusammengesetzt.
- Änderungen (*.land): nur Flächen (Siedlung, Gewerbe, Wald, Grün, Wasser),
  Flüsse, Bahnstrecken, größere Straßen und Ortsnamen, vereinfacht und in
  Kacheln für drei Maßstäbe geteilt; daraus zeichnet Navi die Karte ohne Netz.
- Erzeugt mit tool/build_roads.py und tool/build_map.py aus dem Navi-Quellcode.

Die Lizenz des Navi-Quellcodes (PolyForm Noncommercial) gilt für diese Dateien
nicht. Ohne Gewähr: Die Angaben können falsch oder veraltet sein, es gelten
die Schilder.
"""


def pack_date(path):
    with open(path, 'rb') as f:
        f.read(8)
        size = struct.unpack('<I', f.read(4))[0]
        return json.loads(zlib.decompress(f.read(size)))['date']


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def write(raw, out):
    listed, known = [], []
    for state, name in NAMES.items():
        pack = os.path.join(out, state + '.roads')
        poly = os.path.join(raw, state + '.poly')
        land = os.path.join(out, state + '.land')
        size = land_size = 0
        if os.path.exists(pack):
            size = os.path.getsize(pack)
            entry = {'id': state, 'file': state + '.roads', 'size': size,
                     'sha256': sha256(pack), 'date': pack_date(pack)}
            if os.path.exists(land):
                land_size = os.path.getsize(land)
                entry['land'] = {'file': state + '.land', 'size': land_size, 'sha256': sha256(land)}
            listed.append(entry)
        if os.path.exists(poly):
            rings = [[[round(a, 4), round(b, 4)] for a, b in r] for r in road_extract.outline(poly)]
            known.append({'id': state, 'name': name, 'size': size, 'land': land_size, 'outline': rings})
    with open(os.path.join(out, 'index.json'), 'w') as f:
        json.dump({'v': 1, 'states': listed}, f, separators=(',', ':'))
    with open(os.path.join(out, 'states.json'), 'w') as f:
        json.dump({'v': 1, 'states': known}, f, ensure_ascii=False, separators=(',', ':'))
    dates = sorted({s['date'] for s in listed})
    with open(os.path.join(out, 'README.md'), 'w') as f:
        f.write(README.format(date=', '.join(dates)))
