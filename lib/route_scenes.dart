import 'package:latlong2/latlong.dart';

/// In the order of the file (tool/build_scenery.py).
enum SightKind { view, castle, town, monument }

/// A place worth seeing on the way; [along] the route in metres.
class SightOnWay {
  final SightKind kind;
  final String name;
  final LatLng at;
  final double along;

  /// It lies on the other bank of the river the road runs beside.
  final bool across;

  /// On which side of the road; null if it is right at it or not known.
  final bool? right;

  /// What one can do there; null if the map does not tell.
  final SightStop? stop;
  const SightOnWay({
    required this.kind,
    required this.name,
    required this.at,
    required this.along,
    this.across = false,
    this.right,
    this.stop,
  });
}

/// Seen while driving by; a car park right at it; park and walk there.
enum SightStop { pass, halt, walk }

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

  /// The drive is by night, but the moon is bright on it: the view counts.
  final bool moonlit;

  /// Most of the way is on country roads outside the towns.
  final bool country;
  const RouteScenes({
    this.country = false,
    this.sun,
    this.sights = const [],
    this.lands = const {},
    this.night = false,
    this.moonlit = false,
  });

  bool get isEmpty => sun == null && sights.isEmpty && lands.isEmpty && !country;
  int count(SightKind kind) => sights.where((s) => s.kind == kind).length;

  /// The sights one can say something about: a name, or how to stop there.
  List<SightOnWay> get toList => [
    for (final s in sights)
      if (s.name.isNotEmpty || s.stop != null) s,
  ];

  /// Up to [max] sights for the map from [from] metres on, spread over the
  /// way: the sun's, and one out of each of [max] equal parts of it. Known
  /// monuments go first, then places with a name.
  List<SightOnWay> forMap({int max = 5, double from = 0}) {
    final sunAt = sun?.view;
    final rest = [
      for (final s in sights)
        if (s.at != sunAt?.at && s.along >= from) s,
    ];
    final out = [if (sunAt != null && sunAt.along >= from) sunAt];
    if (rest.isEmpty) return out;
    int rank(SightOnWay s) => s.name.isEmpty ? 2 : (s.kind == SightKind.monument ? 0 : 1);
    final part = (rest.last.along - rest.first.along) / max + 1;
    final parts = [for (var i = 0; i < max; i++) <SightOnWay>[]];
    for (final s in rest) {
      parts[(s.along - rest.first.along) ~/ part].add(s);
    }
    for (final p in parts) {
      p.sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : a.along.compareTo(b.along));
    }
    // The best of every part, then the second best, until there are enough.
    for (var i = 0; out.length < max && parts.any((p) => p.length > i); i++) {
      out.addAll(
        [
          for (final p in parts)
            if (p.length > i) p[i],
        ].take(max - out.length),
      );
    }
    return out;
  }
}
