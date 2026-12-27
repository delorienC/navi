import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../logic/saved_places.dart';
import '../geo_math.dart';
import '../offline/roads.dart';
import '../own_map/land_pack.dart';
import '../road_data/road_library.dart';
import '../road_data/road_packs.dart';
import 'town_list.dart';
import '../error_trace.dart';

/// A town or a street found on the phone. [town]: where the street is, or a
/// bigger town near a place whose name there is more than once; [part]: the
/// part of [town] the street lies in; [beside]: the town that was asked for, if
/// the street is not in it.
typedef PhoneHit = ({String name, LatLng at, PlaceKind? kind, String? town, String? part, String? beside});

/// [house]: a house number was asked for; the phone knows streets only.
/// [noData]: no state is on the phone.
typedef PhoneHits = ({List<PhoneHit> hits, bool house, bool noData});

/// Searches towns and streets in the states loaded, without network.
Future<PhoneHits> searchOnPhone(String query, LatLng? near) async {
  final lands = await RoadLibrary.instance.lands(), roads = await RoadLibrary.instance.paths();
  if (lands.isEmpty) return (hits: const <PhoneHit>[], house: false, noData: true);
  return _inIsolate(lands, roads, query, near);
}

/// Picks out the towns of new maps, so that the first search is quick.
Future<void> prepareSearch() async {
  final lands = await RoadLibrary.instance.lands();
  if (lands.isNotEmpty) await _prepare(lands);
}

// Their own functions, so that nothing but these values goes to the isolate.
Future<void> _prepare(List<String> lands) => ErrorTrace.isolate(() {
  TownList.of(lands);
});
Future<PhoneHits> _inIsolate(List<String> lands, List<String> roads, String query, LatLng? near) =>
    ErrorTrace.isolate(() => PhoneSearch(TownList.of(lands), roads).find(query, near));

/// The calculation behind [searchOnPhone] (public for tests).
class PhoneSearch {
  final List<Town> towns;
  final List<String> _roads;
  PhoneSearch(this.towns, this._roads);

  static const _most = 10, _places = 4;

  /// So many towns of a name are looked through for a street.
  static const _mostTowns = 4;

  /// Where a street is looked for if no town is named (m): nearby first.
  static const _around = [12000.0, 35000.0];

  PhoneHits find(String query, LatLng? near) {
    final (words, numbers) = _split(query);
    if (words.isEmpty) return (hits: const [], house: false, noData: false);
    final named = _named(words, near);
    final places = named.where((n) => n.rest.isEmpty).toList();
    final streets = _streets(words, [
      for (final n in named)
        if (!n.rest.every(_common.contains)) n,
    ], near);
    // At most four towns, unless there are too few streets.
    final some = places.take(math.max(_places, _most - streets.length));
    if (some.isEmpty && streets.isEmpty) {
      // The street is not there, but the town is: better than nothing.
      final near = [
        for (final n in named)
          if (n.whole && n.rest.length < words.length) _townHit(n.town),
      ];
      return (hits: near.take(_places).toList(), house: false, noData: false);
    }
    // The same name first, then what begins so; towns before streets.
    final hits = [
      for (final rank in const [0, 1, 2]) ...[
        for (final n in some)
          if (rank == (n.whole ? 0 : 1)) _townHit(n.town),
        for (final (r, hit) in streets)
          if (r == rank) hit,
      ],
    ].take(_most).toList();
    return (hits: hits, house: numbers.isNotEmpty && hits.any((h) => h.kind == null), noData: false);
  }

  /// The words to look for, and those of a house number ("12a", "12 a"). A
  /// postcode is not on the phone.
  static (List<String>, List<String>) _split(String query) {
    final words = <String>[], numbers = <String>[];
    var after = false;
    for (final w in SavedPlaces.normalize(query).split(' ')) {
      if (w.isEmpty || RegExp(r'^\d{5}$').hasMatch(w)) continue;
      final number = RegExp(r'^\d+[a-z]?$').hasMatch(w);
      if (number || (after && w.length == 1)) {
        numbers.add(w);
      } else {
        words.add(w);
      }
      after = number;
    }
    return (words, numbers);
  }

  /// The towns named in [words], with the words left for a street; the best
  /// fitting, biggest and nearest first.
  List<({Town town, List<String> rest, bool exact, bool whole})> _named(List<String> words, LatLng? near) {
    final out = <({Town town, List<String> rest, bool exact, bool whole})>[];
    for (final t in towns) {
      final key = t.key.split(' ');
      ({Town town, List<String> rest, bool exact, bool whole})? best;
      for (var i = 0; i < words.length; i++) {
        var n = 0;
        while (n < key.length && i + n < words.length && key[n] == words[i + n]) {
          n++;
        }
        // The last word may still be typed.
        final typing =
            i + n == words.length - 1 && n < key.length && words.last.length >= 3 && key[n].startsWith(words.last);
        if (typing) n++;
        // "Bad" alone names no town if a street is asked for, too.
        if (n == 0 || (n < key.length && n < words.length && key[n - 1].length < 4)) continue;
        final rest = [...words.take(i), ...words.skip(i + n)];
        if (best == null || rest.length < best.rest.length) {
          best = (town: t, rest: rest, exact: n == key.length && !typing, whole: !typing);
        }
      }
      if (best != null) out.add(best);
    }
    int order(
      ({Town town, List<String> rest, bool exact, bool whole}) a,
      ({Town town, List<String> rest, bool exact, bool whole}) b,
    ) {
      if (a.rest.length != b.rest.length) return a.rest.length - b.rest.length;
      if (_big(a.town) != _big(b.town)) return _big(a.town) ? -1 : 1;
      if (a.whole != b.whole) return a.whole ? -1 : 1;
      if (a.exact != b.exact) return a.exact ? -1 : 1;
      if (near == null) return a.town.kind.index - b.town.kind.index;
      return distanceMeters(near, a.town.at).compareTo(distanceMeters(near, b.town.at));
    }

    return out..sort(order);
  }

  static bool _big(Town t) => t.kind.index <= PlaceKind.town.index;

  /// Words that alone are no name of a street: "Berliner Straße" is none in
  /// the "Berliner Siedlung".
  static const _common = {
    'strasse',
    'weg',
    'platz',
    'allee',
    'am',
    'an',
    'im',
    'in',
    'auf',
    'der',
    'den',
    'dem',
    'zum',
    'zur',
  };

  PhoneHit _townHit(Town t) {
    final twins = towns.where((o) => o.key == t.key && !identical(o, t)).length;
    final big = twins == 0 ? null : _nearest(t.at, (o) => _big(o) && !identical(o, t));
    return (name: t.name, at: t.at, kind: t.kind, town: big?.name, part: null, beside: null);
  }

  Town? _nearest(LatLng at, bool Function(Town) wanted, {double within = 60000}) {
    Town? best;
    var least = within;
    for (final t in towns) {
      if ((t.at.latitude - at.latitude).abs() * 111195 > least || !wanted(t)) continue;
      final d = distanceMeters(at, t.at);
      if (d < least) {
        least = d;
        best = t;
      }
    }
    return best;
  }

  /// With how well the name fits (see [_Name.rank]).
  List<(int, PhoneHit)> _streets(
    List<String> words,
    List<({Town town, List<String> rest, bool exact, bool whole})> named,
    LatLng? near,
  ) {
    final pack = RoadPacks.open(_roads);
    if (pack == null) return const [];
    try {
      final found = <_Street>[];
      for (final (i, n) in named.take(_mostTowns).indexed) {
        found.addAll(_streetsIn(pack, n.town.at, n.town.reach, _Name(n.rest), n.town, i));
      }
      // No town named, or it is part of the name: "Am Bahnhof Camberg".
      for (final reach in near == null || found.isNotEmpty ? const <double>[] : _around) {
        found.addAll(_streetsIn(pack, near!, reach, _Name(words), null, 0));
        if (found.isNotEmpty) break;
      }
      final seen = <String>{};
      return [
        for (final s in found..sort((a, b) => a.compareTo(b)))
          if (seen.add('${s.name} ${s.town?.name} ${s.part?.name}'))
            (s.rank, (name: s.name, at: s.at, kind: null, town: s.town?.name, part: s.part?.name, beside: s.beside)),
      ];
    } finally {
      pack.close();
    }
  }

  /// The streets around [middle] whose name fits. [order]: of the town [asked].
  List<_Street> _streetsIn(RoadPacks pack, LatLng middle, double reach, _Name wanted, Town? asked, int order) {
    final set = RoadSet(), known = <Object, Uint8List>{};
    final wide = 111195 * math.cos(middle.latitude * math.pi / 180);
    final dLat = reach / 111195, dLon = reach / wide;
    for (var y = ((middle.latitude - dLat) * 100).floor(); y <= ((middle.latitude + dLat) * 100).floor(); y++) {
      for (var x = ((middle.longitude - dLon) / 0.015).floor(); x <= ((middle.longitude + dLon) / 0.015).floor(); x++) {
        final found = pack.at(y, x);
        if (found == null) continue;
        final names = found.$1.names, fits = known[found.$1] ??= Uint8List(names.length);
        set.add(
          found.$1,
          found.$1.rawAt(found.$2),
          (_) => true,
          named: (name) {
            if (fits[name] == 0) fits[name] = wanted.rank(names[name]) + 2; // 1: does not fit
            return fits[name] > 1;
          },
        );
      }
    }
    final byName = <String, List<List<LatLng>>>{};
    for (final r in set.roads) {
      final line = [for (var k = 0; k < r.length; k++) LatLng(r.lat[k] / 1e5, r.lon[k] / 1e5)];
      if (distanceMeters(line[line.length ~/ 2], middle) <= reach) (byName[r.name] ??= []).add(line);
    }
    return [
      for (final MapEntry(key: name, value: lines) in byName.entries)
        for (final points in _whole(lines)) _street(name, _middle(points), asked, wanted.rank(name), order, middle),
    ];
  }

  /// Puts the pieces of a street together. Those far apart are another street
  /// of the same name.
  static List<List<LatLng>> _whole(List<List<LatLng>> lines) {
    const gap = 400.0;
    bool close(List<LatLng> a, List<LatLng> b) => a.any((p) => b.any((q) => distanceMeters(p, q) < gap));
    final out = <List<LatLng>>[];
    for (final line in lines) {
      final ends = [line.first, line[line.length ~/ 2], line.last];
      final mine = [
        for (final o in out)
          if (close(ends, o)) o,
      ];
      out.removeWhere(mine.contains);
      out.add([...ends, for (final o in mine) ...o]);
    }
    return out;
  }

  _Street _street(String name, LatLng at, Town? asked, int rank, int order, LatLng middle) {
    var town = _nearest(at, (t) => t.kind != PlaceKind.hamlet, within: 14000);
    Town? part;
    if (town != null && town.kind == PlaceKind.suburb) {
      // The town it is a part of: a city reaches farther than a small town.
      Town? whole;
      var least = 1.0;
      for (final t in towns.where(_big)) {
        if ((t.at.latitude - at.latitude).abs() > 0.13) continue;
        final d = distanceMeters(t.at, at) / t.reach;
        if (d < least) {
          least = d;
          whole = t;
        }
      }
      if (whole != null) {
        part = town;
        town = whole;
      }
    }
    final there = asked == null || identical(town, asked) || identical(part, asked);
    return _Street(name, at, town, part, rank, order, there ? null : asked.name, distanceMeters(at, middle));
  }

  /// The point of the street nearest to its middle.
  static LatLng _middle(List<LatLng> points) {
    var lat = 0.0, lon = 0.0;
    for (final p in points) {
      lat += p.latitude / points.length;
      lon += p.longitude / points.length;
    }
    final m = LatLng(lat, lon);
    return points.reduce((a, b) => distanceMeters(a, m) <= distanceMeters(b, m) ? a : b);
  }
}

class _Street implements Comparable<_Street> {
  final String name;
  final LatLng at;
  final Town? town, part;
  final int rank, order;

  /// The town that was asked for, if the street is not in it.
  final String? beside;
  final double off;
  _Street(this.name, this.at, this.town, this.part, this.rank, this.order, this.beside, this.off);

  @override
  int compareTo(_Street o) => rank != o.rank
      ? rank - o.rank
      : order != o.order
      ? order - o.order
      : (beside == null) != (o.beside == null)
      ? (beside == null ? -1 : 1)
      : off.compareTo(o.off);
}

/// The name of a street that is looked for.
class _Name {
  final List<String> words;
  final String _joined;
  _Name(this.words) : _joined = words.join();

  /// 0 the same, 1 begins so, 2 holds all words, -1 does not fit.
  int rank(String name) {
    if (name.isEmpty) return -1;
    final key = SavedPlaces.normalize(name), joined = key.replaceAll(' ', '');
    // "Straße des 17. Juni": the number belongs to the name.
    final plain = joined.replaceAll(RegExp(r'\d'), '');
    if (joined == _joined || plain == _joined) return 0;
    if (joined.startsWith(_joined)) return 1;
    final parts = key.split(' ');
    return words.every((w) => parts.any((p) => p.startsWith(w) || (w.length > 4 && p.contains(w)))) ? 2 : -1;
  }
}
