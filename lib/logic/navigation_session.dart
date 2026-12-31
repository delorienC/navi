// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/navigation_engine.dart';
import '../texts.dart';
import '../texts_guidance.dart';
import '../texts_offline.dart';
import 'destination_planner.dart';
import 'detour.dart';
import 'driven_way.dart';
import 'info_clock.dart';
import 'reroute_rules.dart';
import 'rerouter.dart';
import 'road_reporter.dart';
import 'road_reports.dart';
import 'simulation.dart';
import 'speed_watch.dart';
import 'traffic_watch.dart';
import 'yard_start.dart';

/// The state of one running navigation: the engine, the last state it gave,
/// a simulated drive, the wait after arriving and whether a new route is
/// being fetched. It is empty while no navigation runs.
class NavigationSession {
  final Rerouter _rerouter;
  final DestinationPlanner _plan;
  final SpeedWatch _limits;
  final TrafficWatch _traffic;
  final RoadReports Function() _reports;
  final void Function(String) _say;

  /// Tells the driver if a new route still leads past a reported block.
  final bool Function(RouteResult) _blocked;
  final void Function() _changed;
  final bool Function() _disposed;

  /// Where the vehicle is: position, heading, accuracy and speed.
  final ({LatLng? me, double? heading, double accuracy, double speed}) Function() _where;

  NavigationSession({
    required Rerouter rerouter,
    required DestinationPlanner plan,
    required SpeedWatch limits,
    required TrafficWatch traffic,
    required RoadReports Function() reports,
    required void Function(String) say,
    required bool Function(RouteResult) blocked,
    required void Function() changed,
    required bool Function() disposed,
    required ({LatLng? me, double? heading, double accuracy, double speed}) Function() where,
  }) : _rerouter = rerouter,
       _plan = plan,
       _limits = limits,
       _traffic = traffic,
       _reports = reports,
       _say = say,
       _blocked = blocked,
       _changed = changed,
       _disposed = disposed,
       _where = where;

  NavigationEngine? engine;
  NavState? nav;
  bool rerouting = false;

  /// The route whose leaving is already noted in [driven].
  RouteResult? _leftOf;
  bool arrivalHandled = false;
  Simulation? simulation;
  Timer? _arrivalTimer;

  /// Hints that only inform go after a while.
  final infos = InfoClock();

  /// The way driven and the stretches left on this drive.
  final driven = DrivenWay();

  /// New traffic data during the drive: closures not told yet, accidents and jams.
  void tellTraffic(RoadReporter reporter, void Function(String) warn) {
    if (!active || arrivalHandled) return;
    for (final _ in _traffic.takeNewClosures(along)) {
      warn(Texts.closureAnnouncement);
    }
    unawaited(reporter.accidents.check(_traffic.ahead(along, withDismissed: true)));
    reporter.jams.check(_traffic);
  }

  final _yard = YardStart();

  /// The drive begins now; one that is only tried starts on the street.
  void setOut() {
    if (engine!.route.mode.motor) _yard.begin();
  }

  /// Whether the car at [at] is still in the car park or yard the drive began
  /// in. Asked with every fix, before [follow].
  bool inYard(LatLng at, double speed, double? heading) {
    final e = engine;
    if (e == null) return false;
    _leaves = false;
    switch (_yard.feed(at, speed, heading, (h) => _limits.onStreet(at, h))) {
      case YardStep.begins:
        e.waiting = true;
        _say(GuidanceTexts.firstToStreetSpoken);
      case YardStep.ends:
        _leaves = true;
      case YardStep.none:
    }
    return e.waiting && !_leaves;
  }

  bool _leaves = false;

  /// The engine takes the position [at].
  NavState follow(LatLng at, {required double accuracy, required double speed, double? heading, DateTime? time}) {
    final e = engine!;
    if (_leaves) {
      final on = NavigationEngine.placeOn(e.route, at, accuracy: accuracy, heading: heading);
      e.setOff(on);
      if (on == null) unawaited(reroute());
    }
    final state = nav = e.update(at, accuracy: accuracy, speed: speed, heading: heading, time: time);
    driven.add(at);
    return state;
  }

  bool get active => engine != null;

  /// Metres driven along the route; 0 before the navigation starts.
  double get along {
    final e = engine, n = nav;
    return e == null || n == null ? 0 : e.route.lineLength - n.remainingDistance;
  }

  /// The route driven came from calculating anew after leaving the old one.
  bool rerouted = false;

  /// The scenic route the driver chose, while the car drives another way
  /// because the phone found none back to it.
  RouteResult? _chosen;

  void begin(RouteResult route, {required void Function(String) onAnnounce}) {
    rerouted = false;
    _chosen = null;
    _yard.reset();
    infos.reset();
    driven.clear();
    _plan.driving();
    engine = NavigationEngine(route, onAnnounce: onAnnounce);
    arrivalHandled = false;
    _rerouter.reset();
    _limits.start(route);
    unawaited(_reports().load());
    unawaited(_traffic.load(route, keepRefreshing: true));
  }

  void simulate(RouteResult route, void Function(LatLng, double?, double) onPosition) {
    simulation = Simulation(route, onPosition: onPosition)..start();
  }

  /// The navigation goes on along [route] from [me].
  void adopt(RouteResult route, LatLng me) {
    rerouted = false;
    _chosen = null;
    final w = _where();
    final e = engine!;
    e.replaceRoute(
      route,
      at: NavigationEngine.placeOn(route, me, accuracy: w.accuracy, heading: w.heading),
    );
    nav = e.update(me, accuracy: w.accuracy, speed: w.speed);
    _limits.start(route);
    unawaited(_traffic.load(route, keepRefreshing: true));
  }

  /// A new route replaces all others and the navigation goes on along it.
  void adoptSingle(RouteResult route) {
    _plan.routes = [route];
    _plan.selected = 0;
    _arrivalTimer?.cancel();
    arrivalHandled = false;
    final driven = simulation;
    adopt(route, _where().me!);
    if (driven == null) return;
    driven.stop(); // a drive that is only tried takes the new way as well
    simulate(route, driven.onPosition);
  }

  /// The car turned into a side road that is another way to the destination: the
  /// navigation goes on along [route] at once. False if something reported
  /// lies on it; then a new route is asked for as usual.
  bool takeSideWay(RouteResult route, {double? until}) {
    final here = engine, me = _where().me;
    if (here == null || me == null || _reports().blockedPoints.any((p) => passesNear(route, p))) return false;
    driven.left(here.route, along, until: until);
    final chosen = _chosen;
    _plan.routes = [route];
    _plan.selected = 0;
    rerouting = false;
    adopt(route, me);
    _chosen = chosen;
    return true;
  }

  /// Off the route: asks for a new one, if the wait since the last try is over.
  /// If the car has left the way of the answer meanwhile, [more] times again.
  Future<void> reroute({int more = 2}) async {
    final w = _where(), dest = _plan.dest, here = engine;
    if (dest == null || w.me == null || here == null) return;
    final old = here.route, wish = _plan.wish;
    final attempt = await _rerouter.attempt(
      from: w.me!,
      to: dest.location,
      mode: here.route.mode == _plan.mode.routed ? _plan.mode : here.route.mode,
      heading: w.heading,
      onStart: () {
        if (_leftOf != here.route) driven.left(_leftOf = here.route, along);
        rerouting = true;
        _changed();
      },
      announce: () => _say(OfflineTexts.reroutingSpoken),
      avoid: _reports().blockedPoints,
      rules: RerouteRules(
        old: here.route,
        leaveAlong: along,
        heading: w.heading,
        driven: driven,
        wish: wish,
        chosen: _chosen,
      ),
    );
    if (!attempt.started) return;
    rerouting = false;
    final routes = attempt.routes;
    // The engine stays the same when the driver picks another destination or a
    // detour is taken: then the answer is for a way nobody wants any more.
    final wanted = engine == here && identical(here.route, old) && identical(_plan.dest, dest);
    if (!_disposed() && routes != null && wanted) {
      final now = _where(), me = now.me!;
      final driven = distanceMeters(w.me!, me);
      if (more > 0 &&
          driven > 50 &&
          NavigationEngine.placeOn(routes.first, me, accuracy: now.accuracy, heading: now.heading) == null) {
        // Back on the old route it stays; else from where the car is now.
        if (nav?.offRoute ?? true) {
          _rerouter.again();
          return reroute(more: more - 1);
        }
        return _changed();
      }
      _plan.routes = routes;
      _plan.selected = 0;
      final chosen = _chosen ?? old;
      adopt(routes.first, me);
      rerouted = true;
      if (wish.isNice && !routes.first.wishes.contains(wish)) _chosen = chosen;
      // Only one of the two is said: a second sentence would cut off the first.
      if (!_blocked(routes.first)) _say(OfflineTexts.reroutedSpoken);
    }
    _changed();
  }

  /// Arrived: [onTimeout] runs after [wait], in case "Beenden" is forgotten.
  void arrive(Duration wait, void Function() onTimeout) {
    _wait = wait;
    _onTimeout = onTimeout;
    _arrivalTimer = Timer(wait, onTimeout);
  }

  /// The list of car parks was opened: the time to choose starts anew.
  void waitLonger() {
    final wait = _wait, then = _onTimeout;
    if (!(_arrivalTimer?.isActive ?? false) || wait == null || then == null) return;
    _arrivalTimer!.cancel();
    arrive(wait, then);
  }

  Duration? _wait;
  void Function()? _onTimeout;

  /// Stops the simulation and the timer; [end] also empties the session.
  void halt() {
    simulation?.stop();
    _arrivalTimer?.cancel();
  }

  void end() {
    halt();
    _rerouter.reset();
    _limits.stop();
    _reports().clear(at: _where().me);
    _traffic.clear();
    simulation = null;
    engine = null;
    nav = null;
    rerouting = false;
    arrivalHandled = false;
  }
}
