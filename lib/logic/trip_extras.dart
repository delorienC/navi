import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'sign_extra.dart';
import 'speed_watch.dart';
import 'trip_moves.dart';
import 'trip_inputs.dart';
import 'trip_review.dart';

/// "Ergänzen": what else stands on the post of a sign. It changes the saved sign or limit,
/// so it holds on the next drive.
extension TripExtras on TripReview {
  void complete(TripItem item, SignExtra extra) {
    final before = item.entry.extra, second = extra.second;
    final what = item.what;
    unawaited(inputs.plates.put(what, item.at, item.entry.bearing, extra.elsewhere));
    if (_notHere(item, extra)) {
      if (item.entry.kind != TripKind.aside && item.entry.kind != TripKind.asked) remove(item, keepPoint: true);
      inputs.put(item.entry.become(what, at: item.at, extra: extra, aside: true));
    } else {
      if (item.entry.kind == TripKind.aside) change(item, what); // it is for this road after all
      final now = again(item) ?? item;
      if (now.entry.kind == TripKind.limit) _limit(now, extra);
      final sign = now.entry.kind == TripKind.sign ? signOf(now.entry) : null;
      if (sign != null) controller.game.setPlate(sign, length: extra.length, begins: extra.begins);
      final entry = (again(now) ?? now).entry;
      inputs.put(entry.copyWith(checked: true, extra: extra));
    }
    if (second != null && second != before?.second) _addBelow(item, second);
  }

  /// A limit for wet roads is no limit for all days; the camera asks about it.
  static bool _notHere(TripItem item, SignExtra extra) =>
      extra.arrow != null || extra.lorries || (extra.wet && item.what.limit != null);

  void _limit(TripItem item, SignExtra extra) {
    final e = item.entry.copyWith(extra: extra), start = startOf(e, item.at);
    bool there(LatLng? from) => from != null && distanceMeters(from, start) < 1;
    final open = openOf(e);
    if (open != null) {
      if (!there(open.from)) open.from = start;
      final hours = extra.hours, length = extra.length;
      if (hours != null) controller.limits.setHours(hours);
      if (length != null) controller.limits.setLength(length);
      return;
    }
    final t = trailOf(e);
    if (t == null) return;
    var placed = there(t.from) ? t : movedStart(t, start);
    if (placed.path.length < 2) {
      // It begins behind the end of what was saved.
      final end = pointAhead(start, e.bearing ?? 0, 100);
      placed = placed.copyWith(to: end, path: [start, end]);
    }
    controller.limits.swapTrails([t], [placed.withPlate(window: extra.hours, length: extra.length)]);
  }

  /// The sign below gets an entry of its own, which can be deleted there.
  void _addBelow(TripItem item, TripWhat second) {
    final e = item.entry, at = item.at;
    inputs.addChecked(
      TripEntry(
        id: e.id,
        kind: second.kind,
        at: at,
        bearing: e.bearing,
        when: e.when,
        ref: place(second, e, at),
        sign: second.limit,
        townStart: second.townStart,
        tapped: true,
        checked: true,
        way: e.way,
      ),
    );
  }
}
