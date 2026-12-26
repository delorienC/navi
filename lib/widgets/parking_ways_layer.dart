import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/arrow_anchor.dart';
import '../logic/navi_controller.dart';
import '../logic/parking_ways.dart';
import '../texts.dart';
import '../texts_parking.dart';
import 'app_theme.dart';
import 'parking_list.dart';

/// The grey ways to the places to park, under the blue route (colours: Susi).
/// The one [driven] lies on it, as wide as it: the car follows that one.
List<Polyline> parkingLines(ParkingWays w, bool dark, {bool driven = false}) => [
      for (final way in w.ways)
        if ((way == w.followed) == driven) Polyline(
          points: way.route.points,
          strokeWidth: driven ? 8 : 6,
          color: dark ? const Color(0xFFD6D9DE) : const Color(0xFFC4C9CF),
          borderStrokeWidth: 2,
          borderColor: dark ? const Color(0xFF0E1013) : const Color(0xFF3C4043),
        ),
    ];

/// The sign at the end of every grey way; a tap says more about the place.
class ParkingSignsLayer extends StatelessWidget {
  final NaviController controller;
  const ParkingSignsLayer({super.key, required this.controller});

  static const _touch = 48.0, _size = 32.0;

  /// Two signs closer together (dp) would cover each other: the one with the
  /// shorter walk stays, and always that of the way driven.
  static const _apart = 36.0;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context), parking = controller.parkWays;
    final shown = <ParkingWay>[], spots = <Offset>[];
    final all = [...parking.ways]..sort((a, b) => a == parking.followed
        ? -1
        : b == parking.followed
            ? 1
            : a.walk.compareTo(b.walk));
    for (final w in all) {
      final at = camera.latLngToScreenOffset(w.place.at);
      if (spots.any((o) => (o - at).distance < _apart)) continue;
      shown.add(w);
      spots.add(at);
    }
    return MarkerLayer(markers: [
      for (final w in shown)
        Marker(
          point: w.place.at,
          rotate: true,
          width: _touch,
          height: _touch,
          child: Semantics(
            button: true,
            label: ParkingTexts.sign(w.place),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(showParkingWay(context, controller, w)),
              child: Center(
                child: Container(
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black38)]),
                  padding: const EdgeInsets.all(2),
                  child: SizedBox.square(dimension: _size, child: FittedBox(child: ParkingSign(kind: w.place.kind))),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// What is known of the place at the end of [w]; "Dorthin" leads there.
Future<void> showParkingWay(BuildContext context, NaviController c, ParkingWay w) async {
  final size = MediaQuery.sizeOf(context), wide = size.width > size.height;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final go = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: Texts.close,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, _, _) => Align(
      alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
      child: SizedBox(width: wide ? math.min(math.max(size.width * 0.45, 320), 440) : size.width, child: _WayCard(w)),
    ),
  );
  if (go != true || c.isDisposed || !c.navigating) return;
  c.parkWays.clear();
  final error = await c.plan.parking.leadTo(w.place, driving: true, heading: c.heading);
  if (error != null) messenger?.showSnackBar(SnackBar(content: Text(error)));
}

/// Closes by itself, as the list does.
class _WayCard extends StatefulWidget {
  final ParkingWay way;
  const _WayCard(this.way);

  @override
  State<_WayCard> createState() => _WayCardState();
}

class _WayCardState extends State<_WayCard> {
  late final _timer = Timer(ParkingList.staysFor, () => mounted ? Navigator.pop(context) : null);

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
        elevation: 12,
        color: context.panelColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: ParkingRow(offer: (place: widget.way.place, walk: widget.way.walk), onTap: null)),
                  IconButton(
                      tooltip: Texts.close,
                      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
                const SizedBox(height: 4),
                FilledButton(
                  style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(56, 56))),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text(ParkingTexts.lead, style: TextStyle(fontSize: 18)),
                ),
                const SizedBox(height: 8),
                Text(ParkingTexts.note, style: TextStyle(fontSize: 13, color: context.softTextColor)),
              ]),
            ),
          ),
        ),
      );
}

bool seesPlaces(MapCamera camera, List<LatLng> places) => places.every(camera.visibleBounds.contains);

/// All [places] with their signs in the part of the map that is left free:
/// under [top], in portrait above the speedometer, left of the buttons.
CameraFit fitOfPlaces(BuildContext context, List<LatLng> places, double top, double panel) {
  final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
  final wide = size.width > size.height;
  final below = driveBottomInset(width: size.width, panelHeight: panel);
  return CameraFit.coordinates(
    coordinates: places,
    maxZoom: 17,
    padding: wide
        ? EdgeInsets.fromLTRB(100, pad.top + 40, 100 + pad.right, 60 + pad.bottom)
        : EdgeInsets.fromLTRB(40, math.min(top + 30, size.height * 0.4), 80, math.min(below + 30, size.height * 0.45)),
  );
}
