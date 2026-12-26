import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../../route_scenes.dart';
import '../geo_math.dart';
import '../moon.dart';
import '../route_boxes.dart';
import '../scenery.dart';
import '../sun.dart';
import 'graph.dart';
import 'refused.dart';
import 'route_builder.dart';
import 'route_cost.dart';
import 'scenic_cost.dart';
import 'search.dart';
import 'sight_stop.dart';
import 'way_tree.dart';

/// The scenic route: along nice land and sights, at most [longest] times as
/// long as the fastest. If the sun rises or sets on the way it leads by a
/// viewpoint that looks there, in time. Null if none is worth the longer way.
class ScenicRoute {
  final Graph g;
  final List<int> first; // the edges to begin with
  final int goal;

  /// The fastest way.
  final List<int> fast;
  final LatLng from, to;
  final Uint8List file;

  /// The file of [ParkingFile]: without it no place to stop is named.
  final Uint8List? parking;
  final DateTime now;

  /// What is left of the scenic route when the car has turned off it: the way
  /// leads back onto it further on, instead of a long new search.
  final List<LatLng> keep;
  ScenicRoute(this.g, this.first, this.goal, this.fast,
      {required this.from, required this.to, required this.file, required this.now, this.parking, this.keep = const []});

  static const longest = 2.0;
  static const _strong = 24.0;

  /// How much of a long way may be scenic, the most first.
  static const _widths = [0.5, 0.32, 0.2];

  /// How often the weight of the scenery is narrowed down, and how many tours
  /// past other places are tried.
  static const _steps = 5, _tours = 10;

  /// No new tour is tried after this time: a slow phone shows what it has.
  static const _patience = Duration(seconds: 12);

  /// A route must be this much nicer than the fastest (0 to 1). If that is nice
  /// in parts itself, as beside a river: nice enough and so many times nicer,
  /// or with so many more places.
  static const _worth = 0.12, _fair = 0.25, _better = 1.3, _moreSights = 3;

  /// A way that takes longer than another must be nicer by this much: no
  /// detour for a difference nobody sees.
  static const _clearly = 0.02;

  /// The fastest itself is scenic from here on.
  static const _itself = 0.5;

  /// At the viewpoint this long before the sun's moment at the earliest, and
  /// this long after it at the latest.
  static const _before = Duration(minutes: 25), _after = Duration(minutes: 1);

  /// Viewpoints tried for the sun, and how near (m) a road must pass.
  static const _tries = 4, _beside = 200.0;

  RouteResult? find() {
    final route = _find();
    return route?.copyWith(scenes: _stops.on(route, route.scenes!));
  }

  late SightStops _stops;
  late double _least; // the time of the fastest

  RouteResult? _find() {
    final least = _time(fast), most = least * longest;
    final room = 0.05 + distanceMeters(from, to) / 111195 * 0.4;
    final scenery = Scenery(file,
        south: math.min(from.latitude, to.latitude) - room,
        north: math.max(from.latitude, to.latitude) + room,
        west: math.min(from.longitude, to.longitude) - room * 1.5,
        east: math.max(from.longitude, to.longitude) + room * 1.5);
    _stops = SightStops(scenery, parking);
    if (keep.length > 1) {
      final path = search(g, first, goal, cost: _KeepCost(g, edgesAlong(g, [keep])));
      if (path == null) return null;
      final route = buildRoute(g, path, to);
      return route.copyWith(scenes: _scenes(route, path, scenery));
    }
    final score = SceneScore(g, scenery, lightOnTheWay(from, to, now, least * 1.25));

    final sun = _bySun(scenery, score, least, most);
    if (sun != null) return sun;
    _least = least;
    final plain = _rate(fast, score, scenery);
    final best = _nicest(plain, score, scenery, most);
    if (best == null || best.scenes.isEmpty || !_worthIt(best, plain)) {
      // The fastest is the scenic one itself, as along the Rhine: it says so.
      final itself = plain.nice >= _itself && plain.places >= _moreSights && !plain.scenes.night;
      return itself ? plain.route.copyWith(scenes: plain.scenes) : null;
    }
    return best.route.copyWith(scenes: best.scenes);
  }

  _Rated _rate(List<int> path, SceneScore score, Scenery scenery) {
    final route = buildRoute(g, path, to);
    return _Rated(path, route, _scenes(route, path, scenery), _niceness(path, score), _time(path) / _least);
  }

  static bool _worthIt(_Rated r, _Rated fast) {
    final towns = r.scenes.count(SightKind.town) - fast.scenes.count(SightKind.town);
    // In the dark one old town more is reason enough.
    if (r.scenes.night) return r.nice >= fast.nice + _worth || towns > 0;
    return r.nice >= fast.nice + _worth ||
        (r.nice >= _fair && r.nice >= fast.nice * _better) ||
        (r.nice >= fast.nice && r.places >= fast.places + _moreSights);
  }

  /// The nicest way that stays within the time. Counting the scenery less makes
  /// it shorter, so the weight is narrowed down to what just fits. On a long
  /// drive even that may be no better than the motorway: then a part of it is
  /// scenic. By day a tour past places that lie off this way may be nicer still.
  _Rated? _nicest(_Rated fast, SceneScore score, Scenery scenery, double most) {
    final clock = Stopwatch()..start();
    _Rated? best;
    bool take(List<int>? path) {
      if (path == null || _time(path) > most) return false;
      final r = _rate(path, score, scenery);
      final b = best;
      if (b == null || r.value > b.value + (r.longer > b.longer + 0.1 ? _clearly : 0)) best = r;
      return true;
    }

    var weight = _strong, step = 4.0;
    for (var i = 0; i < _steps; i++) {
      final fits = take(search(g, first, goal, cost: ScenicCost(g, score, weight)));
      if (fits && i == 0) break;
      weight = fits ? weight * step : weight / step;
      if (i > 0) step = math.sqrt(step);
    }
    if (best == null || !_worthIt(best!, fast)) {
      for (final width in _widths) {
        for (var i = 0; i < 3; i++) {
          final begin = (1 - width) * i / 2;
          take(search(g, first, goal, cost: ScenicCost.part(g, score, _strong / 2, (begin, begin + width), from, to)));
        }
        if (best != null && _worthIt(best!, fast)) break;
      }
    }
    if (!fast.scenes.night) {
      final places = _places(best ?? fast, scenery, most / _time(fast.path)), ways = _Tours(this, score, places);
      for (final edge in places) {
        if (clock.elapsed > _patience) break;
        // The shortest first: if that takes too long, the others do as well.
        for (final weight in const [1.0, 4.0, _strong]) {
          final path = ways.by(edge, weight)?.$1;
          if (path == null || _time(path) > most) break;
          if (!_turnsBack(path)) take(path);
        }
      }
    }
    return best;
  }

  /// Roads to try a tour over: where the most places are close together that
  /// [on] does not pass, and that are not too far off for [longer] the time.
  List<int> _places(_Rated on, Scenery scenery, double longer) {
    final whole = distanceMeters(from, to), seen = {for (final s in on.scenes.sights) s.at};
    final groups = <int, List<Sight>>{};
    for (final s in scenery.sights) {
      if (s.name.isEmpty || s.kind == SightKind.town || seen.contains(s.at)) continue;
      if (distanceMeters(from, s.at) + distanceMeters(s.at, to) > whole * math.sqrt(longer)) continue;
      (groups[(s.at.latitude * 25).floor() * 10000 + (s.at.longitude * 16).floor()] ??= []).add(s);
    }
    int spots(List<Sight> group) => {for (final s in group) _spot(s.at)}.length;
    final most = groups.values.toList()..sort((a, b) => spots(b).compareTo(spots(a)));
    final edges = _edgesAt([for (final group in most.take(_tours * 2)) ...group]);
    return [for (final group in most.take(_tours * 2)) ?group.map((s) => edges[s]).nonNulls.firstOrNull].take(_tours).toList();
  }

  /// Whether the way drives a stretch there and back, or twice.
  bool _turnsBack(List<int> path) {
    final links = <int>{};
    var twice = 0.0;
    for (final e in path) {
      if (!links.add(e >> 1)) twice += g.length(e);
    }
    return twice > 300;
  }

  double _time(List<int> path) {
    var sum = 0.0;
    for (var i = 0; i < path.length; i++) {
      sum += g.time(path[i]) + (i == 0 ? 0 : turnCost(g, path[i - 1], path[i]));
    }
    return sum;
  }

  double _niceness(List<int> path, SceneScore score) {
    var sum = 0.0, length = 0.0;
    for (final e in path) {
      sum += g.length(e) * score.of(e);
      length += g.length(e);
    }
    return length == 0 ? 0 : sum / length;
  }

  // --- the sun -------------------------------------------------------------

  RouteResult? _bySun(Scenery scenery, SceneScore score, double least, double most) {
    final sun = nextSun(now, now.add(Duration(seconds: most.round()) + _before), from);
    if (sun == null) return null;
    final azimuth = sunAt(sun.at, from).azimuth;
    final whole = distanceMeters(from, to), pace = whole / least;
    final wanted = sun.at.difference(now).inSeconds - 600.0;
    final all = <(Sight, double)>[];
    for (final s in scenery.sights) {
      if (s.kind != SightKind.view || !s.faces(azimuth)) continue;
      final there = distanceMeters(from, s.at), on = distanceMeters(s.at, to);
      if ((there + on) / pace > most * 1.1) continue;
      final off = (there / pace * 1.2 - wanted).abs();
      if (off < 1800) all.add((s, off + (s.name.isEmpty ? 600 : 0)));
    }
    all.sort((a, b) => a.$2.compareTo(b.$2));
    final near = _edgesAt([for (final a in all.take(40)) a.$1]);
    final views = [for (final (s, _) in all) if (near[s] != null) s].take(_tries);
    final ways = _Tours(this, score, [for (final s in views) near[s]!]);
    for (final s in views) {
      final edge = near[s]!;
      for (final weight in [8.0, 2.0, 0.3]) {
        final path = ways.by(edge, weight);
        if (path == null) break;
        final (edges, at) = path;
        if (_time(edges) > most) continue;
        final route = buildRoute(g, edges, to), view = _onWay(s, route);
        final before = edges.sublist(0, at);
        final part = view.along - before.fold(0.0, (m, e) => m + g.length(e));
        final arrival = now.add(Duration(seconds: (_time(before) + part / g.pace(edges[at])).round()));
        if (arrival.isBefore(sun.at.subtract(_before)) || arrival.isAfter(sun.at.add(_after))) continue;
        final more = _scenes(route, edges, scenery);
        return route.copyWith(
            scenes: RouteScenes(
                sun: (rise: sun.rise, at: sun.at, view: view), sights: more.sights, lands: more.lands));
      }
    }
    return null;
  }

  /// The edge that passes each of [places], in the direction away from the start.
  Map<Sight, int> _edgesAt(List<Sight> places) {
    final best = <Sight, (double, int)>{};
    const cell = 400;
    final at = <int, List<Sight>>{};
    for (final s in places) {
      final y = (s.at.latitude * 1e5).round() ~/ cell, x = (s.at.longitude * 1e5).round() ~/ cell;
      for (var i = -1; i <= 1; i++) {
        for (var j = -1; j <= 1; j++) {
          (at[(y + i) * 100000 + x + j] ??= []).add(s);
        }
      }
    }
    for (var link = 0; link < g.edgeCount >> 1; link++) {
      final edge = link * 2, kind = g.road(edge).type.kind;
      if (kind.isHighway || kind.isRamp) continue;
      for (final (lat, lon) in g.places(edge, 100)) {
        for (final s in at[lat ~/ cell * 100000 + lon ~/ cell] ?? const <Sight>[]) {
          final d = g.metres(lat, lon, (s.at.latitude * 1e5).round(), (s.at.longitude * 1e5).round());
          if (d <= _beside && d < (best[s]?.$1 ?? double.infinity)) best[s] = (d, edge);
        }
      }
    }
    return {for (final MapEntry(:key, :value) in best.entries) key: value.$2};
  }

  // --- what comes on the way ------------------------------------------------

  static const _reach = {SightKind.view: 150.0, SightKind.castle: 400.0, SightKind.town: 450.0, SightKind.monument: 400.0};

  SightOnWay _onWay(Sight s, RouteResult r) =>
      SightOnWay(kind: s.kind, name: s.name, at: s.at, along: projectOnLine(s.at, r.points, r.cumulative).along);

  RouteScenes _scenes(RouteResult route, List<int> path, Scenery scenery) {
    // Only where the car drives on roads one can look around on.
    final beside = <int>{};
    final metres = <Land, double>{};
    var gone = 0.0, seen = 0.0, dark = true, day = false;
    const cell = 600;
    for (final e in path) {
      final kind = g.road(e).type.kind;
      final places = g.places(e, 200), middle = places[places.length ~/ 2];
      final time = now.add(Duration(seconds: (route.duration * gone / math.max(1, route.distance)).round()));
      final here = LatLng(middle.$1 / 1e5, middle.$2 / 1e5), sun = isLight(time, here);
      final light = sun || isMoonlit(time, here);
      day = day || sun;
      dark = dark && !light;
      gone += g.length(e);
      if (kind.isHighway || kind.isRamp) continue;
      for (final (lat, lon) in places) {
        beside.add(lat ~/ cell * 100000 + lon ~/ cell);
      }
      if (!light) continue;
      seen += g.length(e);
      final land = scenery.land(middle.$1, middle.$2);
      metres[land] = (metres[land] ?? 0) + g.length(e);
    }
    final sights = <SightOnWay>[], line = RouteBoxes(route);
    for (final s in scenery.sights) {
      final y = (s.at.latitude * 1e5).round() ~/ cell, x = (s.at.longitude * 1e5).round() ~/ cell;
      var close = false;
      // A castle over the river is seen from farther off.
      final castle = s.kind == SightKind.castle, rows = castle ? 3 : 1, columns = castle ? 4 : 1;
      for (var i = -rows; i <= rows && !close; i++) {
        for (var j = -columns; j <= columns; j++) {
          close = close || beside.contains((y + i) * 100000 + x + j);
        }
      }
      if (!close) continue;
      final p = line.project(s.at);
      final across = castle && p.offset <= SightStops.farthest && _stops.across(p.point, s.at);
      if (!across && p.offset > _reach[s.kind]!) continue;
      final time = now.add(Duration(seconds: (route.duration * p.along / route.distance).round()));
      if (s.kind != SightKind.town && !canSee(time, s.at)) continue;
      // The same place is often on the map twice.
      if (sights.any((o) => o.kind == s.kind && o.name == s.name && distanceMeters(o.at, s.at) < 500)) continue;
      sights.add(SightOnWay(kind: s.kind, name: s.name, at: s.at, along: p.along, across: across));
    }
    sights.sort((a, b) => a.along.compareTo(b.along));
    bool much(Land land, double part) => seen > 0 && (metres[land] ?? 0) >= math.max(1500, gone * part);
    return RouteScenes(sights: sights, night: dark, moonlit: !dark && !day, lands: {
      if (much(Land.forest, 0.25)) NiceLand.forest,
      if (much(Land.vineyard, 0.08)) NiceLand.vineyards,
      if (much(Land.water, 0.12)) NiceLand.water,
    });
  }
}

/// The ways over some links, for any weight of the scenery.
class _Tours {
  final ScenicRoute _r;
  final SceneScore _score;
  final Set<int> _over;
  final _trees = <double, WayTree>{};
  _Tours(this._r, this._score, Iterable<int> links)
      : _over = {for (final l in links) for (final e in [l, l ^ 1]) if (_r.g.out[_r.g.tail(e)].contains(e)) e};

  /// The way over [link], in the direction that is quicker, and the place of
  /// it in the way.
  (List<int>, int)? by(int link, double weight) {
    final tree = _trees[weight] ??= WayTree(_r.g, _r.first, _r.goal, _over, ScenicCost(_r.g, _score, weight));
    final a = tree.by(link), b = tree.by(link ^ 1);
    if (a == null || b == null) return a ?? b;
    return _r._time(b.$1) < _r._time(a.$1) ? b : a;
  }
}

/// The square of about a kilometre a place lies in.
int _spot(LatLng at) => (at.latitude * 100).floor() * 100000 + (at.longitude * 64).floor();

/// A way with what comes on it.
class _Rated {
  final List<int> path;
  final RouteResult route;
  final RouteScenes scenes;
  final double nice;

  /// So many times as long as the fastest.
  final double longer;
  _Rated(this.path, this.route, this.scenes, this.nice, this.longer);

  /// The sights, but those close together (the palaces of a town) are one.
  late final int places = {for (final s in scenes.sights) _spot(s.at)}.length;

  /// A place counts like a hundredth nicer, up to forty of them. Twice the
  /// time must be worth a tenth: no long tour that is hardly nicer.
  double get value => nice + math.min(40, places) * 0.01 - (longer - 1) * 0.1;
}

/// Seconds, on roads beside the chosen scenic route three times as many.
class _KeepCost extends FastestCost {
  final Set<int> _kept;
  const _KeepCost(super.g, this._kept);
  @override
  double edge(int e) => _kept.contains(e) ? g.time(e) : g.time(e) * 3;
}
