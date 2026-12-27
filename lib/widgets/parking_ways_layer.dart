import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/parking_permit.dart';
import '../logic/parking_ways.dart';
import '../services/parking.dart';
import '../texts.dart';
import '../texts_parking.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'parking_list.dart';

/// The grey ways to the places to park, under the blue route.
/// The one [driven] lies on it, as wide as it: the car follows that one.
List<Polyline> parkingLines(ParkingWays w, bool dark, {bool driven = false}) => [
  for (final way in w.ways)
    if ((way == w.followed) == driven)
      Polyline(
        points: way.route.points,
        strokeWidth: driven ? 8 : 6,
        color: dark ? const Color(0xFFD6D9DE) : const Color(0xFFC4C9CF),
        borderStrokeWidth: 2,
        borderColor: dark ? const Color(0xFF0E1013) : const Color(0xFF3C4043),
      ),
];

/// A small dot at the end of every grey way, so that the map stays free; the
/// full sign only for the way driven and the one asked about. A tap says
/// more about the place.
class ParkingSignsLayer extends StatelessWidget {
  final NaviController controller;
  final bool dark;
  const ParkingSignsLayer({super.key, required this.controller, this.dark = false});

  static const _touch = 48.0, _size = 32.0;

  /// Two closer together (dp) could not be told apart by a finger: the way
  /// driven stays, then what is open to all, then the shorter walk.
  static const _apart = 48.0;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context), parking = controller.parkWays;
    final shown = <ParkingWay>[], spots = <Offset>[];
    int rank(ParkingWay w) => w == parking.followed
        ? 0
        : w == parking.asked
        ? 1
        : ParkingWays.mayPark(w)
        ? 2
        : 3;
    final all = [...parking.ways]..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : a.walk.compareTo(b.walk));
    for (final w in all) {
      final at = camera.latLngToScreenOffset(w.place.at);
      if (spots.any((o) => (o - at).distance < _apart)) continue;
      shown.add(w);
      spots.add(at);
    }
    return MarkerLayer(
      markers: [
        for (final w in shown)
          Marker(
            point: w.place.at,
            rotate: true,
            width: _touch,
            height: _touch,
            child: Semantics(
              button: true,
              label: [ParkingTexts.sign(w.place), ?ParkingDot.says(w.place)].join(', '),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(showParkingWay(context, controller, w)),
                child: Center(child: rank(w) < 2 ? _full(w) : ParkingDot(w.place, dark: dark)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _full(ParkingWay w) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black38)],
    ),
    padding: const EdgeInsets.all(2),
    child: SizedBox.square(
      dimension: _size,
      child: FittedBox(child: ParkingSign(kind: w.place.kind)),
    ),
  );
}

/// A place to park as a dot: blue; white with a green ring where it is free; a
/// dark square with an "A" where one needs a permit one has not got.
class ParkingDot extends StatelessWidget {
  final Parking place;
  final bool dark;
  const ParkingDot(this.place, {super.key, this.dark = false});

  static const size = 18.0;

  static bool _good(Parking p) => switch (ParkingPermit.instance.use(p)) {
    ParkingUse.mine => true,
    ParkingUse.open => ParkingPermit.instance.freeNow(p),
    _ => false,
  };

  /// What it says beside "here one may park".
  static String? says(Parking p) => switch (ParkingPermit.instance.use(p)) {
    ParkingUse.permit || ParkingUse.never => ParkingTexts.permitSign,
    ParkingUse.open when ParkingPermit.instance.freeNow(p) => ParkingTexts.freeSign,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final white = dark ? const Color(0xFFE8EAED) : Colors.white;
    final permit = !_good(place) && ParkingPermit.instance.use(place) == ParkingUse.permit, good = _good(place);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: permit
            ? ink
            : good
            ? white
            : routeBlue,
        border: Border.all(color: good ? navGreen : white, width: good ? 3 : 2),
        shape: permit ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: permit ? BorderRadius.circular(3) : null,
      ),
      child: FittedBox(
        fit: BoxFit.none,
        child: Text(
          permit ? 'A' : 'P',
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w800, color: good ? navGreen : white),
        ),
      ),
    );
  }
}

/// What is known of the place at the end of [w]; "Dorthin" leads there.
Future<void> showParkingWay(BuildContext context, NaviController c, ParkingWay w) async {
  final size = MediaQuery.sizeOf(context), wide = size.width > size.height;
  final messenger = ScaffoldMessenger.maybeOf(context);
  c.parkWays.asked = w;
  final go = await showGeneralDialog<_Answer>(
    context: context,
    barrierDismissible: true,
    barrierLabel: Texts.close,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, _, _) => Align(
      alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
      child: SizedBox(
        width: wide ? math.min(math.max(size.width * 0.45, 320), 440) : size.width,
        child: _WayCard(w, away: c.parkWays.roaming),
      ),
    ),
  );
  if (c.isDisposed) return;
  c.parkWays.asked = null;
  if (go == _Answer.mine) await c.parkWays.claim(w);
  if (go != _Answer.lead || c.isDisposed || !c.navigating) return;
  if (c.parkWays.roaming) return c.parkWays.choose(w);
  c.parkWays.clear();
  final error = await c.plan.parking.leadTo(w.place, driving: true, heading: c.heading);
  if (error != null) messenger?.showSnackBar(SnackBar(content: Text(error)));
}

enum _Answer { lead, mine }

/// Closes by itself, as the list does.
class _WayCard extends StatefulWidget {
  final ParkingWay way;

  /// Without a destination: how far it is to drive, not to walk.
  final bool away;
  const _WayCard(this.way, {required this.away});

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

  /// A zone that could be the driver's own.
  bool get _foreign {
    final rule = widget.way.place.rule;
    return rule != null &&
        rule.permit &&
        rule.zone.isNotEmpty &&
        ParkingPermit.instance.use(widget.way.place) != ParkingUse.mine;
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
        // "Dorthin" is always seen, what is above it scrolls.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ParkingRow(
                            offer: (place: widget.way.place, walk: widget.way.walk),
                            away: widget.away ? widget.way.route.distance : null,
                            onTap: null,
                          ),
                        ),
                        IconButton(
                          tooltip: Texts.close,
                          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    if (_foreign)
                      TextButton(
                        style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48))),
                        onPressed: () => Navigator.pop(context, _Answer.mine),
                        child: const Text(ParkingTexts.myZone, style: TextStyle(fontSize: 16)),
                      ),
                    const SizedBox(height: 4),
                    Text(ParkingTexts.note, style: TextStyle(fontSize: 13, color: context.softTextColor)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: FilledButton(
                style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(56, 56))),
                onPressed: () => Navigator.pop(context, _Answer.lead),
                child: const Text(ParkingTexts.lead, style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
