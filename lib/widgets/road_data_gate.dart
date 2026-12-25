import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/road_data.dart';
import '../models.dart';
import '../services/geo_math.dart';
import '../services/road_data/state_info.dart';
import '../texts_road_data.dart';
import 'road_data_questions.dart';
import 'trip_score_window.dart';

/// Tells [RoadData] where the drive leads, and puts its questions to the
/// driver: only without navigation and while the car stands. A child of the
/// map's stack without room in it.
class RoadDataGate extends StatefulWidget {
  final NaviController controller;

  const RoadDataGate(this.controller, {super.key});

  @override
  State<RoadDataGate> createState() => _RoadDataGateState();
}

class _RoadDataGateState extends State<RoadDataGate> {
  late final _c = widget.controller;
  final _data = RoadData.instance;
  RouteResult? _route;
  LatLng? _place;
  Route<bool>? _open;
  List<String> _asked = const []; // closed without an answer: not again now
  bool _due = false;
  int _had = 0; // states on the phone when the routes were looked for

  @override
  void initState() {
    super.initState();
    if (!_data.enabled) return;
    unawaited(_data.init());
    _c.addListener(_later);
    _data.addListener(_later);
    _later();
  }

  @override
  void dispose() {
    _c.removeListener(_later);
    _data.removeListener(_later);
    super.dispose();
  }

  void _later() {
    if (_due) return;
    _due = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _look())
      ..ensureVisualUpdate();
  }

  void _look() {
    _due = false;
    if (!mounted) return;
    final route = _c.route, me = _c.me;
    _again(route);
    if (route != null) {
      if (!identical(route, _route)) unawaited(_data.route((_route = route).points));
    } else if (me != null && (_place == null || distanceMeters(_place!, me) > 1000)) {
      unawaited(_data.route([_place = me]));
    }
    final standing = !_c.navigating && _c.speed < TripScoreWindow.standingBelow;
    if (!standing) return _drop();
    if (_open != null) return;
    if (_data.question.isNotEmpty && !listEquals(_data.question, _asked)) {
      unawaited(_consent(_data.question));
    } else if (_data.offer.isNotEmpty) {
      unawaited(_update(_data.offer));
    }
  }

  /// The states for the chosen destination have arrived: now there are more
  /// routes to choose from, so they are looked for again.
  void _again(RouteResult? route) {
    final have = _data.present.length;
    if (have <= _had) {
      _had = have;
      return;
    }
    if (route != null && statesAlong(_data.states, route.points, _data.present.keys.toSet()).isNotEmpty) return;
    _had = have;
    if (route == null || _c.navigating || _c.selected != 0 || _c.plan.mode != TravelMode.car) return;
    unawaited(_c.plan.calculateRoute(fit: false));
  }

  /// The car moves: the question goes away and comes again later.
  void _drop() {
    final open = _open;
    _open = null;
    if (open != null && open.isActive) Navigator.of(context, rootNavigator: true).removeRoute(open);
  }

  Future<void> _consent(List<String> ids) async {
    final route = roadDataConsentRoute(_data, ids);
    _open = route;
    final yes = await Navigator.of(context, rootNavigator: true).push(route);
    if (_open != route || !mounted) return;
    _open = null;
    if (yes == null) {
      _asked = ids;
      return;
    }
    await _data.answer(yes);
    if (!yes && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(RoadDataTexts.consentNoBanner)));
    }
  }

  Future<void> _update(List<String> ids) async {
    final route = roadDataUpdateRoute(context, _data, ids);
    _open = route;
    final yes = await Navigator.of(context, rootNavigator: true).push(route);
    if (_open != route || !mounted) return;
    _open = null;
    await (yes == true ? _data.acceptOffer() : _data.later());
  }

  @override
  Widget build(BuildContext context) => const Positioned(left: 0, top: 0, child: SizedBox.shrink());
}
