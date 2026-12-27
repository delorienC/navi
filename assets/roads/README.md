The app comes without road files: it loads those of the states, one or all, from
the address given by `--dart-define=ROAD_DATA_BASE=…` (`index.json` and `*.roads`,
made with `tool/build_roads.py` from the free OpenStreetMap extracts of Geofabrik,
with the neighbour states, so the border cells are whole). A file `hessen.roads`
put here is used as well, but does not count as a state. `states.json`,
made by the same run, holds the outlines of the states.
Road data © OpenStreetMap contributors, ODbL. Without any file the app
asks the road servers.

`points.bin` holds the traffic lights, zebra crossings and rail crossings of the
country (1.2 MB, not in git), made with `tool/build_points.py` from the same
extracts. Without it the map shows none of them.

`scenery.bin` holds what the land beside the roads looks like, and viewpoints,
castles and old towns of the country (3.3 MB, not in git), made with
`tool/build_scenery.py` from the same extracts. Without it there is no scenic
route.

`parking.bin` and `street_parking.bin` hold the public car parks and the
stretches of road beside which one may park (2.3 and 3.9 MB, not in git), made
with `tool/build_parking.py` and `tool/build_street_parking.py` from the same
extracts. Without them there is nothing to park at.

The scripts in `tool/` need Python with the package `osmium`; their tests run with
`python3 tool/test_build_roads.py` and so on.
