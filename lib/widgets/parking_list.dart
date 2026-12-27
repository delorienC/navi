import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/parking_finder.dart';
import '../logic/parking_permit.dart';
import '../services/parking.dart';
import '../texts.dart';
import '../texts_parking.dart';
import 'app_theme.dart';
import 'palette.dart';

/// Opens the car parks at the destination: over the map, which stays seen and
/// shows their numbers.
Future<void> showParking(BuildContext context, NaviController c) async {
  final size = MediaQuery.sizeOf(context), wide = size.width > size.height;
  final large = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
  final messenger = ScaffoldMessenger.maybeOf(context), finder = c.plan.parking;
  c.session.waitLonger();
  unawaited(finder.show(count: wide || large ? 2 : 3));
  final chosen = await showGeneralDialog<Parking>(
    context: context,
    barrierDismissible: true,
    barrierLabel: Texts.close,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, _, _) => Align(
      alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
      child: SizedBox(
        width: wide ? math.min(math.max(size.width * 0.45, 320), 440) : size.width,
        child: ParkingList(finder: finder, count: wide || large ? 2 : 3),
      ),
    ),
  );
  finder.close();
  if (chosen == null || c.isDisposed) return;
  final error = await finder.leadTo(chosen, driving: c.navigating, heading: c.heading);
  if (error != null) messenger?.showSnackBar(SnackBar(content: Text(error)));
}

/// The car parks to choose from; one tap leads there. Closes by itself.
class ParkingList extends StatefulWidget {
  final ParkingFinder finder;
  final int count;
  const ParkingList({super.key, required this.finder, required this.count});

  static const staysFor = Duration(seconds: 15);

  @override
  State<ParkingList> createState() => _ParkingListState();
}

class _ParkingListState extends State<ParkingList> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    _timer?.cancel();
    _timer = Timer(ParkingList.staysFor, () {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.finder, screen = MediaQuery.sizeOf(context), large = _large(context);
    return Listener(
      onPointerDown: (_) => _wait(),
      child: Material(
        elevation: 12,
        color: context.panelColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(200, screen.height * (screen.width > screen.height ? 0.9 : 0.6)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: ListenableBuilder(
                listenable: f,
                builder: (context, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(ParkingTexts.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        ),
                        IconButton(
                          tooltip: Texts.close,
                          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    SegmentedButton<bool>(
                      segments: [
                        for (final (bike, icon, name) in const [
                          (false, Icons.directions_car, ParkingTexts.car),
                          (true, Icons.two_wheeler, ParkingTexts.motorbike),
                        ])
                          ButtonSegment(
                            value: bike,
                            icon: large ? null : Icon(icon),
                            label: large ? Icon(icon, semanticLabel: name) : Text(name, maxLines: 1),
                          ),
                      ],
                      selected: {f.motorbike},
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
                        visualDensity: VisualDensity.standard,
                      ),
                      onSelectionChanged: (s) => f.choose(motorbike: s.first, count: widget.count),
                    ),
                    const SizedBox(height: 4),
                    if (f.searching)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (f.offers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(ParkingTexts.none, style: TextStyle(fontSize: 16)),
                      )
                    else ...[
                      for (final (i, o) in f.offers.indexed)
                        ParkingRow(number: i + 1, offer: o, onTap: () => Navigator.pop(context, o.place)),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(ParkingTexts.note, style: TextStyle(fontSize: 13, color: context.softTextColor)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Big letters: the lines break, so symbols stand beside the first one.
bool _large(BuildContext context) => MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.5;

class ParkingRow extends StatelessWidget {
  /// As on the map; none where there is only this one.
  final int? number;
  final ParkingOffer offer;
  final VoidCallback? onTap;

  /// How far to drive, where one is on the way to no place (see [ParkingTexts.under]).
  final double? away;
  const ParkingRow({super.key, this.number, required this.offer, required this.onTap, this.away});

  @override
  Widget build(BuildContext context) {
    final p = offer.place, permit = ParkingPermit.instance, free = permit.freeNow(p);
    return Semantics(
      button: onTap != null,
      excludeSemantics: true,
      onTap: onTap,
      label: ParkingTexts.semantics(number, p, offer.walk, away: away),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: _large(context) ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                if (number case final n?) ...[ParkingNumber(n), const SizedBox(width: 8)],
                ParkingSign(kind: p.kind),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ParkingTexts.name(p),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        ParkingTexts.under(p, offer.walk, away: away),
                        style: TextStyle(fontSize: 14, color: context.softTextColor),
                      ),
                      Text(
                        ParkingTexts.price(p),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: free ? FontWeight.w600 : FontWeight.w400,
                          color: free ? context.etaColor : context.textColor,
                        ),
                      ),
                      for (final line in ParkingTexts.rule(p, permit.use(p)))
                        Text(line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The blue sign of a car park: a "P", a building, a building with an arrow
/// down for underground, a motorbike; white with a blue "P" beside the road.
class ParkingSign extends StatelessWidget {
  final ParkingKind kind;
  const ParkingSign({super.key, required this.kind});

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: kind == ParkingKind.street ? Colors.white : routeBlue,
      border: kind == ParkingKind.street ? Border.all(color: routeBlue, width: 2) : null,
      borderRadius: BorderRadius.circular(6),
    ),
    child: switch (kind) {
      ParkingKind.street => const Icon(Icons.local_parking, color: routeBlue, size: 28),
      ParkingKind.open => const Icon(Icons.local_parking, color: Colors.white, size: 28),
      ParkingKind.multiStorey => const Icon(Icons.garage, color: Colors.white, size: 28),
      ParkingKind.motorbike => const Icon(Icons.two_wheeler, color: Colors.white, size: 28),
      ParkingKind.underground => const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.garage, color: Colors.white, size: 23),
          Icon(Icons.arrow_downward, color: Colors.white, size: 15),
        ],
      ),
    },
  );
}

/// The number of a car park, in the list and on the map.
class ParkingNumber extends StatelessWidget {
  final int number;
  const ParkingNumber(this.number, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: routeBlue, width: 2.5),
    ),
    child: Text(
      '$number',
      textScaler: TextScaler.noScaling,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink),
    ),
  );
}

/// The car parks of the open list on the map.
class ParkingLayer extends StatelessWidget {
  final ParkingFinder finder;
  const ParkingLayer({super.key, required this.finder});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: finder,
    builder: (_, _) => MarkerLayer(
      markers: [
        for (final (i, o) in finder.offers.indexed)
          Marker(
            point: o.place.at,
            rotate: true,
            width: 28,
            height: 28,
            child: IgnorePointer(child: ParkingNumber(i + 1)),
          ),
      ],
    ),
  );
}

/// The button "P" close to the destination: shows the grey ways to the places
/// to park, and takes them away.
class ParkButton extends StatelessWidget {
  final NaviController controller;
  const ParkButton({super.key, required this.controller});

  static const size = 56.0;

  static bool shown(NaviController c) {
    if (c.parkWays.on) return true;
    final n = c.nav;
    if (n == null) return c.dest == null && c.parkWays.offered;
    return offersParking(mode: c.engine!.route.mode, remaining: n.remainingDistance, speed: c.speed);
  }

  Future<void> _toggle(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final error = await controller.parkWays.toggle();
    if (error != null) messenger?.showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    final ways = controller.parkWays, on = ways.on;
    return Semantics(
      button: true,
      toggled: on,
      label: ways.roaming || !controller.navigating
          ? (on ? ParkingTexts.lookNoMore : ParkingTexts.look)
          : on
          ? ParkingTexts.hide
          : ParkingTexts.show,
      excludeSemantics: true,
      onTap: () => _toggle(context),
      child: Material(
        elevation: 4,
        color: on ? Colors.white : routeBlue,
        shape: CircleBorder(
          side: on ? const BorderSide(color: routeBlue, width: 3) : const BorderSide(color: Colors.white, width: 2),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _toggle(context),
          child: SizedBox.square(
            dimension: size,
            child: on && ways.searching && ways.ways.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: CircularProgressIndicator(color: routeBlue, strokeWidth: 3),
                  )
                : Icon(Icons.local_parking, color: on ? routeBlue : Colors.white, size: 32),
          ),
        ),
      ),
    );
  }
}
