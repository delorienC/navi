import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models.dart';
import '../services/traffic_events.dart';
import '../services/traffic_service.dart';
import '../traffic_models.dart';

/// Data of a warning older than this are shown as old, and after
/// [trafficDropAfter] a jam or an accident is not shown at all: it changes
/// within minutes, so an old one says nothing (no network for a while).
const trafficOldAfter = Duration(minutes: 15);
const trafficDropAfter = Duration(minutes: 30);

/// Reports of the motorways on the route, loaded when a route is set and then
/// every few minutes while navigating. It never fails; no data shows nothing.
class TrafficWatch {
  final TrafficService _service;
  final Duration refresh;
  final VoidCallback onChange;

  final DateTime Function() _now;

  TrafficReport _report = const TrafficReport();

  /// The route [report] is about; it lags behind a new route while loading.
  RouteResult? reportRoute;
  final _gone = <String>{};
  final _dismissed = <String>{};
  final _announced = <String>{};
  RouteResult? _route;
  Timer? _timer;
  int _seq = 0;

  TrafficWatch(this._service, this.onChange, {this.refresh = const Duration(minutes: 3), DateTime Function()? now})
      : _now = now ?? DateTime.now;

  TrafficReport get report => _report;

  /// Loads the reports for [route]; with [keepRefreshing] again every [refresh].
  Future<void> load(RouteResult route, {bool keepRefreshing = false}) async {
    _timer?.cancel();
    _route = route;
    if (keepRefreshing) _timer = Timer.periodic(refresh, (_) => _reload());
    await _reload();
  }

  Future<void> _reload() async {
    final route = _route;
    if (route == null) return;
    final seq = ++_seq;
    final report = await _service.reportFor(route);
    if (seq != _seq) return;
    _report = TrafficReport(
      roads: report.roads,
      events: keepIds(report.events, _report.events),
      failedRoads: report.failedRoads,
      updated: report.updated,
      warningsAt: report.warningsAt,
    );
    reportRoute = route;
    onChange();
  }

  /// Reports still ahead of [along] metres, dismissed ones left out.
  List<RouteTrafficEvent> ahead(double along, {bool withDismissed = false}) => [
        for (final e in _report.events)
          if (e.alongEnd > along &&
              !_gone.contains(e.event.id) &&
              (withDismissed || !_dismissed.contains(e.event.id)) &&
              !(_changesFast(e) && _age(e) >= trafficDropAfter))
            e,
      ];

  static bool _changesFast(RouteTrafficEvent e) => switch (e.event.kind) {
        TrafficKind.jam || TrafficKind.accident => true,
        _ => false,
      };

  Duration _age(RouteTrafficEvent e) {
    final at = _report.warningsAt[e.event.road];
    return at == null ? Duration.zero : _now().difference(at);
  }

  /// When the data of a jam or accident are from, if they are old; else null.
  DateTime? oldSince(RouteTrafficEvent e) =>
      _changesFast(e) && _age(e) >= trafficOldAfter ? _report.warningsAt[e.event.road] : null;

  bool isHidden(String id) => _gone.contains(id);

  /// The driver went through it freely: the report goes, also from the map.
  void hide(String id) {
    _gone.add(id);
    onChange();
  }

  void dismiss(String id) {
    _dismissed.add(id);
    onChange();
  }

  /// Closures not yet announced; each one only comes out once.
  List<RouteTrafficEvent> takeNewClosures(double along) => [
        for (final e in ahead(along, withDismissed: true))
          if (e.blocksRoute && _announced.add(e.event.id)) e,
      ];

  void clear() {
    _timer?.cancel();
    _timer = null;
    _route = null;
    _seq++;
    _report = const TrafficReport();
    reportRoute = null;
    _dismissed.clear();
    _gone.clear();
    _announced.clear();
    onChange();
  }
}
