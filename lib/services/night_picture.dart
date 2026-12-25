import 'dart:ui';

import 'own_map/map_palette.dart';

const _r = 0.2126, _g = 0.7152, _b = 0.0722;

/// How bright a point is at night: [r], [g] and [b] of the day picture and
/// [plus], less than nothing counts as nothing.
ColorFilter _light(double r, double g, double b, double plus) => ColorFilter.matrix([
      for (var i = 0; i < 3; i++) ...[r, g, b, 0, plus * 255],
      0, 0, 0, 1, 0, //
    ]);

/// Added up they give the brightness of the night. A picture that is only
/// inverted has roads darker than the ground, and brown water.
final _lights = [
  // Streets: white, a little more than the light yellow of schools.
  _light(4.5, 0, 3, -7.1),
  // Bigger roads: yellow to red.
  _light(1.6, 0, -1.6, -0.2),
  // Letters, rails and edges: what is dark by day.
  _light(-1.3 * _r, -1.3 * _g, -1.3 * _b, 0.8),
  // Water, forest and houses: just above the ground.
  _light(-0.21 * _r, -0.21 * _g, -0.21 * _b, 0.2),
];

/// Nothing gets brighter than this: it must not dazzle (Susi).
const _brightest = Color(0xFFB8B8B8);

/// The colours themselves stay as by day, so water is blue and forest green.
const _colour = 0.4;
final _paler = ColorFilter.matrix([
  for (var i = 0; i < 3; i++) ...[
    for (final (k, l) in const [_r, _g, _b].indexed) l * (1 - _colour) + (i == k ? _colour : 0),
    0,
    0,
  ],
  0, 0, 0, 1, 0, //
]);

/// A picture of the map server in the colours of the night. This runs once
/// per picture, not on every frame.
Future<Image> nightPicture(Image day) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(MapPalette.night.ground, BlendMode.src);
  for (final light in _lights) {
    canvas.drawImage(day, Offset.zero, Paint()..colorFilter = light..blendMode = BlendMode.plus);
  }
  canvas
    ..drawColor(_brightest, BlendMode.darken)
    ..drawImage(day, Offset.zero, Paint()..colorFilter = _paler..blendMode = BlendMode.color);
  final picture = recorder.endRecording();
  final image = await picture.toImage(day.width, day.height);
  picture.dispose();
  return image;
}
