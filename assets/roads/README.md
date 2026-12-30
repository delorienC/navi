# Road files

Road data © OpenStreetMap contributors, ODbL. All files but `accidents.bin` are built from the free
extracts of [Geofabrik](https://download.geofabrik.de/europe/germany/) with the
scripts in `tool/`. Apart from `states.json` none of them is in git.

## Files of the states, loaded by the app

The app comes without them: it loads those of the states, one or all, from the
address given by `--dart-define=ROAD_DATA_BASE=…`. A release build takes only an
address with https. That address serves
`index.json`, `<state>.roads` (the roads) and `<state>.land` (what the map drawn
on the phone needs besides the roads). A file `hessen.roads` put in this folder
is used as well, but does not count as a state.

`RAW` holds `<state>.osm.pbf` and `<state>.poly` of the states and of their
neighbours, so the cells on a border are whole. `OUT` is what gets served.
Build the land first, so `index.json` lists it:

```
mkdir -p OUT
python3 tool/build_map.py cut RAW/hessen.osm.pbf RAW/hessen.cut.pbf       # each state and neighbour
python3 tool/build_map.py build RAW/hessen.osm.pbf RAW/hessen.poly OUT/hessen.land RAW/*.cut.pbf
python3 tool/build_roads.py RAW OUT hessen
```

`build_roads.py` also writes `states.json`, the outlines of the states. Copy it
into this folder.

## Files of the whole country, built into the app

| File | What it holds | Without it |
| --- | --- | --- |
| `points.bin` | traffic lights, zebra and rail crossings (1.2 MB) | the map shows none of them |
| `scenery.bin` | the land beside the roads, viewpoints, castles, old towns (3.3 MB) | no scenic route |
| `parking.bin` | public car parks (2.3 MB) | nothing to park at |
| `street_parking.bin` | stretches of road beside which one may park (3.9 MB) | nothing to park at |
| `motorbike.bin` | roads open to cars but closed to motorbikes | motorbikes get the routes of cars |
| `accidents.bin` | places with many accidents with injured people (7 KB) | no warning before them |

`points.bin` is made in one run from all extracts. For the others, run `read`
once per state, then `join` once:

```
python3 tool/build_points.py assets/roads/points.bin RAW/*.osm.pbf

python3 tool/build_scenery.py read RAW/hessen.osm.pbf RAW/hessen.scenery
python3 tool/build_scenery.py join assets/roads/scenery.bin RAW/*.scenery

python3 tool/build_parking.py read RAW/hessen.osm.pbf RAW/hessen.parking
python3 tool/build_parking.py join assets/roads/parking.bin RAW/*.parking

python3 tool/build_street_parking.py read RAW/hessen.osm.pbf RAW/hessen.street
python3 tool/build_street_parking.py join assets/roads/street_parking.bin RAW/*.street

python3 tool/build_motorbike.py read RAW/hessen.osm.pbf RAW/hessen.motorbike
python3 tool/build_motorbike.py join assets/roads/motorbike.bin RAW/*.motorbike
```

`accidents.bin` does not come from OpenStreetMap but from the
[Unfallatlas](https://unfallatlas.statistikportal.de/) © Statistische Ämter des
Bundes und der Länder, licence
[dl-de/by-2-0](https://www.govdata.de/dl-de/by-2-0), changed: only places with
at least 12 accidents, or 5 with killed or seriously injured people, within 50 m
in the years given. It takes the zip files of
[opengeodata.nrw.de](https://www.opengeodata.nrw.de/produkte/transport_verkehr/unfallatlas/)
(EPSG25832, CSV) as they are:

```
python3 tool/build_accidents.py assets/roads/accidents.bin Unfallorte2023_*.zip Unfallorte2024_*.zip Unfallorte2025_*.zip
```

## Python

The scripts need Python with the packages `osmium` and, for `build_map.py`,
`shapely`. Their tests run with `python3 -m unittest discover -s tool`.
