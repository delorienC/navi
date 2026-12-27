import '../traffic_models.dart';

/// Two reports this close along the route (m) or overlapping belong together.
const accidentJamGap = 500.0;

/// An accident on the route, with the jam it causes if there is one.
class AccidentJam {
  /// The report that names the accident.
  final RouteTrafficEvent accident;

  /// The jam that goes with it: the same report or a neighbouring one.
  final RouteTrafficEvent? jam;

  const AccidentJam(this.accident, this.jam);

  bool get hasJam => jam != null;

  /// Metres along the route where the accident or its jam begins and ends.
  double get alongStart => jam == null
      ? accident.alongStart
      : (accident.alongStart < jam!.alongStart ? accident.alongStart : jam!.alongStart);

  double get alongEnd =>
      jam == null ? accident.alongEnd : (accident.alongEnd > jam!.alongEnd ? accident.alongEnd : jam!.alongEnd);

  /// Stays the same for the same accident, so it is dealt with once.
  String get key => accident.event.id;
}

/// The accidents among [events] (sorted along the route, as the report gives
/// them): a report that is a jam and names an accident, or an accident report
/// with a jam report that overlaps it or lies right next to it. Reports run
/// the same way as the route already, so opposite lanes are not mixed up.
List<AccidentJam> accidentJams(List<RouteTrafficEvent> events) {
  final jams = [
    for (final e in events)
      if (e.event.kind == TrafficKind.jam) e,
  ];
  final out = <AccidentJam>[];
  for (final e in events) {
    if (!e.event.accident) continue;
    if (e.event.kind == TrafficKind.jam) {
      out.add(AccidentJam(e, e));
      continue;
    }
    RouteTrafficEvent? near;
    for (final j in jams) {
      if (j.event.id == e.event.id) continue;
      final apart = j.alongStart > e.alongEnd
          ? j.alongStart - e.alongEnd
          : e.alongStart > j.alongEnd
          ? e.alongStart - j.alongEnd
          : 0.0;
      if (apart <= accidentJamGap && (near == null || j.alongStart < near.alongStart)) near = j;
    }
    out.add(AccidentJam(e, near));
  }
  return out;
}
