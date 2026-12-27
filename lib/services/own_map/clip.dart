import 'dart:typed_data';

/// Lines reach this far beyond the tile, so their ends and edges are not seen.
const clipMargin = 24.0;

/// The part of the closed line x, y, … near the tile (Sutherland and Hodgman).
List<double> clipArea(Float32List line, double size) {
  List<double> now = line;
  if (_inside(line, size)) return now;
  for (var side = 0; side < 4; side++) {
    if (now.length < 6) return const [];
    final axis = side >> 1, high = side.isOdd, edge = high ? size + clipMargin : -clipMargin;
    final out = <double>[];
    var ax = now[now.length - 2], ay = now[now.length - 1];
    var a = (axis == 0 ? ax : ay) - edge;
    if (high) a = -a;
    for (var i = 0; i < now.length; i += 2) {
      final bx = now[i], by = now[i + 1];
      var b = (axis == 0 ? bx : by) - edge;
      if (high) b = -b;
      if ((a >= 0) != (b >= 0)) {
        final t = a / (a - b);
        out
          ..add(ax + t * (bx - ax))
          ..add(ay + t * (by - ay));
      }
      if (b >= 0) {
        out
          ..add(bx)
          ..add(by);
      }
      (ax, ay, a) = (bx, by, b);
    }
    now = out;
  }
  return now;
}

/// The stretches of the line x, y, … near the tile, whole steps.
List<List<double>> clipLine(Float32List line, double size) {
  if (_inside(line, size)) return [line];
  final out = <List<double>>[];
  List<double>? open;
  const low = -clipMargin;
  final high = size + clipMargin;
  for (var i = 2; i < line.length; i += 2) {
    final ax = line[i - 2], ay = line[i - 1], bx = line[i], by = line[i + 1];
    final away = ax < low && bx < low || ax > high && bx > high || ay < low && by < low || ay > high && by > high;
    if (away) {
      open = null;
      continue;
    }
    if (open == null) out.add(open = [ax, ay]);
    open
      ..add(bx)
      ..add(by);
  }
  return out;
}

bool _inside(Float32List line, double size) {
  for (final v in line) {
    if (v < -clipMargin || v > size + clipMargin) return false;
  }
  return true;
}
