import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'land_pack.dart';
import 'map_labels.dart';
import 'map_palette.dart';
import 'scene_maker.dart';

/// How wide a line is at [zoom], in points.
double lineWidth(MapKind kind, int zoom) {
  // At zoom 13, and by how much a zoom level more widens it.
  final (at, by) = switch (kind) {
    MapKind.motorway => (4.6, 1.42),
    MapKind.trunk => (4.2, 1.42),
    MapKind.primary => (3.6, 1.45),
    MapKind.secondary => (3.2, 1.46),
    MapKind.tertiary => (2.6, 1.5),
    MapKind.street => (1.5, 1.62),
    MapKind.service => (0.9, 1.6),
    MapKind.river => (2.4, 1.5),
    MapKind.stream => (0.8, 1.3),
    _ => (1.0, 1.2),
  };
  return math.max(0.6, at * math.pow(by, zoom - 13));
}

/// Draws [scene] in the [colours], [pixels] wide and high.
Future<ui.Image> paintScene(MapScene scene, int pixels, {MapPalette colours = MapPalette.day}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(pixels / MapScene.size)
    ..clipRect(const Rect.fromLTWH(0, 0, MapScene.size, MapScene.size))
    ..drawColor(colours.ground, BlendMode.src);
  final z = scene.zoom;
  final lines = <(MapKind, Path)>[];
  for (final s in scene.shapes) {
    final path = _path(s);
    if (s.kind.isArea) {
      // By direction: a border tile is in the files of both states, and what
      // is there twice must not cancel itself out.
      canvas.drawPath(path..fillType = PathFillType.nonZero, Paint()..color = colours.areas[s.kind]!);
    } else {
      lines.add((s.kind, path));
    }
  }
  Paint pen(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = color;
  for (final (kind, path) in lines) {
    if (kind == MapKind.stream || kind == MapKind.river) {
      canvas.drawPath(path, pen(colours.areas[MapKind.water]!, lineWidth(kind, z)));
    } else if (kind == MapKind.rail && z >= 10) {
      canvas.drawPath(path, pen(colours.rail, z >= 14 ? 1.5 : 1));
    }
  }
  // All edges first: where roads meet no edge runs across.
  for (final (kind, path) in lines) {
    if (colours.roads[kind] case (_, final edge)? when z >= 11) {
      canvas.drawPath(path, pen(edge, lineWidth(kind, z) + (z >= 15 ? 1.6 : 1))..strokeCap = StrokeCap.butt);
    }
  }
  for (final (kind, path) in lines) {
    if (colours.roads[kind] case (final fill, final edge)?) {
      canvas.drawPath(path, pen(z >= 11 ? fill : Color.lerp(fill, edge, colours.farEdge)!, lineWidth(kind, z)));
    }
  }
  for (final l in scene.labels) {
    _label(canvas, l, colours);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(pixels, pixels);
  picture.dispose();
  return image;
}

Path _path(SceneShape s) {
  final path = Path();
  for (var i = 0; i < s.starts.length; i++) {
    final from = s.starts[i], to = i + 1 < s.starts.length ? s.starts[i + 1] : s.points.length;
    path.moveTo(s.points[from], s.points[from + 1]);
    for (var k = from + 2; k < to; k += 2) {
      path.lineTo(s.points[k], s.points[k + 1]);
    }
    if (s.kind.isArea) path.close();
  }
  return path;
}

void _label(Canvas canvas, MapLabel l, MapPalette colours) {
  final weight = l.kind == LabelKind.city || l.kind == LabelKind.town ? FontWeight.w600 : FontWeight.w500;
  TextPainter text(Paint paint) => TextPainter(
    text: TextSpan(
      text: l.text,
      style: TextStyle(fontFamily: 'Roboto', fontSize: l.font, fontWeight: weight, foreground: paint, height: 1.1),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final letters = text(Paint()..color = colours.letters(l.kind));
  final at = Offset(-letters.width / 2, -letters.height / 2);
  canvas
    ..save()
    ..translate(l.x, l.y)
    ..rotate(l.angle);
  if (l.kind == LabelKind.ref) {
    final (fill, edge) = colours.roads[l.road]!;
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: letters.width + 6, height: letters.height + 3),
      const Radius.circular(3),
    );
    canvas
      ..drawRRect(box, Paint()..color = colours.sign ?? fill)
      ..drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = colours.sign == null ? edge : fill,
      );
  } else {
    final halo = text(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = colours.halo,
    );
    halo.paint(canvas, at);
    halo.dispose();
  }
  letters.paint(canvas, at);
  canvas.restore();
  letters.dispose();
}
