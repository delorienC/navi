import 'package:latlong2/latlong.dart';

enum SightKind { view, castle, town }

/// A place worth seeing on the way; [along] the route in metres.
typedef SightOnWay = ({SightKind kind, String name, LatLng at, double along});

/// The sun rises or sets while the car is at a viewpoint that looks there.
typedef SunAtView = ({bool rise, DateTime at, SightOnWay view});

/// Kinds of land that make a drive pleasant.
enum NiceLand { forest, vineyards, water }

/// What comes on the way of a scenic route. Estimated from the map: whether
/// trees or clouds hide a view is not known.
class RouteScenes {
  final SunAtView? sun;

  /// In the order of the route.
  final List<SightOnWay> sights;
  final Set<NiceLand> lands;

  /// The whole drive is in the dark: only places with lights count.
  final bool night;
  const RouteScenes({this.sun, this.sights = const [], this.lands = const {}, this.night = false});

  bool get isEmpty => sun == null && sights.isEmpty && lands.isEmpty;
  int count(SightKind kind) => sights.where((s) => s.kind == kind).length;

  /// Up to [max] sights for the map: the sun's first, then those with a name.
  List<SightOnWay> forMap([int max = 5]) {
    final sunAt = sun?.view;
    final rest = [for (final s in sights) if (s.at != sunAt?.at) s];
    return [
      ?sunAt,
      ...rest.where((s) => s.name.isNotEmpty),
      ...rest.where((s) => s.name.isEmpty),
    ].take(max).toList();
  }
}
