import 'dart:isolate';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'geo_math.dart';
import 'own_map/land_pack.dart';
import 'road_data/road_library.dart';

/// The area of a municipality in degrees.
typedef Area = ({double south, double west, double north, double east});

/// The middle of a municipality often lies in the woods, far from the town it
/// is named after (Rüdesheim am Rhein: 5.6 km). This looks for the town itself
/// in the maps on the phone; null if it is not there.
Future<LatLng?> townOnPhone(String name, Area area) async {
  final packs = await RoadLibrary.instance.lands();
  return packs.isEmpty ? null : Isolate.run(() => townIn(packs, name, area));
}

/// Towns searched for earlier, before Navi knew this: those that lie far from
/// the town of their name are moved there. Streets and houses stay.
Future<List<Place>> mendTowns(
  List<Place> places, {
  Future<LatLng?> Function(String name, Area area) town = townOnPhone,
}) async {
  final only = RegExp(r'^(\d{5}|(\d{5}, )?Deutschland)$');
  return [
    for (final p in places)
      if (only.hasMatch(p.subtitle)) await _mended(p, town) else p,
  ];
}

Future<Place> _mended(Place p, Future<LatLng?> Function(String name, Area area) town) async {
  const room = 0.08;
  final at = p.location;
  final found = await town(p.name, (
    south: at.latitude - room,
    west: at.longitude - room * 1.5,
    north: at.latitude + room,
    east: at.longitude + room * 1.5,
  ));
  if (found == null || distanceMeters(found, at) < 1000) return p;
  return Place(name: p.name, subtitle: p.subtitle, location: found);
}

/// The calculation behind [townOnPhone] (public for tests).
LatLng? townIn(List<String> packs, String name, Area area) {
  const zoom = 12, tiles = 1 << zoom;
  double column(double lon) => (lon + 180) / 360 * tiles;
  double row(double lat) {
    final s = math.sin(lat * math.pi / 180);
    return (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * tiles;
  }

  final found = <({int kind, String name, LatLng at})>[];
  for (final path in packs) {
    final pack = LandPack.open(path);
    if (pack == null) continue;
    try {
      for (var x = column(area.west).floor(); x <= column(area.east).floor(); x++) {
        for (var y = row(area.north).floor(); y <= row(area.south).floor(); y++) {
          for (final p in pack.tile(zoom, x, y)?.places ?? const <LandPlace>[]) {
            if (p.kind == PlaceKind.hamlet || !sameTown(name, p.name)) continue;
            final n = math.pi * (1 - 2 * (y + p.y / LandPack.extent) / tiles);
            final at = LatLng(
              math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi,
              (x + p.x / LandPack.extent) / tiles * 360 - 180,
            );
            if (inArea(at, area)) found.add((kind: p.kind.index, name: p.name, at: at));
          }
        }
      }
    } finally {
      pack.close();
    }
  }
  int off(String town) => (town.length - name.length).abs();
  found.sort((a, b) => a.kind != b.kind ? a.kind - b.kind : off(a.name) - off(b.name));
  return found.firstOrNull?.at;
}

bool inArea(LatLng p, Area a) =>
    p.latitude >= a.south && p.latitude <= a.north && p.longitude >= a.west && p.longitude <= a.east;

/// Whether a town gives the municipality its name: "Rüdesheim" and "Rüdesheim
/// am Rhein", "Oestrich" and "Oestrich-Winkel".
bool sameTown(String municipality, String town) {
  String words(String s) => ' ${s.toLowerCase().split(RegExp(r'[^a-zäöüß]+')).where((w) => w.isNotEmpty).join(' ')} ';
  final a = words(municipality), b = words(town);
  return b.trim().isNotEmpty && (a.contains(b) || b.contains(a));
}
