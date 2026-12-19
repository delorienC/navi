import 'package:latlong2/latlong.dart';

/// Fortbewegungsart für die Routenberechnung.
enum TravelMode { car, bike, foot }

extension TravelModeX on TravelMode {
  String get label => switch (this) {
        TravelMode.car => 'Auto',
        TravelMode.bike => 'Fahrrad',
        TravelMode.foot => 'Zu Fuß',
      };
}

/// Ein gefundener oder gewählter Ort.
class Place {
  final String name;
  final String subtitle;
  final LatLng location;

  const Place({required this.name, required this.subtitle, required this.location});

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

  const Maneuver({required this.type, this.modifier, this.exit, required this.location});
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

  RouteResult({
    required this.points,
    required this.steps,
    required this.distance,
    required this.duration,
    required this.mode,
    required this.cumulative,
  });

  double get lineLength => cumulative.isEmpty ? 0 : cumulative.last;
}
