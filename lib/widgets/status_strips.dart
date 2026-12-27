import 'package:material_ui/material_ui.dart';

import '../logic/block_report.dart';
import '../logic/navi_controller.dart';
import '../logic/road_data.dart';
import '../services/format.dart';
import '../services/map_tiles.dart';
import '../logic/accident_jam.dart';
import '../logic/ahead_tracker.dart';
import '../texts.dart';
import '../texts_accident.dart';
import '../texts_ahead.dart';
import '../texts_guidance.dart';
import '../texts_local_route.dart';
import '../texts_offline.dart';
import '../texts_screen.dart';
import '../traffic_models.dart';
import '../texts_jam.dart';
import '../texts_junction.dart';
import '../texts_scenic.dart';
import '../logic/sight_ahead.dart';
import 'sight_list.dart';
import 'ahead_sign.dart';
import 'junction_symbol.dart';
import 'road_data_status.dart';
import 'sign_column.dart';
import 'strip_capsule.dart';
import 'palette.dart';
import 'traffic_symbols.dart';

/// Most strips shown at the same time.
const _maxStrips = 2;

/// What one warning looks like and does.
class _Warning {
  final Widget icon;
  final String text;
  final Color fill;
  final Color color;
  final RouteTrafficEvent? report;
  final double along;

  /// The hint "ahead" of a limit: second line and text for the screen reader.
  final String? detail;
  final String? semantics;

  /// Only informs: goes after a while, see [InfoClock].
  final String? info;

  const _Warning(
    this.icon,
    this.text,
    this.fill,
    this.color, {
    this.report,
    this.along = 0,
    this.detail,
    this.semantics,
    this.info,
  });
}

/// Strips under the manoeuvre banner: closure, no GPS, jam, no connection and
/// roadworks, in this order. The banner itself stays, its instruction may be old.
/// In landscape [capsule] shows only the most important one on the map.
class StatusStrips extends StatelessWidget {
  final NaviController controller;
  final void Function(RouteTrafficEvent report) onOpen;
  final bool capsule;

  /// Places of the list of signs on this screen: "Einmündung voraus" is only
  /// a strip while its sign is not in the list.
  final int listSlots;

  const StatusStrips({
    super.key,
    required this.controller,
    required this.onOpen,
    this.capsule = false,
    this.listSlots = 0,
  });

  List<_Warning> _warnings({bool large = false}) {
    final c = controller;
    final along = c.along;
    final ahead = c.nav?.arrived ?? false ? <RouteTrafficEvent>[] : c.traffic.ahead(along);
    RouteTrafficEvent? first(TrafficKind kind, double within) {
      for (final r in ahead) {
        if (r.event.kind == kind && r.alongStart - along <= within) return r;
      }
      return null;
    }

    _Warning traffic(RouteTrafficEvent r, String title, Color fill, Color text) => _Warning(
      TrafficSymbol(kind: r.event.kind, size: capsule ? 24 : 28),
      title,
      fill,
      text,
      report: r,
      along: along,
    );

    final arrived = c.nav?.arrived ?? false;
    final limit = arrived ? null : c.ahead.limitHint;
    final junction = arrived || junctionInList(c, listSlots) ? null : c.ahead.junctionHint;
    final accidents = accidentJams(ahead);
    final joined = {
      for (final a in accidents)
        if (a.jam != null) a.jam!.event.id,
    };
    final accident = accidents.where((a) => a.alongStart - along <= 20000).firstOrNull;
    final own = arrived ? const <AheadHint>[] : c.ahead.ownHints;
    AheadHint? ownOf(AheadKind kind) => own.where((h) => h.spot.kind == kind).firstOrNull;
    final closure = first(TrafficKind.closure, 30000);
    var jam = first(TrafficKind.jam, 20000);
    if (jam != null && joined.contains(jam.event.id)) jam = null; // shown as the accident
    final works = first(TrafficKind.roadworks, 10000);
    final ownClosure = closure == null ? ownOf(AheadKind.closure) : null;
    final ownJam = jam == null ? ownOf(AheadKind.jam) : null;
    final ownWorks = works == null ? ownOf(AheadKind.roadworks) : null;
    final road = arrived ? null : roadDataStatus(RoadData.instance);
    final route = c.engine?.route, infos = c.session.infos;
    final list = <_Warning>[
      if (closure != null) traffic(closure, Texts.closureOnRoute, hazardRedDark, Colors.white),
      if (ownClosure != null) _ownWarning(ownClosure, Texts.closureOnRoute, hazardRedDark, Colors.white),
      if (c.gpsLost && !arrived)
        const _Warning(Icon(Icons.gps_off, color: Colors.white, size: 22), Texts.noGps, neutralGrey, Colors.white),
      if (accident != null)
        _Warning(
          TrafficSymbol(kind: TrafficKind.accident, size: capsule ? 24 : 28),
          accident.hasJam ? AccidentTexts.titleJamAccident : AccidentTexts.titleAccident,
          hazardRed,
          Colors.white,
          report: accident.accident,
          along: along,
        ),
      if (limit != null) _limitWarning(limit, large: large),
      if (junction != null) _junctionWarning(junction),
      if (jam != null) _jamWarning(jam, along, large: large),
      if (ownJam != null) _ownWarning(ownJam, Texts.jam, hazardRed, Colors.white),
      if (c.rerouteFailed)
        const _Warning(
          Icon(Icons.cloud_off, color: ink, size: 22),
          OfflineTexts.noNetTitle,
          calmAmber,
          ink,
          detail: OfflineTexts.noNetDetail,
          semantics: OfflineTexts.noNetSemantics,
        ),
      if (infos.wants('stored', holds: route?.stored ?? false, again: true))
        const _Warning(
          Icon(Icons.history, color: ink, size: 22),
          OfflineTexts.savedTitle,
          calmAmber,
          ink,
          detail: OfflineTexts.savedDetail,
          semantics: OfflineTexts.savedSemantics,
          info: 'stored',
        ),
      if (!c.parkWays.roaming &&
          infos.wants('offline', holds: route?.offline ?? false, again: true) &&
          c.reporter.notice?.outcome != BlockOutcome.noWayRound)
        _Warning(
          const Icon(Icons.smartphone, color: ink, size: 20),
          LocalRouteTexts.banner,
          calmAmber,
          ink,
          info: 'offline',
          detail: LocalRouteTexts.detail,
          semantics: c.session.rerouted ? LocalRouteTexts.reroutedSemantics : LocalRouteTexts.semantics,
        ),
      if (works != null) traffic(works, Texts.roadworks, warnAmber, ink),
      if (ownWorks != null) _ownWarning(ownWorks, Texts.roadworks, warnAmber, ink),
    ];
    if (list.isEmpty && infos.wants('map', holds: MapTiles.missing.value)) {
      list.add(
        const _Warning(
          Icon(Icons.cloud_off, color: ink, size: 22),
          OfflineTexts.mapCoarse,
          calmAmber,
          ink,
          semantics: OfflineTexts.mapCoarseSemantics,
          info: 'map',
        ),
      );
    }
    // Loading road data only when there is nothing else to say.
    if (list.isEmpty && road != null && infos.wants(road.text, holds: true)) {
      list.add(
        _Warning(
          const Icon(Icons.download, color: ink, size: 22),
          road.text,
          calmAmber,
          ink,
          semantics: road.semantics,
          info: road.text,
        ),
      );
    }
    final sight = arrived || list.isNotEmpty ? null : nextSight(route?.scenes, along, c.nav?.speed ?? 0, infos);
    if (sight != null) {
      final how = ScenicTexts.how(sight), name = ScenicTexts.name(sight);
      list.add(
        _Warning(
          Icon(sightIcons[sight.kind], color: navGreen, size: capsule ? 22 : 26),
          name,
          Colors.white,
          ink,
          detail: how,
          semantics: '$name, $how',
          info: sightKey(sight),
        ),
      );
    }
    return list;
  }

  /// A jam with its length and the time it costs; old data (no network) are
  /// amber and carry the time they are from instead.
  _Warning _jamWarning(RouteTrafficEvent r, double along, {required bool large}) {
    final e = r.event, ahead = r.alongStart - along, inside = ahead <= 0;
    final since = controller.traffic.oldSince(r);
    final clock = since == null ? null : formatClock(since);
    final minutes = clock == null ? e.delayMinutes : null;
    final place = inside ? JamTexts.detailInside(e.road, r.alongEnd - along) : JamTexts.detail(e.road, ahead, minutes);
    final title = clock == null ? JamTexts.title(r.length) : JamTexts.oldTitle(clock);
    final short = inside ? Texts.jam : JamTexts.capsule(ahead, minutes, large: large);
    return _Warning(
      // In big type the time does not fit: the clock face says "old".
      capsule && large && clock != null
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TrafficSymbol(kind: TrafficKind.jam, size: 24),
                SizedBox(width: 6),
                Icon(Icons.history, color: ink, size: 16),
              ],
            )
          : TrafficSymbol(kind: TrafficKind.jam, size: capsule ? 24 : 28),
      !capsule ? title : (clock == null || large ? short : '$short · ${Texts.sheetUpdated} $clock'),
      clock == null ? hazardRed : calmAmber,
      clock == null ? Colors.white : ink,
      report: r,
      along: along,
      detail: place,
      semantics: clock == null ? '$title, $place' : JamTexts.oldSemantics(e.road, r.length, inside ? 0 : ahead, clock),
    );
  }

  /// A report of the driver ahead: a strip without close or tap, like the
  /// strip of the limit, with the real distance.
  _Warning _ownWarning(AheadHint h, String title, Color fill, Color text) {
    final kind = switch (h.spot.kind) {
      AheadKind.closure => TrafficKind.closure,
      AheadKind.jam => TrafficKind.jam,
      _ => TrafficKind.roadworks,
    };
    return _Warning(
      TrafficSymbol(kind: kind, size: capsule ? 24 : 28),
      capsule ? '$title · ${GuidanceTexts.metres(h.shownMeters)}' : title,
      fill,
      text,
      detail: AheadTexts.detail(h.shownMeters),
      semantics: AheadTexts.semantics(h.shown),
    );
  }

  /// "Einmündung voraus": amber like the other hints, no blinking.
  _Warning _junctionWarning(AheadHint h) => _Warning(
    JunctionSymbol(size: capsule ? 24 : 28),
    capsule ? '${JunctionTexts.title} · ${GuidanceTexts.metres(h.shownMeters)}' : JunctionTexts.title,
    warnAmber,
    ink,
    detail: AheadTexts.detail(h.shownMeters),
    semantics: JunctionTexts.semantics(h.shownMeters),
  );

  /// [large]: big text size; the capsule then drops the word and keeps the
  /// number and the distance, which is the important part.
  _Warning _limitWarning(AheadHint h, {bool large = false}) {
    final ends = h.spot.kind == AheadKind.limitEnds;
    final title = ends ? AheadTexts.titleLimitEnds : AheadTexts.titleLimit(h.spot.kmh!);
    return _Warning(
      AheadSign(hint: h, size: capsule ? 24 : 28),
      capsule ? h.capsuleText(large: large) : title,
      calmAmber,
      ink,
      detail: AheadTexts.detail(h.shownMeters),
      semantics: AheadTexts.semantics(h.shown),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([RoadData.instance, MapTiles.missing, controller.session.infos]),
    builder: (context, _) => _strips(context),
  );

  Widget _strips(BuildContext context) {
    final all = _warnings(large: MediaQuery.textScalerOf(context).scale(10) > 11.5);
    if (all.isEmpty) return const SizedBox.shrink();
    for (final w in all.take(capsule ? 1 : _maxStrips)) {
      if (w.info != null) controller.session.infos.seen(w.info!);
    }
    if (capsule) return _capsule(all.first, all.length - 1);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final w in all.take(_maxStrips)) Padding(padding: const EdgeInsets.only(bottom: 4), child: _stripFor(w)),
        ],
      ),
    );
  }

  Widget _stripFor(_Warning w) {
    final r = w.report;
    if (r == null) {
      final strip = _strip(w.icon, w.text, w.fill, w.color, detail: w.detail);
      if (w.semantics == null) return strip;
      return Semantics(liveRegion: true, label: w.semantics, excludeSemantics: true, child: strip);
    }
    final distance = r.alongStart - w.along;
    final detail =
        w.detail ??
        [r.event.road, distance > 0 ? ScreenTexts.ahead(formatDistance(distance)) : ScreenTexts.now].join(', ');
    return GestureDetector(
      onTap: () => onOpen(r),
      child: _strip(
        w.icon,
        w.text,
        w.fill,
        w.color,
        detail: detail,
        onClose: () => controller.traffic.dismiss(r.event.id),
      ),
    );
  }

  /// Landscape: one small pill on the map, "+n" if more warnings wait.
  Widget _capsule(_Warning w, int more) {
    final r = w.report;
    return StripCapsule(
      icon: w.icon,
      text: w.text,
      semantics: more > 0 ? '${w.semantics ?? w.text}, +$more' : (w.semantics ?? w.text),
      fill: w.fill,
      color: w.color,
      more: more,
      onTap: r == null
          ? null
          : () {
              onOpen(r);
              controller.traffic.dismiss(r.event.id);
            },
    );
  }

  Widget _strip(Widget icon, String text, Color fill, Color textColor, {String? detail, VoidCallback? onClose}) {
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(12),
      elevation: 3,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(
            children: [
              icon,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textColor),
                    ),
                    if (detail != null) Text(detail, style: TextStyle(fontSize: 14, color: textColor)),
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  icon: Icon(Icons.close, color: textColor),
                  tooltip: Texts.close,
                  onPressed: onClose,
                )
              else
                const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );
  }
}
