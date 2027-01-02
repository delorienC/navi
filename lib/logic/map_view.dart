import 'dart:math' as math;

import 'dart:convert';

import 'dart:ui' show Brightness;

import '../models.dart';

/// How close the map is while driving, on top of the automatic zoom.
enum MapZoom { near, normal, far }

/// Which way is up on the map while driving.
enum MapOrientation { heading, north }

/// How the map tiles look by day.
enum MapStyle { pale, normal }

/// When the dark map is shown; automatic: from sunset to sunrise.
enum NightMap { automatic, always, never }

/// Whether the app is light or dark: fixed by the driver or by itself.
enum Appearance { light, dark, system }

/// True when the app should be dark, given the choice, the phone's own mode and
/// whether the map is dark: white panels beside a dark map would dazzle.
bool isDarkAppearance(Appearance choice, Brightness system, {bool darkMap = false}) => switch (choice) {
  Appearance.light => false,
  Appearance.dark => true,
  Appearance.system => darkMap || system == Brightness.dark,
};

/// The map view the driver chose; kept on the phone.
class MapViewSettings {
  final MapZoom zoom;
  final MapOrientation orientation;
  final MapStyle style;
  final NightMap night;
  final Appearance appearance;

  /// Show with dots on the map where signs stand.
  final bool signDots;

  /// Show what being too fast would cost (the "fine" lines of the LED display).
  final bool showFine;

  /// Warn before places with many accidents and where the limit falls a lot.
  final bool caution;

  /// Hear through a connected Bluetooth headset or hands-free kit. Off at
  /// first: a car may show a call and silence its music all the time.
  final bool bluetoothMic;

  /// The camera looks for speed limit signs; only a test, off at first.
  final bool cameraTest;

  /// Tell also of signs the camera has read that are known already.
  final bool allSigns;

  /// Put photos of signs where a computer can fetch them.
  final bool training;

  const MapViewSettings({
    this.zoom = MapZoom.normal,
    this.orientation = MapOrientation.heading,
    this.style = MapStyle.pale,
    this.night = NightMap.automatic,
    this.appearance = Appearance.system,
    this.signDots = true,
    this.showFine = true,
    this.caution = true,
    this.bluetoothMic = false,
    this.cameraTest = false,
    this.allSigns = false,
    this.training = false,
  });

  MapViewSettings copyWith({
    MapZoom? zoom,
    MapOrientation? orientation,
    MapStyle? style,
    NightMap? night,
    Appearance? appearance,
    bool? signDots,
    bool? showFine,
    bool? caution,
    bool? bluetoothMic,
    bool? cameraTest,
    bool? allSigns,
    bool? training,
  }) => MapViewSettings(
    zoom: zoom ?? this.zoom,
    orientation: orientation ?? this.orientation,
    style: style ?? this.style,
    night: night ?? this.night,
    appearance: appearance ?? this.appearance,
    signDots: signDots ?? this.signDots,
    showFine: showFine ?? this.showFine,
    caution: caution ?? this.caution,
    bluetoothMic: bluetoothMic ?? this.bluetoothMic,
    cameraTest: cameraTest ?? this.cameraTest,
    allSigns: allSigns ?? this.allSigns,
    training: training ?? this.training,
  );

  String encode() => jsonEncode({
    'zoom': zoom.name,
    'orientation': orientation.name,
    'style': style.name,
    'night': night.name,
    'appearance': appearance.name,
    'signDots': signDots,
    'showFine': showFine,
    'caution': caution,
    'bluetoothMic': bluetoothMic,
    'cameraTest': cameraTest,
    'allSigns': allSigns,
    'training': training,
  });

  /// Reads saved settings; anything unknown falls back to the default.
  static MapViewSettings decode(String? text) {
    Map<String, dynamic> m;
    try {
      m = jsonDecode(text ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      m = const {};
    }
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    return MapViewSettings(
      zoom: pick(MapZoom.values, m['zoom'], MapZoom.normal),
      orientation: pick(MapOrientation.values, m['orientation'], MapOrientation.heading),
      // Night used to be a style; it now comes by itself, over the pale map.
      style: pick(MapStyle.values, m['style'], MapStyle.pale),
      night: pick(NightMap.values, m['night'], NightMap.automatic),
      appearance: pick(Appearance.values, m['appearance'], Appearance.system),
      signDots: m['signDots'] is bool ? m['signDots'] as bool : true,
      showFine: m['showFine'] is bool ? m['showFine'] as bool : true,
      caution: m['caution'] is bool ? m['caution'] as bool : true,
      bluetoothMic: m['bluetoothMic'] == true,
      cameraTest: m['cameraTest'] == true,
      allSigns: m['allSigns'] == true,
      training: m['training'] == true,
    );
  }
}

/// The zoom while navigating: by car the faster, the farther away, smoothly
/// from 17.5 at 30 km/h to 14.5 at 130 km/h; near and far shift it by one.
double navZoom({required TravelMode mode, required double kmh, required MapZoom choice}) {
  final shift = switch (choice) {
    MapZoom.near => 1.0,
    MapZoom.normal => 0.0,
    MapZoom.far => -1.0,
  };
  final base = switch (mode) {
    TravelMode.foot => 18.0,
    TravelMode.bike => 17.5,
    TravelMode.car || TravelMode.motorbike => 17.5 - (kmh.clamp(30, 130) - 30) / 100 * 3,
  };
  return base + shift;
}

/// A little further away while the ways to the places to park are shown; the
/// car stays where it is on the screen.
double parkingZoom(double zoom) => math.min(zoom, math.max(15.5, zoom - 0.7));

/// Moves the zoom towards [target] by at most [step] per position update, so
/// the map does not jump when the speed changes.
double glideZoom({required double current, required double target, double step = 0.15}) {
  final d = target - current;
  if (d.abs() <= step) return target;
  return current + step * d.sign;
}

/// Which way the car drives, for the map: on the route the road's direction,
/// which is steadier than the GPS heading; off the route the GPS heading.
double? driveBearing({double? heading, double? routeBearing, required bool onRoute}) =>
    onRoute && routeBearing != null ? routeBearing : heading;

/// The map rotation in degrees for the chosen orientation.
double mapBearing(MapOrientation o, double? heading) => o == MapOrientation.north ? 0 : (heading ?? 0);

/// The colour filter for the map tiles by day; null for the plain map.
List<double>? mapStyleMatrix(MapStyle style) => switch (style) {
  MapStyle.pale => paleMapMatrix,
  MapStyle.normal => null,
};

/// Greys the map tiles a little and lightens them, so the motorways are no
/// longer red and the route and the reports stand out. Saturation 0.4, then
/// 20 % white. Only the tiles are filtered, lines and symbols lie above.
const paleMapMatrix = <double>[
  0.4221, 0.3433, 0.0346, 0, 51, //
  0.1021, 0.6633, 0.0346, 0, 51, //
  0.1021, 0.3433, 0.3546, 0, 51, //
  0, 0, 0, 1, 0,
];
