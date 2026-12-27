import 'package:latlong2/latlong.dart';

import 'route_scenes.dart';
import 'route_wish.dart';
import 'services/geo_math.dart';
import 'texts_parking.dart';
import 'texts_screen.dart';

/// Fortbewegungsart für die Routenberechnung.
/// Saved by its place in the list: new ones at the end only.
enum TravelMode { car, bike, foot, motorbike }

extension TravelModeX on TravelMode {
  String get label => switch (this) {
        TravelMode.car => ParkingTexts.car,
        TravelMode.bike => ScreenTexts.bicycle,
        TravelMode.foot => ScreenTexts.onFoot,
        TravelMode.motorbike => ParkingTexts.motorbike,
      };

  /// It drives on the roads for motor vehicles, with their signs and limits.
  bool get motor => this == TravelMode.car || this == TravelMode.motorbike;

  /// A route for a motorbike is one for a car that leaves out what is closed
  /// to motorbikes: the drive along it is the same.
  TravelMode get routed => this == TravelMode.motorbike ? TravelMode.car : this;
}

/// Ein gefundener oder gewählter Ort.
enum PlaceSign { home, work, saved, town, street }

class Place {
  final String name;
  final String subtitle;
  final LatLng location;

  /// For its sign in the list; not saved.
  final PlaceSign? sign;

  const Place({required this.name, required this.subtitle, required this.location, this.sign});

  Map<String, dynamic> toJson() => {
        'name': name,
        'subtitle': subtitle,
        'lat': location.latitude,
        'lon': location.longitude,
      };

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        name: j['name'] as String,
        subtitle: (j['subtitle'] as String?) ?? '',
        location: LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
      );

  @override
  bool operator ==(Object other) =>
      other is Place &&
      other.name == name &&
      (other.location.latitude - location.latitude).abs() < 1e-6 &&
      (other.location.longitude - location.longitude).abs() < 1e-6;

  @override
  int get hashCode => Object.hash(name, location.latitude.toStringAsFixed(5),
      location.longitude.toStringAsFixed(5));
}

/// Ein Manöver (Abbiegen, Kreisverkehr …) aus der Routing-Antwort.
class Maneuver {
  final String type;
  final String? modifier;
  final int? exit;
  final LatLng location;

  /// Roundabout: where the route leaves it, seen from the way in. 0 is straight
  /// on, right is positive; null: not known.
  final double? exitAngle;

  const Maneuver({required this.type, this.modifier, this.exit, this.exitAngle, required this.location});

  Map<String, dynamic> toJson() => {
        't': type,
        'm': modifier,
        'e': exit,
        if (exitAngle != null) 'x': exitAngle,
        'lat': location.latitude,
        'lon': location.longitude,
      };

  factory Maneuver.fromJson(Map<String, dynamic> j) => Maneuver(
        type: j['t'] as String,
        modifier: j['m'] as String?,
        exit: (j['e'] as num?)?.toInt(),
        exitAngle: (j['x'] as num?)?.toDouble(),
        location: LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
      );
}

/// Ein Routenschritt: ein Manöver und die Strecke bis zum nächsten.
class RouteStep {
  final Maneuver maneuver;
  final String name;
  final String? ref;
  final String? destinations;
  final double distance; // Meter bis zum nächsten Manöver
  final double duration; // Sekunden

  /// Position des Manövers entlang der Route in Metern (wird berechnet).
  double alongRoute;

  RouteStep({
    required this.maneuver,
    required this.name,
    this.ref,
    this.destinations,
    required this.distance,
    required this.duration,
    this.alongRoute = 0,
  });

  Map<String, dynamic> toJson() => {
        'man': maneuver.toJson(),
        'name': name,
        'ref': ref,
        'dest': destinations,
        'd': distance,
        't': duration,
        'a': alongRoute,
      };

  factory RouteStep.fromJson(Map<String, dynamic> j) => RouteStep(
        maneuver: Maneuver.fromJson((j['man'] as Map).cast<String, dynamic>()),
        name: j['name'] as String,
        ref: j['ref'] as String?,
        destinations: j['dest'] as String?,
        distance: (j['d'] as num).toDouble(),
        duration: (j['t'] as num).toDouble(),
        alongRoute: (j['a'] as num).toDouble(),
      );

  RouteStep withExitAngle(double angle) => RouteStep(
        maneuver: Maneuver(
            type: maneuver.type,
            modifier: maneuver.modifier,
            exit: maneuver.exit,
            exitAngle: angle,
            location: maneuver.location),
        name: name,
        ref: ref,
        destinations: destinations,
        distance: distance,
        duration: duration,
        alongRoute: alongRoute,
      );

  /// Straßenname zum Anzeigen (Name, sonst Nummer wie "A 8").
  String get roadName {
    if (name.isNotEmpty && ref != null && ref!.isNotEmpty) return '$name ($ref)';
    if (name.isNotEmpty) return name;
    return ref ?? '';
  }
}

/// Eine berechnete Route.
class RouteResult {
  final List<LatLng> points;
  final List<RouteStep> steps;
  final double distance; // Meter
  final double duration; // Sekunden
  final TravelMode mode;

  /// Kumulierte Distanz bis zu jedem Punkt der Linie.
  final List<double> cumulative;

  /// True for a route that Navi saved on the phone earlier (no network).
  final bool stored;

  /// True for a route the phone calculated itself (no server).
  final bool offline;

  /// The wishes this route is the answer to (several: the same way).
  final Set<RouteWish> wishes;

  /// Traffic lights on the way; null: not counted.
  final int? lights;

  /// What there is to see, for the scenic route.
  final RouteScenes? scenes;

  RouteResult({
    required this.points,
    required this.steps,
    required this.distance,
    required this.duration,
    required this.mode,
    required this.cumulative,
    this.stored = false,
    this.offline = false,
    this.wishes = const {},
    this.lights,
    this.scenes,
  });

  /// The same route, marked as saved on the phone.
  RouteResult asStored() => copyWith(stored: true);

  RouteResult copyWith({
    List<RouteStep>? steps,
    double? duration,
    bool? stored,
    bool? offline,
    Set<RouteWish>? wishes,
    int? lights,
    RouteScenes? scenes,
  }) =>
      RouteResult(
        points: points,
        steps: steps ?? this.steps,
        distance: distance,
        duration: duration ?? this.duration,
        mode: mode,
        cumulative: cumulative,
        stored: stored ?? this.stored,
        offline: offline ?? this.offline,
        wishes: wishes ?? this.wishes,
        lights: lights ?? this.lights,
        scenes: scenes ?? this.scenes,
      );

  Map<String, dynamic> toJson() => {
        'p': [for (final q in points) ...[_r6(q.latitude), _r6(q.longitude)]],
        's': [for (final s in steps) s.toJson()],
        'd': distance,
        't': duration,
        'mode': mode.index,
      };

  /// Reads a route written by [toJson]; throws if it is broken.
  factory RouteResult.fromJson(Map<String, dynamic> j) {
    final flat = j['p'] as List;
    final pts = [
      for (var i = 0; i + 1 < flat.length; i += 2)
        LatLng((flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()),
    ];
    if (pts.length < 2) throw const FormatException('route too short');
    return RouteResult(
      points: pts,
      steps: [for (final s in j['s'] as List) RouteStep.fromJson((s as Map).cast<String, dynamic>())],
      distance: (j['d'] as num).toDouble(),
      duration: (j['t'] as num).toDouble(),
      mode: TravelMode.values[j['mode'] as int],
      cumulative: cumulativeDistances(pts),
    );
  }

  static double _r6(double v) => (v * 1e6).round() / 1e6;

  double get lineLength => cumulative.isEmpty ? 0 : cumulative.last;
}
