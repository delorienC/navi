import 'package:latlong2/latlong.dart';

import 'texts.dart';

/// Source line the app must show next to traffic reports.
const String trafficAttribution = Texts.attributionTraffic;

/// The three report lists of the Autobahn API.
enum TrafficFeed { warning, roadworks, closure }

/// What a report means for the driver.
enum TrafficKind { jam, roadworks, closure, hazard, accident }

/// One report of the Autobahn API.
class TrafficEvent {
  final String id;

  /// Motorway without space, e.g. "A66".
  final String road;
  final TrafficKind kind;
  final String title;

  /// Direction text of the API, e.g. "Frankfurt -> Würzburg".
  final String subtitle;
  final String description;

  /// Position of the report (start of the affected stretch).
  final LatLng position;

  /// Affected stretch in driving direction. Never empty.
  final List<LatLng> geometry;

  /// The API marks the stretch as blocked.
  final bool blocked;

  /// The report is announced for later and not valid yet.
  final bool future;
  final DateTime? start;

  /// Travel time loss named in the text, in minutes.
  final int? delayMinutes;

  /// The text names an accident ("- Unfall" under "Ereignismeldung"). With
  /// [kind] jam this is a jam with an accident; an accident alone has the
  /// kind [TrafficKind.accident].
  final bool accident;

  const TrafficEvent({
    required this.id,
    required this.road,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.position,
    required this.geometry,
    required this.blocked,
    required this.future,
    this.start,
    this.delayMinutes,
    this.accident = false,
    this.cause,
  });

  /// What the text names as the event ("Fahrbahnschäden"), null if nothing.
  final String? cause;

  /// The same report under the [id] it had before.
  TrafficEvent withId(String id) => TrafficEvent(
    id: id,
    road: road,
    kind: kind,
    title: title,
    subtitle: subtitle,
    description: description,
    position: position,
    geometry: geometry,
    blocked: blocked,
    future: future,
    start: start,
    delayMinutes: delayMinutes,
    accident: accident,
    cause: cause,
  );
}

/// A report that lies on the route.
class RouteTrafficEvent {
  final TrafficEvent event;

  /// Meters along the route where the report starts and ends.
  final double alongStart;
  final double alongEnd;

  /// Smallest distance between route and report in meters.
  final double offset;

  /// The report closes the route, the driver cannot pass.
  final bool blocksRoute;

  const RouteTrafficEvent({
    required this.event,
    required this.alongStart,
    required this.alongEnd,
    required this.offset,
    required this.blocksRoute,
  });

  /// Metres of the route the report covers.
  double get length => alongEnd - alongStart;

  RouteTrafficEvent withId(String id) => RouteTrafficEvent(
    event: event.withId(id),
    alongStart: alongStart,
    alongEnd: alongEnd,
    offset: offset,
    blocksRoute: blocksRoute,
  );
}

/// Reports for one route, plus what could not be loaded.
class TrafficReport {
  /// Motorways of the route that were asked for.
  final List<String> roads;

  /// Reports on the route, sorted by distance along the route.
  final List<RouteTrafficEvent> events;

  /// Motorways for which at least one list could not be loaded.
  final List<String> failedRoads;

  /// When the oldest data used here was fetched, null without data.
  final DateTime? updated;

  /// When the warnings (jams, accidents, hazards) of each motorway were
  /// fetched; a motorway without data is missing.
  final Map<String, DateTime> warningsAt;

  const TrafficReport({
    this.roads = const [],
    this.events = const [],
    this.failedRoads = const [],
    this.updated,
    this.warningsAt = const {},
  });

  bool get hasError => failedRoads.isNotEmpty;

  /// First report that closes the route, null if none.
  RouteTrafficEvent? get firstBlocking {
    for (final e in events) {
      if (e.blocksRoute) return e;
    }
    return null;
  }
}
