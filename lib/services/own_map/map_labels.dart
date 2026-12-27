import 'dart:math' as math;
import 'dart:typed_data';

import 'land_pack.dart';
import 'scene_maker.dart';

/// How a label looks.
enum LabelKind { city, town, village, suburb, street, water, ref }

/// A name on the map: its middle, the angle it runs in, the size of its letters.
class MapLabel {
  final LabelKind kind;
  final String text;
  final double x, y, angle, font;

  /// The more, the more important.
  final double rank;

  /// The road of a number, for its colour.
  final MapKind? road;
  const MapLabel(this.kind, this.text, this.x, this.y, this.font, this.rank, {this.angle = 0, this.road});

  /// Estimated: only the phone's screen can measure letters.
  double get width => text.length * font * 0.56 + (kind == LabelKind.ref ? 8 : 0);
}

MapLabel? placeLabel(PlaceKind kind, String name, double x, double y, int zoom) => switch (kind) {
  PlaceKind.city => MapLabel(LabelKind.city, name, x, y, zoom < 8 ? 12 : (zoom < 11 ? 15 : 18), 100),
  PlaceKind.town when zoom >= 9 => MapLabel(LabelKind.town, name, x, y, zoom < 12 ? 11 : 15, 80),
  PlaceKind.village when zoom >= 12 => MapLabel(LabelKind.village, name, x, y, zoom < 14 ? 11 : 13, 60),
  PlaceKind.suburb when zoom >= 12 && zoom < 17 => MapLabel(LabelKind.suburb, name, x, y, zoom < 14 ? 10 : 12, 50),
  PlaceKind.hamlet when zoom >= 14 => MapLabel(LabelKind.suburb, name, x, y, 11, 40),
  _ => null,
};

/// The number of a road, in the middle of [line].
MapLabel? refLabel(MapKind kind, String ref, Float32List line, int zoom) {
  final least = switch (kind) {
    MapKind.motorway => 8,
    MapKind.trunk => 10,
    MapKind.primary => 11,
    _ => 13,
  };
  if (zoom < least || line.length < 4 || _length(line) < 40) return null;
  final i = line.length ~/ 4 * 2;
  // "A 3;E 35": the German number is enough.
  final text = ref.split(';').first.trim();
  return MapLabel(
    LabelKind.ref,
    text,
    (line[i - 2] + line[i]) / 2,
    (line[i - 1] + line[i + 1]) / 2,
    11,
    70 + kind.index.toDouble(),
    road: kind,
  );
}

/// A name along the longest straight piece of [line]; null if it is too short.
MapLabel? lineLabel(MapKind kind, String name, Float32List line, int zoom) {
  final least = kind.index >= MapKind.tertiary.index ? 14 : 15;
  if (zoom < (kind.isRoad ? least : 13)) return null;
  final font = zoom >= 17 ? 13.0 : 11.0, room = name.length * font * 0.56 + 6;
  var best = 0.0, at = -1, to = -1;
  for (var i = 0; i + 3 < line.length;) {
    var k = i + 2;
    final angle = math.atan2(line[k + 1] - line[i + 1], line[k] - line[i]);
    while (k + 3 < line.length) {
      final next = math.atan2(line[k + 3] - line[k + 1], line[k + 2] - line[k]);
      final off = ((next - angle + 3 * math.pi) % (2 * math.pi) - math.pi).abs();
      if (off > 0.2) break;
      k += 2;
    }
    final length = math.sqrt(math.pow(line[k] - line[i], 2) + math.pow(line[k + 1] - line[i + 1], 2));
    if (length > best) (best, at, to) = (length, i, k);
    i = k;
  }
  if (best < room) return null;
  var angle = math.atan2(line[to + 1] - line[at + 1], line[to] - line[at]);
  if (angle > math.pi / 2) angle -= math.pi;
  if (angle < -math.pi / 2) angle += math.pi;
  return MapLabel(
    kind.isRoad ? LabelKind.street : LabelKind.water,
    name,
    (line[at] + line[to]) / 2,
    (line[at + 1] + line[to + 1]) / 2,
    font,
    10 + kind.index + math.min(best, 900) / 1000,
    angle: angle,
  );
}

double _length(Float32List line) {
  var sum = 0.0;
  for (var i = 2; i < line.length; i += 2) {
    final dx = line[i] - line[i - 2], dy = line[i + 1] - line[i - 1];
    sum += math.sqrt(dx * dx + dy * dy);
  }
  return sum;
}

/// The labels to draw on the tile. One gives way to every more important one
/// it would touch, drawn or not: so two tiles that share a label agree on it.
List<MapLabel> chooseLabels(List<MapLabel> all) {
  bool before(MapLabel a, MapLabel b) {
    if (a.rank != b.rank) return a.rank > b.rank;
    final names = a.text.compareTo(b.text);
    if (names != 0) return names < 0;
    // From left to right, whichever tile asks.
    return (a.x - b.x).abs() > 0.5 ? a.x < b.x : a.y < b.y;
  }

  bool near(MapLabel a, MapLabel b) {
    final dx = (a.x - b.x).abs(), dy = (a.y - b.y).abs();
    if (a.text == b.text && a.kind == b.kind) {
      return math.max(dx, dy) < (a.kind == LabelKind.ref ? 160 : 220);
    }
    (double, double) half(MapLabel l) {
      final c = math.cos(l.angle).abs(), s = math.sin(l.angle).abs(), w = l.width / 2, h = l.font * 0.8;
      return (w * c + h * s, w * s + h * c);
    }

    final (aw, ah) = half(a);
    final (bw, bh) = half(b);
    return dx < aw + bw + 3 && dy < ah + bh + 3;
  }

  final out = <MapLabel>[];
  for (final l in all) {
    final reach = l.width / 2 + l.font;
    if (l.x < -reach || l.x > MapScene.size + reach || l.y < -reach || l.y > MapScene.size + reach) continue;
    if (all.any((o) => !identical(o, l) && near(l, o) && before(o, l))) continue;
    if (out.any((o) => o.text == l.text && (o.x - l.x).abs() < 1 && (o.y - l.y).abs() < 1)) continue; // from two files
    out.add(l);
  }
  return out;
}
