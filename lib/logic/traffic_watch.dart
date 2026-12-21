import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models.dart';
import '../services/traffic_service.dart';
import '../traffic_models.dart';

/// Reports of the motorways on the route, loaded when a route is set and then
/// every few minutes while navigating. It never fails; no data shows nothing.
class TrafficWatch {
  final TrafficService _service;
  final Duration refresh;
  final VoidCallback onChange;

  TrafficReport _report = const TrafficReport();
  final _dismissed = <String>{};
  final _announced = <String>{};
  RouteResult? _route;
  Timer? _timer;
  int _seq = 0;

  TrafficWatch(this._service, this.onChange, {this.refresh = const Duration(minutes: 5)});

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
    _report = report;
    onChange();
  }

  /// Reports still ahead of [along] metres, dismissed ones left out.
  List<RouteTrafficEvent> ahead(double along, {bool withDismissed = false}) => [
        for (final e in _report.events)
          if (e.alongEnd > along && (withDismissed || !_dismissed.contains(e.event.id))) e,
      ];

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
    _dismissed.clear();
    _announced.clear();
    onChange();
  }
}
