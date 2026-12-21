import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/format.dart';
import '../services/instructions.dart';
import '../services/navigation_engine.dart';
import '../texts.dart';
import 'maneuver_icon.dart';
import 'palette.dart';

/// Green banner with the next manoeuvre, or the reason why there is none.
class ManeuverBanner extends StatelessWidget {
  final NavState? nav;
  final TravelMode mode;
  final bool rerouting;
  final bool gpsLost;

  /// A new route could not be fetched; the old one stays.
  final bool offline;
  final String destinationName;

  const ManeuverBanner({
    super.key,
    required this.nav,
    required this.mode,
    required this.rerouting,
    required this.gpsLost,
    this.offline = false,
    required this.destinationName,
  });

  @override
  Widget build(BuildContext context) {
    final nav = this.nav;
    if (nav == null) {
      return _bannerShell(
        child: const Row(children: [
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white)),
          SizedBox(width: 16),
          Text('Warte auf GPS …', style: TextStyle(color: Colors.white, fontSize: 20)),
        ]),
      );
    }
    if (nav.arrived) {
      return _bannerShell(
        child: Row(children: [
          const Icon(Icons.flag, color: Colors.white, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Text('Ziel erreicht\n$destinationName\n${Texts.arrivedAutoEndHint}',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
    }
    if (rerouting || (nav.offRoute && !offline)) {
      return _bannerShell(
        color: const Color(0xFF5F6368),
        child: const Row(children: [
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white)),
          SizedBox(width: 16),
          Text('Route wird neu berechnet …', style: TextStyle(color: Colors.white, fontSize: 18)),
        ]),
      );
    }
    final step = nav.nextStep;
    final after = nav.stepAfter;
    return Opacity(
      opacity: gpsLost ? 0.6 : 1,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bannerShell(
          child: Row(
            children: [
              Column(
                children: [
                  Icon(step == null ? Icons.straight : maneuverIcon(step.maneuver),
                      color: Colors.white, size: 48),
                  Text(formatDistance(nav.distanceToNext),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  nextInstruction(step, mode: mode),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (after != null && step != null && (after.alongRoute - step.alongRoute) < 300)
          Container(
            margin: const EdgeInsets.only(top: 2, left: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF0A6B38),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Dann ', style: TextStyle(color: Colors.white, fontSize: 15)),
              Icon(maneuverIcon(after.maneuver), color: Colors.white, size: 20),
            ]),
          ),
      ],
    ));
  }

  Widget _bannerShell({required Widget child, Color color = navGreen}) {
    return Material(
      elevation: 6,
      color: color,
      borderRadius: BorderRadius.circular(16),
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    );
  }
}

/// Remaining time and distance, arrival, and the button to stop.
class NavigationBottomBar extends StatelessWidget {
  final NavState? nav;
  final RouteResult route;
  final bool simulating;
  final VoidCallback onStop;

  /// In the narrow column beside the map (landscape): stacked, no rounded top.
  final bool column;

  const NavigationBottomBar({
    super.key,
    required this.nav,
    required this.route,
    required this.simulating,
    required this.onStop,
    this.column = false,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final remaining = nav?.remainingDistance ?? route.distance;
    final seconds = nav?.remainingDuration ?? route.duration;
    final eta = DateTime.now().add(Duration(seconds: seconds.round()));
    if (column) return _columnLayout(seconds, remaining, eta, bottomPad);
    return Material(
      elevation: 12,
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 12, 14 + bottomPad),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatDuration(seconds),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w700, color: navGreen)),
                  Text('${formatDistance(remaining)} · Ankunft ${formatClock(eta)}',
                      style: const TextStyle(fontSize: 15, color: Colors.black54)),
                ],
              ),
            ),
            if (simulating)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Chip(label: Text('Simulation')),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: stopButton,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              ),
              onPressed: onStop,
              child: const Text('Beenden', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _columnLayout(double seconds, double remaining, DateTime eta, double bottomPad) {
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 8, 14, 12 + bottomPad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(formatDuration(seconds),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: navGreen)),
          Text('${formatDistance(remaining)} · Ankunft ${formatClock(eta)}',
              style: const TextStyle(fontSize: 15, color: neutralGrey)),
          if (simulating) const Text('Simulation'),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: stopButton, minimumSize: const Size.fromHeight(52)),
            onPressed: onStop,
            child: const Text('Beenden', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
