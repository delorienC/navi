import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../traffic_models.dart';
import 'geo_math.dart';
import 'route_grid.dart';

/// Largest distance between a report and the route in meters.
const double trafficMaxOffset = 150;

/// Most motorways asked for per route.
const int trafficMaxRoads = 6;

final RegExp _roadRef = RegExp(r'(?<![A-Za-z])A\s?(\d{1,3})(?!\d)');
final RegExp _jamText = RegExp(
  r'\bStau\b|Stillstand|stockender Verkehr',
  caseSensitive: false,
);
/// A line that names an accident: "- Unfall", "- Unfall mit mehreren
/// Fahrzeugen", "Unfall, seit ...". Words that only continue it (Unfallstelle,
/// Unfallaufnahme), a negation ("kein Unfall") and a line saying it is over do
/// not count.
final RegExp _accidentLine = RegExp(r'^(?:-\s*)?Unfall(?![A-Za-zÄÖÜäöüß])', caseSensitive: false);
final RegExp _accidentOver = RegExp(r'beseitigt|geräumt|aufgehoben|beendet|vorbei', caseSensitive: false);

/// Types of the API that say the traffic itself is slow. The type
/// "unspecified" also stands on a lane closed for work vehicles: that is a jam
/// only if the text names one or a loss of time.
const _jamTypes = {'STATIONARY_TRAFFIC', 'QUEUING_TRAFFIC', 'SLOW_TRAFFIC', 'HEAVY_TRAFFIC'};

final RegExp _delayText = RegExp(r'Reisezeitverlust:\s*(\d+)\s*Minute');

/// Does the text of a report name an accident?
bool namesAccident(String description) => [
      for (final line in description.split('\n').map((l) => l.trim()))
        if (_accidentLine.hasMatch(line) && !_accidentOver.hasMatch(line)) line,
    ].isNotEmpty;

/// All motorway numbers in a road reference like "A 66 / E 35 / A 5",
/// written without space ("A66").
List<String> motorwayRefs(String? ref) =>
    _roadRef.allMatches(ref ?? '').map((m) => 'A${m.group(1)}').toList();

/// Motorways the route uses, the longest stretch first, at most [max].
List<String> motorwaysOnRoute(RouteResult route, {int max = trafficMaxRoads}) {
  final meters = <String, double>{};
  for (final step in route.steps) {
    for (final road in {
      ...motorwayRefs(step.ref),
      ...motorwayRefs(step.name),
    }) {
      meters[road] = (meters[road] ?? 0) + step.distance;
    }
  }
  final roads = meters.keys.toList()
    ..sort((a, b) => meters[b]!.compareTo(meters[a]!));
  return roads.take(max).toList();
}

/// Reads one list of the API. Throws [FormatException] on anything else.
List<TrafficEvent> parseTrafficFeed(
  String body,
  TrafficFeed feed,
  String road,
) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    throw const FormatException('Verkehrsdaten sind kein JSON');
  }
  final list = json is Map ? json[feed.name] : null;
  if (list is! List) {
    throw const FormatException('Verkehrsdaten haben ein unbekanntes Format');
  }
  final out = <TrafficEvent>[];
  for (final item in list) {
    if (item is! Map) continue;
    final event = _parseEvent(item.cast<String, dynamic>(), feed, road);
    if (event != null) out.add(event);
  }
  return out;
}

TrafficEvent? _parseEvent(
  Map<String, dynamic> j,
  TrafficFeed feed,
  String road,
) {
  final geometry = _geometry(j['geometry']);
  final position =
      _latLng(j['coordinate']) ?? (geometry.isEmpty ? null : geometry.first);
  if (position == null) return null;
  final description = _text(j['description']);
  final delay = _delayText.firstMatch(description)?.group(1);
  return TrafficEvent(
    id: '${j['identifier'] ?? '$road-${position.latitude}-${position.longitude}'}',
    road: road,
    kind: _kind(feed, j, description),
    title: (j['title'] as String?) ?? road,
    subtitle: ((j['subtitle'] as String?) ?? '').trim(),
    description: description,
    position: position,
    geometry: geometry.isEmpty ? [position] : geometry,
    blocked: '${j['isBlocked']}' == 'true',
    future: j['future'] == true,
    start: DateTime.tryParse('${j['startTimestamp']}'),
    delayMinutes: delay == null ? null : int.parse(delay),
    accident: feed == TrafficFeed.warning && namesAccident(description),
    cause: _cause(description),
  );
}

TrafficKind _kind(
  TrafficFeed feed,
  Map<String, dynamic> j,
  String description,
) {
  switch (feed) {
    case TrafficFeed.roadworks:
      return TrafficKind.roadworks;
    case TrafficFeed.closure:
      return TrafficKind.closure;
    case TrafficFeed.warning:
      final jam =
          _jamTypes.contains(j['abnormalTrafficType']) || _delayText.hasMatch(description) || _jamText.hasMatch(description);
      if (jam) return TrafficKind.jam;
      return namesAccident(description) ? TrafficKind.accident : TrafficKind.hazard;
  }
}

/// The first event the text lists ("- Fahrbahnschäden"); the lost time is none.
String? _cause(String description) {
  for (final line in description.split('\n').map((l) => l.trim())) {
    if (line.startsWith('- ') && !line.contains('Reisezeitverlust')) return line.substring(2).trim();
  }
  return null;
}

String _text(Object? description) => description is List
    ? description.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).join('\n')
    : '${description ?? ''}'.trim();

double? _number(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');

LatLng? _latLng(Object? c) {
  if (c is! Map) return null;
  final lat = _number(c['lat']), lon = _number(c['long']);
  return lat == null || lon == null ? null : LatLng(lat, lon);
}

List<LatLng> _geometry(Object? g) {
  final coords = g is Map ? g['coordinates'] : null;
  if (coords is! List) return const [];
  final out = <LatLng>[];
  for (final c in coords) {
    if (c is! List || c.length < 2) continue;
    final lon = _number(c[0]), lat = _number(c[1]);
    if (lat != null && lon != null) out.add(LatLng(lat, lon));
  }
  return out;
}

/// A point of a report with the direction the report runs there.
class _Sample {
  final LatLng point;
  final double? heading;
  const _Sample(this.point, this.heading);
}

/// Points about every 100 m (at most about 80 per report) with their heading.
List<_Sample> _samples(List<LatLng> line) {
  if (line.length < 2) return [_Sample(line.first, null)];
  final cumulative = cumulativeDistances(line);
  final step = (cumulative.last / 80).clamp(100.0, double.infinity);
  final kept = <LatLng>[line.first];
  var lastAt = 0.0;
  for (var i = 1; i < line.length; i++) {
    if (cumulative[i] - lastAt >= step) {
      kept.add(line[i]);
      lastAt = cumulative[i];
    }
  }
  if (kept.length == 1 || distanceMeters(kept.last, line.last) > 20) {
    kept.add(line.last);
  }
  if (kept.length == 1) return [_Sample(kept.first, null)];
  return [
    for (var i = 0; i < kept.length; i++)
      _Sample(
        kept[i],
        i < kept.length - 1
            ? bearingDegrees(kept[i], kept[i + 1])
            : bearingDegrees(kept[i - 1], kept[i]),
      ),
  ];
}

/// Do [a] and [b] tell of the same thing? The API gives a report a new id
/// whenever it is updated, so the place decides: the same motorway, direction
/// and kind, and stretches that touch (within [gap] metres).
bool sameReport(TrafficEvent a, TrafficEvent b, {double gap = 500}) {
  if (a.id == b.id) return true;
  if (a.road != b.road || a.kind != b.kind || a.subtitle != b.subtitle) return false;
  bool touches(TrafficEvent from, TrafficEvent to) {
    if (to.geometry.length < 2) {
      return [from.geometry.first, from.geometry.last].any((p) => distanceMeters(p, to.geometry.first) <= gap);
    }
    final cumulative = cumulativeDistances(to.geometry);
    return [from.geometry.first, from.geometry.last]
        .any((p) => projectOnLine(p, to.geometry, cumulative).offset <= gap);
  }

  return touches(a, b) || touches(b, a);
}

/// Gives each report of [now] the id its predecessor in [before] had, so what
/// was closed, said or tried once stays so.
List<RouteTrafficEvent> keepIds(List<RouteTrafficEvent> now, List<RouteTrafficEvent> before) {
  final free = {for (final e in before) e.event.id: e.event};
  for (final e in now) {
    free.remove(e.event.id);
  }
  return [
    for (final e in now)
      if (before.any((b) => b.event.id == e.event.id))
        e
      else
        switch (free.values.where((b) => sameReport(b, e.event)).firstOrNull) {
          final b? => (free..remove(b.id), e.withId(b.id)).$2,
          null => e,
        },
  ];
}

/// Keeps the reports that lie on [route] (within [maxOffset] meters, running
/// the same way as the route), sorted by where they start along the route.
/// Reports for later ([TrafficEvent.future]) are dropped.
List<RouteTrafficEvent> reportsOnRoute(
  List<TrafficEvent> events,
  RouteResult route, {
  double maxOffset = trafficMaxOffset,
}) {
  if (route.points.length < 2) return const [];
  assert(maxOffset <= RouteGrid.reach);
  final grid = RouteGrid(route), out = <RouteTrafficEvent>[];
  for (final event in events) {
    if (event.future) continue;
    final match = _match(event, grid, maxOffset);
    if (match != null) out.add(match);
  }
  out.sort((a, b) => a.alongStart.compareTo(b.alongStart));
  return out;
}

/// Largest difference between report and route direction that still counts
/// as the same way (the road may bend between the sampled points).
const double _maxHeadingGap = 50;

double _routeHeading(RouteResult route, int segment) =>
    bearingDegrees(route.points[segment], route.points[segment + 1]);

RouteTrafficEvent? _match(
  TrafficEvent event,
  RouteGrid grid,
  double maxOffset,
) {
  final samples = _samples(event.geometry);
  var hits = 0;
  var from = double.infinity, to = -1.0, nearest = double.infinity;
  for (final s in samples) {
    final p = grid.project(s.point, heading: s.heading);
    if (p == null || p.offset > maxOffset) continue;
    final gap = s.heading == null ? 0.0 : angleBetween(s.heading!, _routeHeading(grid.route, p.segment));
    if (gap > _maxHeadingGap) continue;
    hits++;
    if (p.along < from) from = p.along;
    if (p.along > to) to = p.along;
    if (p.offset < nearest) nearest = p.offset;
  }
  if (hits == 0) return null;
  final mostlyOnRoute = hits / samples.length >= 0.5;
  final closes = event.kind == TrafficKind.closure || event.blocked;
  return RouteTrafficEvent(
    event: event,
    alongStart: from,
    alongEnd: to,
    offset: nearest,
    blocksRoute: closes && mostlyOnRoute,
  );
}
