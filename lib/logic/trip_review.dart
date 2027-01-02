import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/own_trail.dart';
import '../services/road_class.dart';
import '../services/town_gate.dart';
import 'game/road_sign.dart';
import 'game/sign_game.dart';
import 'navi_controller.dart';
import 'open_trail.dart';
import 'road_report.dart';
import 'speed_watch.dart';
import 'trip_inputs.dart';
import 'trip_item.dart';
import 'trip_moves.dart';

export 'trip_item.dart';

/// How to take a change on the check page back.
typedef Undo = void Function();

/// Listens for the driver's inputs and reads and changes them for the check
/// page: every change goes to the real data (signs, stretches, town borders,
/// roadworks), not only to the list.
class TripReview {
  /// A stretch belongs to an entry if it began this close to it in time.
  static const sameTime = Duration(minutes: 3);

  /// A town border belongs to an entry within this distance (m).
  static const sameGate = 60.0;

  final NaviController _c;

  TripReview(this._c);

  NaviController get controller => _c;
  TripInputs get inputs => _c.tripInputs;

  /// Hooks the places where inputs end up.
  void listen() {
    _c.addListener(() {
      final me = _c.me;
      if (me != null && _c.speed > 1) inputs.drove(me);
    });
    _c.limits.onGate = (gate, inward) =>
        inputs.add(TripKind.town, gate.at, inward ? gate.inward : (gate.inward + 180) % 360, townStart: inward);
    _c.limits.onGateMoved = (from, to) {
      for (final e in inputs.entries) {
        if (e.kind == TripKind.town && distanceMeters(e.at, from) <= sameGate) inputs.put(e.copyWith(at: to));
      }
    };
  }

  /// Hooks [game], when it is made: loading it before it is needed would only
  /// slow the start.
  SignGame hook(SignGame game) {
    game.onAdded = (fresh) {
      for (final s in fresh) {
        inputs.add(TripKind.sign, s.at, s.bearing, ref: '${s.id}');
      }
    };
    game.onTripEnd = () {
      game.forgetFresh();
      _c.limits.plans.endTrip(); // announcements that never came true are checked too
      inputs.dropPictures((e) => resolve(e) == null); // taken back on the road
      if (inputs.entries.any((e) => !e.checked)) inputs.ask(true);
    };
    return game;
  }

  /// All entries whose data is still there, oldest first.
  /// Behind them the roadworks not confirmed for long.
  List<TripItem> items() {
    final own = [for (final e in inputs.entries) ?resolve(e)];
    final refs = {for (final i in own) i.entry.ref};
    return [
      ...own,
      for (final r in _c.reports.all)
        if (_c.reports.isStale(r) && !refs.contains(r.id)) _stale(r),
    ];
  }

  /// Its entry is not among the inputs; the id tells them apart.
  TripItem _stale(RoadReport r) => TripItem(
    TripEntry(
      id: -1 - _c.reports.all.indexWhere((x) => x.id == r.id),
      kind: TripKind.works,
      ref: r.id,
      at: r.position,
      bearing: r.bearing,
      when: r.madeAt,
    ),
    const TripWhat.works(),
    r.position,
    weeks: _c.reports.unconfirmed(r).inDays ~/ 7,
  );

  /// [item] as the data says now, null if it is gone.
  TripItem? again(TripItem item) {
    if (item.stale) {
      final r = reportOf(item.entry.ref);
      if (r == null) return null;
      return TripItem(item.entry.copyWith(checked: !_c.reports.isStale(r)), item.what, r.position, weeks: item.weeks);
    }
    final entry = inputs.entries.where((e) => e.id == item.id).firstOrNull;
    return entry == null ? null : resolve(entry);
  }

  /// How many wait to be checked.
  int get open => items().where((i) => !i.checked).length;

  /// Something is there to look at, also if it is answered.
  bool get any => items().isNotEmpty;

  TripItem? resolve(TripEntry e) => switch (e.kind) {
    TripKind.sign => _sign(e),
    TripKind.limit => _limit(e),
    TripKind.town => _town(e),
    TripKind.works => _works(e),
    TripKind.unclear => TripItem(e, const TripWhat.unclear(), e.at),
    TripKind.asked => TripItem(e, TripWhat.limit(e.sign ?? 0), e.at),
    TripKind.gone => TripItem(e, const TripWhat.works(), e.at),
    TripKind.aside => TripItem(e, e.shows ?? const TripWhat.unclear(), e.at),
  };

  RoadSign? signOf(TripEntry e) => _c.game.signs.where((s) => '${s.id}' == e.ref).firstOrNull;

  TripItem? _sign(TripEntry e) {
    final s = signOf(e);
    return s == null ? null : TripItem(e, TripWhat.sign(s.kind), s.at);
  }

  TripItem? _limit(TripEntry e) {
    final open = openOf(e);
    final at = open != null ? open.from : trailOf(e)?.from;
    // Another drive has replaced the stretch: the photo still tells what it was.
    if (open == null && trailOf(e) == null && !(e.checked && e.hasPicture)) return null;
    // The sign stands where it was read, also if its limit begins later.
    return TripItem(e, TripWhat.limit(e.sign ?? 0), e.extra?.begins == null ? at ?? e.at : e.at);
  }

  bool _close(DateTime a, DateTime b) => a.difference(b).abs() <= sameTime;

  /// The stretch still in force that belongs to [e].
  OpenTrail? openOf(TripEntry e) {
    final t = _c.limits.openStretch;
    return t != null && t.sign == e.sign && _close(t.startedAt, e.when) ? t : null;
  }

  OwnTrail? trailOf(TripEntry e) {
    OwnTrail? best;
    var nearest = sameTime;
    for (final t in _c.limits.savedTrails) {
      final apart = t.startedAt.difference(e.when).abs();
      if (t.sign == e.sign && apart <= nearest) (best, nearest) = (t, apart);
    }
    return best;
  }

  TownGate? gateOf(TripEntry e) => _c.limits.townGates
      .where((g) => distanceMeters(g.at, e.at) <= sameGate && g.entering(e.bearing) == e.townStart)
      .firstOrNull;

  TripItem? _town(TripEntry e) {
    final g = gateOf(e);
    return g == null ? null : TripItem(e, TripWhat.town(start: e.townStart), g.at);
  }

  TripItem? _works(TripEntry e) {
    var ref = e.ref;
    if (ref == null) {
      // Noted roadworks become a mark once the way is driven.
      ref = _c.reports.all.where((r) => r.announced && !r.ahead && !r.madeAt.isBefore(e.when)).firstOrNull?.id;
      if (ref == null) {
        return _c.reporter.works.noted == null ? null : TripItem(e, const TripWhat.works(), e.at, noted: true);
      }
    }
    final r = reportOf(ref);
    return r == null ? null : TripItem(e.copyWith(ref: ref), const TripWhat.works(), r.position);
  }

  RoadReport? reportOf(String? id) => _c.reports.all.where((r) => r.id == id).firstOrNull;

  void confirm(TripItem item) =>
      item.stale ? _c.reports.confirm(item.entry.ref!) : inputs.put(item.entry.copyWith(checked: true));

  void confirmAll() {
    for (final i in items()) {
      if (!i.checked && i.plain) confirm(i);
    }
  }

  /// Deletes the data of [item] and the entry, and takes its point.
  Undo delete(TripItem item) {
    final back = remove(item, keepPoint: item.stale);
    if (item.stale) return back;
    inputs.drop(item.id);
    return () {
      back();
      inputs.put(item.entry);
    };
  }

  /// Takes the data of [item] away; [keepPoint] leaves the points alone.
  Undo remove(TripItem item, {required bool keepPoint}) {
    final e = item.entry, game = _c.game;
    final undo = <Undo>[];
    void revoke(String key) {
      if (!keepPoint) undo.addAll([?game.revokeCounted(key, item.at)]);
    }

    switch (e.kind) {
      case TripKind.sign:
        final s = signOf(e);
        if (s == null) break;
        game.discard(s);
        undo.add(() => game.reinstate(s));
        if (!keepPoint && game.scored(s)) {
          game.grant(-1);
          undo.add(game.grant);
        }
      case TripKind.limit:
        if (openOf(e) != null) _c.limits.release();
        final t = trailOf(e);
        if (t != null) undo.add(_drop([t]));
        revoke(e.sign == 0 ? 'limit end' : 'limit ${e.sign}');
      case TripKind.town:
        final gates = _c.limits.townGates, g = gateOf(e);
        if (g == null) break;
        _c.limits.replaceGates([...gates.where((x) => x != g)]);
        undo.add(() => _c.limits.replaceGates(gates));
        undo.add(_drop(_townTrails(g)));
        revoke(e.townStart ? 'town' : 'town end');
      case TripKind.works:
        final r = reportOf(e.ref);
        if (r == null) {
          _c.reporter.works.cancelNote();
          revoke('works ahead');
          break;
        }
        _c.reports.remove(r.id);
        undo.add(() => _c.reports.restore(r));
        if (r.kmh != null) {
          final trails = _c.limits.forgetStretches(r.position, r.kmh!);
          undo.add(() => _c.limits.restoreStretches(trails));
        }
        for (final key in ['works ${r.kmh}', 'works ahead']) {
          revoke(key);
        }
      case TripKind.unclear || TripKind.asked || TripKind.gone || TripKind.aside:
        break;
    }
    return () {
      for (final u in undo.reversed) {
        u();
      }
    };
  }

  Undo _drop(List<OwnTrail> trails) {
    if (trails.isNotEmpty) _c.limits.swapTrails(trails, const []);
    return () {
      if (trails.isNotEmpty) _c.limits.swapTrails(const [], trails);
    };
  }

  /// The stretches of the 50 or the lifting that begin at the border [g].
  List<OwnTrail> _townTrails(TownGate g) => [
    for (final t in _c.limits.savedTrails)
      if ((t.kmh == SpeedWatchTown.townKmh || t.kmh < 0) && t.from != null && distanceMeters(t.from!, g.at) <= sameGate)
        t,
  ];

  /// Where the limit of a sign at [at] begins.
  LatLng startOf(TripEntry e, LatLng at) => switch (e.extra?.begins) {
    null => at,
    final begins => pointAhead(at, e.bearing ?? 0, begins.toDouble()),
  };

  /// The finger put [item] at [to].
  void move(TripItem item, LatLng to) {
    final e = item.entry;
    switch (e.kind) {
      case TripKind.sign:
        final s = signOf(e);
        if (s != null) _c.game.move(s, to, s.bearing);
      case TripKind.limit:
        final open = openOf(e), t = trailOf(e), start = startOf(e, to);
        if (open != null) {
          open.from = start;
        } else if (t != null) {
          // Its plate goes with the sign.
          _c.limits.swapTrails([t], [movedStart(t, start).withPlate(window: t.window, length: t.length)]);
        }
      case TripKind.town:
        final g = gateOf(e);
        if (g == null) break;
        final trails = _townTrails(g);
        _c.limits.replaceGates(withGate([..._c.limits.townGates.where((x) => x != g)], TownGate(to, g.inward)));
        if (trails.isNotEmpty) _c.limits.swapTrails(trails, [for (final t in trails) movedStart(t, to)]);
      case TripKind.works:
        if (e.ref != null) _c.reports.move(e.ref!, to);
      case TripKind.unclear || TripKind.asked || TripKind.gone || TripKind.aside:
        break;
    }
    inputs.put(e.copyWith(at: to));
  }

  /// "Falsch verstanden", or a sign chosen for something unclear: [what]
  /// takes the place of [item].
  void change(TripItem item, TripWhat what) {
    final e = item.entry, game = _c.game;
    final sign = e.kind == TripKind.sign ? signOf(e) : null;
    if (sign != null && what.signKind != null) {
      game.relabel(sign, what.signKind!);
      return inputs.put(e.become(what, ref: e.ref, at: item.at));
    }
    remove(item, keepPoint: true);
    if (e.kind == TripKind.unclear && game.on) game.grant();
    inputs.put(e.become(what, ref: place(what, e, item.at), at: item.at));
  }

  /// Saves [what] at [at] as if it had been put in there on the drive of [e]; gives its id.
  String? place(TripWhat what, TripEntry e, LatLng at) {
    switch (what.kind) {
      case TripKind.sign:
        return '${_c.game.insert(what.signKind!, at, e.bearing).id}';
      case TripKind.limit:
        _c.limits.swapTrails(const [], [_trail(e, at, what.limit!)]);
      case TripKind.town:
        final bearing = e.bearing ?? 0;
        _c.limits.replaceGates(
          withGate(_c.limits.townGates, TownGate(at, what.townStart ? bearing : (bearing + 180) % 360)),
        );
      case TripKind.works:
        return _c.reports.add(ReportKind.roadworks, at, announced: true).id;
      case TripKind.unclear || TripKind.asked || TripKind.gone || TripKind.aside:
        break;
    }
    return null;
  }

  /// A limit as if it had been driven from [at] on, so it shows on the next pass.
  OwnTrail _trail(TripEntry e, LatLng at, int limit) {
    final to = pointAhead(at, e.bearing ?? 0, 100);
    return OwnTrail(
      sign: limit,
      kmh: limit == 0 ? -1 : limit,
      roadClass: _c.limits.roadClassGuessed ? RoadClass.rural : _c.limits.roadClass,
      from: at,
      to: to,
      startedAt: e.when,
      endedAt: e.when,
      path: [at, to],
    );
  }
}
