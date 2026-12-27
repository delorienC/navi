import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import '../services/routing_service.dart';
import 'detour.dart';
import 'reroute_gate.dart';
import 'reroute_rules.dart';
import 'via_ahead.dart';

/// Asks for a new route after leaving the old one. Without a connection it
/// keeps quiet, waits longer after each failure (8, 16, 32 s) and the old
/// route stays.
class Rerouter {
  final RoutingService _router;
  final DateTime Function() _now;
  final _gate = RerouteGate();
  bool _busy = false;
  bool _extrasUsed = false;

  /// Pause between the extra requests (the server allows one per second).
  final Duration stagger;

  /// So long the servers have before the phone looks for a way as well.
  final Duration headStart;

  /// The servers did not answer in time the last time: the phone starts at once.
  bool _deaf = false;

  Rerouter(
    this._router,
    this._now, {
    this.stagger = const Duration(seconds: 1),
    this.headStart = const Duration(seconds: 1),
  });

  /// The last tries failed; the old route stays.
  bool get failed => _gate.failed;

  /// Back on the route, or a new route was set.
  void reset() {
    _gate.reset();
    _extrasUsed = false;
  }

  /// The car has left the way of the last answer: the next try need not wait.
  void again() => _gate.open();

  /// One try, if none is running and the wait is over. [started] is false when
  /// nothing was asked; [routes] is null when it failed. [onStart] runs before
  /// asking, [announce] once per time off the route.
  Future<({bool started, List<RouteResult>? routes})> attempt({
    required LatLng from,
    required LatLng to,
    required TravelMode mode,
    required double? heading,
    required void Function() onStart,
    required void Function() announce,
    List<LatLng> avoid = const [],
    RerouteRules? rules,
  }) async {
    if (_busy || !_gate.allowed(_now())) return (started: false, routes: null);
    _busy = true;
    _gate.begin(_now());
    onStart();
    if (_gate.takeAnnouncement()) announce();
    try {
      final routes = await _fetch(from, to, mode, heading, avoid, rules);
      _gate.reset();
      return (started: true, routes: routes);
    } catch (_) {
      // the gate counts the failure and lets a later try through
      _gate.fail();
      return (started: true, routes: null);
    } finally {
      _busy = false;
    }
  }

  /// With the driving direction first; if a server refuses that, once more without.
  /// With points to [avoid] (closure, jam) alternatives are asked for and the
  /// first that keeps clear of them comes first. With [rules] a route that
  /// turns round or leads back comes last; if there is none else, the phone
  /// looks for one, and if it cannot (roads not on the phone)
  /// up to five more tries, a second apart, ask for a way with a stop ahead in
  /// the driving direction (see [ViaAhead]); if they find none either (a dead end) the
  /// first route is taken.
  Future<List<RouteResult>> _fetch(
    LatLng from,
    LatLng to,
    TravelMode mode,
    double? heading,
    List<LatLng> avoid,
    RerouteRules? rules,
  ) async {
    // The servers know only the fastest way: any other wish the phone answers.
    if (rules != null && rules.wish != RouteWish.fastest) {
      final own = await _onPhone(from, to, mode, heading, avoid, rules, like: rules.old);
      if (own != null) return [own];
    }
    Future<List<RouteResult>>? servers;
    if (rules != null && avoid.isEmpty && mode.motor && _router.canWish) {
      final first = await _first(from, to, mode, heading, rules);
      if (first.own != null) return [first.own!];
      servers = first.servers;
    }
    final alternatives = avoid.isNotEmpty || rules != null;
    Future<List<RouteResult>> ask({int range = 60, bool withHeading = true}) => range == 60
        ? _router.route(
            from,
            to,
            mode: mode,
            alternatives: alternatives,
            startBearing: withHeading ? heading : null,
            avoid: avoid,
          )
        : _router.routeWithin(
            from,
            to,
            mode: mode,
            alternatives: alternatives,
            startBearing: heading,
            bearingRange: range,
            avoid: avoid,
          );
    List<RouteResult> routes;
    try {
      routes = await (servers ?? ask());
    } on RoutingException catch (e) {
      if (heading == null || e.unreachable) rethrow;
      routes = await ask(withHeading: false);
    }
    routes = _clearFirst(routes, avoid);
    if (rules == null) return routes;
    var allowed = [
      for (final r in routes)
        if (rules.accepts(r)) r,
    ];
    if (allowed.isEmpty || allowed.every(rules.leadsToLeft)) {
      // The phone knows the way driven and keeps off it. If even its route
      // leads back there is no other way.
      final own = await _onPhone(from, to, mode, heading, avoid, rules, like: routes.first);
      if (own != null) return _clearFirst([own, ...routes], avoid);
    }
    if (allowed.isEmpty && !_extrasUsed) {
      _extrasUsed = true; // once per time off the route, not in a loop
      final found = await _withStops(from, to, mode, heading, rules, routes.first, avoid);
      if (found != null) {
        allowed = found.fine;
        routes = found.all;
      }
    }
    allowed = [...allowed.where((r) => !rules.leadsToLeft(r)), ...allowed.where(rules.leadsToLeft)];
    // What the driver reported counts before the rules.
    return _clearFirst([...allowed, ...routes.where((r) => !allowed.contains(r))], avoid);
  }

  /// Without a network every second counts: the car drives on meanwhile. So
  /// after [headStart] the phone looks for a way, too, and the first answer is
  /// taken: [own] of the phone or that of the [servers]; neither if both fail.
  Future<({RouteResult? own, Future<List<RouteResult>>? servers})> _first(
    LatLng from,
    LatLng to,
    TravelMode mode,
    double? heading,
    RerouteRules rules,
  ) async {
    var answered = false;
    final servers = _router.fromServers(from, to, mode: mode, startBearing: heading);
    final heard = servers
        .then((r) => !(r.firstOrNull?.offline ?? false), onError: (Object e) => !(e is RoutingException && e.down))
        .then((ok) {
          _deaf = !ok;
          return answered = ok;
        });
    if (!_deaf && await heard.timeout(headStart, onTimeout: () => false)) return (own: null, servers: servers);
    final own = await _onPhone(from, to, mode, heading, const [], rules, like: rules.old);
    if (answered) return (own: null, servers: servers);
    if (own != null) return (own: own.copyWith(offline: _deaf = true), servers: null);
    return (own: null, servers: await heard ? servers : null);
  }

  /// The route of the phone that keeps off the way back; null if it has none.
  Future<RouteResult?> _onPhone(
    LatLng from,
    LatLng to,
    TravelMode mode,
    double? heading,
    List<LatLng> avoid,
    RerouteRules rules, {
    required RouteResult like,
  }) async {
    if (!mode.motor) return null;
    final old = rules.old;
    final found = await _router.wished(
      from,
      to,
      [rules.wish],
      mode: mode,
      heading: heading,
      avoid: avoid,
      refused: rules.driven?.refused ?? const [],
      back: rules.driven?.back ?? const [],
      keep: rules.wish.isNice
          ? [
              for (var i = 0; i < old.points.length; i++)
                if (old.cumulative[i] >= rules.leaveAlong) old.points[i],
            ]
          : const [],
    );
    return found.firstOrNull?.copyWith(offline: like.offline);
  }

  /// The stops ahead (see [ViaAhead]) are asked for a [stagger] apart, not one
  /// after the other: the next only if none before has brought a fine
  /// route by then. The first fine answer wins; later answers change nothing.
  /// Null if none was fine (a dead end, or the servers failed).
  Future<({List<RouteResult> fine, List<RouteResult> all})?> _withStops(
    LatLng from,
    LatLng to,
    TravelMode mode,
    double? heading,
    RerouteRules rules,
    RouteResult first,
    List<LatLng> avoid,
  ) async {
    final stops = ViaAhead.candidates(from, to, heading);
    final done = Completer<({List<RouteResult> fine, List<RouteResult> all})?>();
    var open = 0;
    var asking = true;
    void ask(LatLng via) {
      open++;
      _router
          .route(from, to, mode: mode, alternatives: false, startBearing: heading, via: [via], avoid: avoid)
          .then((more) {
            final fine = [
              for (final r in more)
                if (rules.accepts(r) && ViaAhead.fits(r, first, via)) r,
            ];
            if (fine.isNotEmpty && !done.isCompleted) done.complete((fine: fine, all: more));
          })
          .catchError((_) {})
          .whenComplete(() {
            // a failed request only brings no more routes
            open--;
            if (!asking && open == 0 && !done.isCompleted) done.complete(null);
          });
    }

    for (var i = 0; i < stops.length && !done.isCompleted; i++) {
      if (i > 0) await Future.any([done.future, Future<void>.delayed(stagger)]);
      if (done.isCompleted) break;
      ask(stops[i]);
    }
    asking = false;
    if (open == 0 && !done.isCompleted) done.complete(null);
    return done.future;
  }

  List<RouteResult> _clearFirst(List<RouteResult> routes, List<LatLng> avoid) {
    final clear = avoid.isEmpty ? null : firstAvoiding(routes, avoid);
    return clear == null ? routes : [clear, ...routes.where((r) => r != clear)];
  }
}
