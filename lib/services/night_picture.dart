import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Nothing gets brighter than this: it must not dazzle.
const _brightest = 0.72;

/// How much of the colours stays; the hues are those of the day, so water is
/// blue and forest green.
const _colour = 0.4;

/// Turns the points of a picture of the map server (red, green, blue, alpha)
/// into those of the night. A picture that is only inverted would have roads
/// darker than the ground and brown water; so the brightness is made anew.
void nightPixels(Uint8List points) {
  double above(double v) => v > 0 ? v : 0;
  int byte(double v) => (v * 255).round().clamp(0, 255);
  for (var i = 0; i < points.length; i += 4) {
    final r = points[i] / 255, g = points[i + 1] / 255, b = points[i + 2] / 255;
    final light = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    // How dark by day; grey letters and the soft edges of letters count too, or
    // they would fall apart.
    final ink = above(1 - light / 0.9);
    final night = math.min(
      _brightest,
      0.115 // the ground
          // Streets: white, a little more than the light yellow of schools.
          +
          above(2.6 * r + 1.75 * b - 4.11)
          // Bigger roads: yellow to red.
          +
          above(1.4 * (r - b) - 0.12)
          // Letters, rails and edges; a little also water, forest and houses.
          +
          ink * (0.3 + 0.35 * ink),
    );
    // The hue on that brightness, paler where it would leave the range.
    var stays = _colour;
    for (final c in [r, g, b]) {
      final away = c - light;
      if (away < 0) stays = math.min(stays, night / -away);
      if (away > 0) stays = math.min(stays, (1 - night) / away);
    }
    points[i] = byte(night + stays * (r - light));
    points[i + 1] = byte(night + stays * (g - light));
    points[i + 2] = byte(night + stays * (b - light));
  }
}

/// A picture of the map server in the colours of the night. Reckoned once per
/// picture, away from the screen's thread; not by the graphics chip, which
/// mixes colours differently from phone to phone.
Future<ui.Image> nightPicture(ui.Image day) async {
  final width = day.width, height = day.height;
  final points = (await day.toByteData())!.buffer.asUint8List();
  final dark = await _reckon(points);
  final buffer = await ui.ImmutableBuffer.fromUint8List(dark);
  final picture = ui.ImageDescriptor.raw(buffer, width: width, height: height, pixelFormat: ui.PixelFormat.rgba8888);
  final codec = await picture.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  picture.dispose();
  buffer.dispose();
  return image;
}

// Its own function, so the isolate is handed the points and nothing else.
Future<Uint8List> _reckon(Uint8List points) => Isolate.run(() {
  nightPixels(points);
  return points;
});
