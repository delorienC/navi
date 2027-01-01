import 'dart:math';

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/trip_item.dart';
import '../logic/trip_way.dart';
import 'palette.dart';

/// About 48 dp at the zoom of the check page.
const _apart = 37.0;

/// The way driven past [item] as layers of a map: a blue line with arrowheads.
List<Widget> wayLayers(TripItem item) {
  final way = drivenWay(item);
  if (way.isEmpty) return const [];
  return [
    PolylineLayer(
      key: const ValueKey('driven-way'),
      polylines: [
        Polyline(points: way, color: routeBlue, strokeWidth: 6, borderColor: Colors.white, borderStrokeWidth: 2),
      ],
    ),
    MarkerLayer(
      markers: [
        for (final a in wayArrows(way, _apart))
          Marker(
            point: a.at,
            width: a.tip ? 28 : 18,
            height: a.tip ? 28 : 18,
            child: Transform.rotate(
              angle: a.bearing * pi / 180,
              child: CustomPaint(key: ValueKey(a.tip ? 'way-tip' : 'way-arrow'), painter: const _Head()),
            ),
          ),
      ],
    ),
  ];
}

/// An arrowhead pointing up, white with a blue edge to be seen on every map.
class _Head extends CustomPainter {
  const _Head();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final head = Path()
      ..moveTo(w / 2, h * .08)
      ..lineTo(w * .9, h * .9)
      ..lineTo(w / 2, h * .68)
      ..lineTo(w * .1, h * .9)
      ..close();
    canvas
      ..drawPath(
        head,
        Paint()
          ..color = routeBlue
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 4,
      )
      ..drawPath(head, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Head old) => false;
}
