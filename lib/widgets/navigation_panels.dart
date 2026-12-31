import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/format.dart';
import '../services/instructions.dart';
import '../services/navigation_engine.dart';
import '../services/parking.dart';
import '../texts.dart';
import '../texts_guidance.dart';
import '../texts_offline.dart';
import '../texts_parking.dart';
import '../texts_screen.dart';
import 'app_theme.dart';
import 'landscape_banner.dart';
import 'maneuver_icon.dart';
import 'palette.dart';
import 'yard_banner.dart';

/// Green banner with the next manoeuvre, or the reason why there is none.
class ManeuverBanner extends StatelessWidget {
  final NavState? nav;
  final TravelMode mode;
  final bool rerouting;
  final bool gpsLost;

  /// A new route could not be fetched; the old one stays.
  final bool offline;
  final String destinationName;

  /// The place to park a grey way leads to: the banner is grey as well.
  final ParkingKind? parking;

  /// While searching for one: how far (m) it is to it.
  final double? away;

  /// In the landscape column: the most height the banner may take.
  final double? maxHeight;

  const ManeuverBanner({
    super.key,
    required this.nav,
    required this.mode,
    required this.rerouting,
    required this.gpsLost,
    this.offline = false,
    required this.destinationName,
    this.parking,
    this.away,
    this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    final nav = this.nav;
    if (nav == null) {
      return _bannerShell(
        child: const Row(
          children: [
            SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white)),
            SizedBox(width: 16),
            Text(ScreenTexts.waitingForGps, style: TextStyle(color: Colors.white, fontSize: 20)),
          ],
        ),
      );
    }
    final park = parking;
    final color = park == null ? navGreen : neutralGrey;
    if (nav.arrived) {
      return _bannerShell(
        color: color,
        child: Row(
          children: [
            const Icon(Icons.flag, color: Colors.white, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                '${park == null ? '${GuidanceTexts.arrived}\n$destinationName' : ParkingTexts.reached(park)}\n${Texts.arrivedAutoEndHint}',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    // Off the old route nothing of it is shown: no turn of it may be followed.
    if (rerouting || nav.offRoute) {
      final noNet = offline && !rerouting;
      final text = noNet ? OfflineTexts.noReroute : OfflineTexts.rerouting;
      return Semantics(
        liveRegion: true,
        label: noNet ? OfflineTexts.noNetSemantics : OfflineTexts.reroutingSemantics,
        excludeSemantics: true,
        child: _bannerShell(
          color: const Color(0xFF5F6368),
          child: Row(
            children: [
              noNet
                  ? const Icon(Icons.cloud_off, color: Colors.white, size: 28)
                  : const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 18)),
              ),
            ],
          ),
        ),
      );
    }
    if (nav.waiting) return YardBanner(maxHeight: maxHeight);
    final step = nav.nextStep;
    final after = nav.stepAfter;
    if (maxHeight != null) {
      return Opacity(
        opacity: gpsLost ? 0.6 : 1,
        child: LandscapeBanner(nav: nav, mode: mode, maxHeight: maxHeight!, parking: park, away: away),
      );
    }
    return Opacity(
      opacity: gpsLost ? 0.6 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bannerShell(
            color: color,
            child: Row(
              children: [
                Column(
                  children: [
                    ManeuverIcon(nav.quietNext ? null : step?.maneuver, color: Colors.white, size: 48),
                    if (!nav.quietNext) // no distance to a turn that is not shown
                      Text(
                        formatDistance(nav.distanceToNext),
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (park != null)
                        Text(ParkingTexts.onWayFrom(away), style: const TextStyle(color: Colors.white, fontSize: 14)),
                      Text(
                        nav.quietNext
                            ? OfflineTexts.keepGoing
                            : park != null && step?.maneuver.type == 'arrive'
                            ? ParkingTexts.ahead(park)
                            : nextInstruction(step, mode: mode),
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (showsThen(step, after, quiet: nav.quietAfter, speed: nav.speed))
            Container(
              margin: const EdgeInsets.only(top: 2, left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: park == null ? const Color(0xFF0A6B38) : const Color(0xFF4A4D51),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(ScreenTexts.then, style: TextStyle(color: Colors.white, fontSize: 15)),
                  const SizedBox(width: 8),
                  ManeuverIcon(after!.maneuver, color: Colors.white, size: 24),
                ],
              ),
            ),
        ],
      ),
    );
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

/// Remaining time and distance, arrival. The action bar and the end button
/// are elsewhere (see [NavigationOverlay]).
class NavigationBottomBar extends StatelessWidget {
  final NavState? nav;
  final RouteResult route;
  final bool simulating;

  /// In the narrow column beside the map (landscape): stacked, no rounded top.
  final bool column;

  const NavigationBottomBar({
    super.key,
    required this.nav,
    required this.route,
    required this.simulating,
    this.column = false,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final remaining = nav?.remainingDistance ?? route.distance;
    final seconds = nav?.remainingDuration ?? route.duration;
    final eta = DateTime.now().add(Duration(seconds: seconds.round()));
    final info = _info(context, seconds, remaining, eta);
    if (column) return info;
    return Material(
      elevation: 12,
      color: context.panelColor,
      shape: RoundedRectangleBorder(
        side: context.panelEdge,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + bottomPad),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [info]),
      ),
    );
  }

  Widget _info(BuildContext context, double seconds, double remaining, DateTime eta) {
    if (column) return _landscapeInfo(context, seconds, remaining, eta);
    return Row(
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              Text(
                formatDuration(seconds),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: context.etaColor),
              ),
              Text(
                '${formatDistance(remaining)} · ${ScreenTexts.arrivalAt(formatClock(eta))}',
                style: TextStyle(fontSize: 15, color: context.softTextColor),
              ),
            ],
          ),
        ),
        if (simulating) const Chip(label: Text(ScreenTexts.simulation)),
      ],
    );
  }

  /// One line of 28 dp that never wraps; "SIM" stands for the simulation chip.
  Widget _landscapeInfo(BuildContext context, double seconds, double remaining, DateTime eta) {
    return SizedBox(
      height: 28,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (simulating)
              Container(
                height: 20,
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: calmAmber, borderRadius: BorderRadius.circular(10)),
                child: const Text(
                  ScreenTexts.simulationShort,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink),
                ),
              ),
            Text(
              formatDuration(seconds),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.etaColor),
            ),
            Text(
              ' · ${formatDistance(remaining)} · ${formatClock(eta)}',
              style: TextStyle(fontSize: 14, color: context.softTextColor),
            ),
          ],
        ),
      ),
    );
  }
}
