import 'dart:ui';

// How far a colour is from this light grey, the ground of the OpenStreetMap
// picture: the ground gets dark, white roads and black letters both get light.
const _grey = Color(0xFFE0E0E0);

/// So many times that distance.
const _gain = 3.0;

/// How much of the colours stays; they are turned round, so that water is
/// blue again and forest green (values by Susi).
const _colour = 0.4;

/// Nothing is brighter than this, so nothing dazzles; the ground is that of
/// the own map at night (1B1E22).
const _brightest = 0.70;
const _ground = [0x1B / 255, 0x1E / 255, 0x22 / 255];

const _light = [0.2126, 0.7152, 0.0722];

final _dark = ImageFilter.compose(
  outer: ColorFilter.matrix([
    for (final g in _ground) ...[
      for (var k = 0; k < 3; k++) g == _ground[k] ? _brightest - g : 0.0,
      0,
      g * 255,
    ],
    0, 0, 0, 1, 0, //
  ]),
  inner: ImageFilter.compose(
    outer: ColorFilter.matrix([
      for (var i = 0; i < 3; i++) ...[
        for (var k = 0; k < 3; k++) _gain * (_light[k] * (1 + _colour) - (i == k ? _colour : 0)),
        0,
        0,
      ],
      0, 0, 0, 1, 0, //
    ]),
    inner: const ColorFilter.mode(_grey, BlendMode.difference),
  ),
);

/// A picture of the map server in the colours of the night. The filter runs
/// once per picture, not on every frame.
Future<Image> nightPicture(Image day) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawImage(day, Offset.zero, Paint()..imageFilter = _dark);
  final picture = recorder.endRecording();
  final image = await picture.toImage(day.width, day.height);
  picture.dispose();
  return image;
}
