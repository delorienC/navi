import 'dart:ui';

import 'land_pack.dart';
import 'map_labels.dart';

/// The colours of the map drawn on the phone.
class MapPalette {
  final Color ground, rail, halo;
  final Map<MapKind, Color> areas;

  /// Of a road: the colour and its edge.
  final Map<MapKind, (Color, Color)> roads;

  /// Of the letters.
  final Color place, suburb, water, street;

  /// From far a road has no edge; its colour takes on this share of it.
  final double farEdge;

  /// The field behind a road number; null: the colour of the road.
  final Color? sign;
  final Color? signLetters;

  const MapPalette({
    required this.ground,
    required this.rail,
    required this.halo,
    required this.areas,
    required this.roads,
    required this.place,
    required this.suburb,
    required this.water,
    required this.street,
    required this.farEdge,
    this.sign,
    this.signLetters,
  });

  Color letters(LabelKind kind) => switch (kind) {
        LabelKind.city || LabelKind.town || LabelKind.village => place,
        LabelKind.suburb => suburb,
        LabelKind.water => water,
        LabelKind.street => street,
        LabelKind.ref => signLetters ?? street,
      };

  /// The colours of the OpenStreetMap picture, so the own map and pictures
  /// from the network can stand side by side; the pale style lies over both.
  static const day = MapPalette(
    ground: Color(0xFFF2EFE9),
    rail: Color(0xFFAAA7A2),
    halo: Color(0xCCFFFFFF),
    areas: {
      MapKind.built: Color(0xFFE0DFDF),
      MapKind.industry: Color(0xFFEBDBE8),
      MapKind.green: Color(0xFFD3ECC6),
      MapKind.forest: Color(0xFFADD19E),
      MapKind.water: Color(0xFFAAD3DF),
    },
    roads: {
      MapKind.service: (Color(0xFFFFFFFF), Color(0xFFC4C0BA)),
      MapKind.street: (Color(0xFFFFFFFF), Color(0xFFB5B1AB)),
      MapKind.tertiary: (Color(0xFFFFFFFF), Color(0xFF8F8F8F)),
      MapKind.secondary: (Color(0xFFF7FABF), Color(0xFF707D05)),
      MapKind.primary: (Color(0xFFFCD6A4), Color(0xFFA06B00)),
      MapKind.trunk: (Color(0xFFF9B29C), Color(0xFFC84E2F)),
      MapKind.motorway: (Color(0xFFE892A2), Color(0xFFDC2A67)),
    },
    place: Color(0xFF222222),
    suburb: Color(0xFF555555),
    water: Color(0xFF4D80B3),
    street: Color(0xFF111111),
    farEdge: 0.35,
  );

  /// For the dark (Susi): the bigger the road, the lighter and warmer; no blue,
  /// which is the route, and no red, which looks like a jam.
  static const _nightEdge = Color(0xFF111316);
  static const night = MapPalette(
    ground: Color(0xFF1B1E22),
    rail: Color(0xFF4A4E55),
    halo: Color(0xCC14161A),
    areas: {
      MapKind.built: Color(0xFF23272C),
      MapKind.industry: Color(0xFF27262B),
      MapKind.green: Color(0xFF1F2A23),
      MapKind.forest: Color(0xFF1B3125),
      MapKind.water: Color(0xFF17364A),
    },
    roads: {
      MapKind.service: (Color(0xFF3D4249), _nightEdge),
      MapKind.street: (Color(0xFF4D535B), _nightEdge),
      MapKind.tertiary: (Color(0xFF636971), _nightEdge),
      MapKind.secondary: (Color(0xFF77766A), _nightEdge),
      MapKind.primary: (Color(0xFF8C7E62), _nightEdge),
      MapKind.trunk: (Color(0xFF998668), _nightEdge),
      MapKind.motorway: (Color(0xFFAA9372), _nightEdge),
    },
    place: Color(0xFFD6D9DE),
    suburb: Color(0xFF9AA0A8),
    water: Color(0xFF7FA9C4),
    street: Color(0xFFC3C7CD),
    farEdge: 0,
    sign: Color(0xFF2E3238),
    signLetters: Color(0xFFE8EAED),
  );
}
