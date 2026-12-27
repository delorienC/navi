import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/speed_limit.dart';
import 'road_report.dart';
import 'time_window.dart';

/// What the driver entered that differs from the map. A jam and the lifting
/// of a limit are not listed: they pass.
enum NoteKind { speed, roadworks, roadworksGone, closure }

/// One place on the list after the drive. It lives in memory only, until the
/// driver has answered the list.
class DriveNote {
  final String id;
  final NoteKind kind;
  final LatLng position;
  final DateTime time;

  /// Speed: the limit the driver set and the one of the map (null: no limit).
  final int? ownKmh;
  final int? mapKmh;

  /// Speed: the hours in which the own limit holds, null: always.
  final TimeWindow? window;

  /// Roadworks: the limit the driver gave and whether the driver ended them.
  final int? kmh;
  final bool ended;

  /// Speed: driving the stretch replaced older entries of the driver.
  final bool replaced;

  const DriveNote({
    required this.id,
    required this.kind,
    required this.position,
    required this.time,
    this.ownKmh,
    this.mapKmh,
    this.window,
    this.kmh,
    this.ended = false,
    this.replaced = false,
  });

  DriveNote asReplaced() => DriveNote(
    id: id,
    kind: kind,
    position: position,
    time: time,
    ownKmh: ownKmh,
    mapKmh: mapKmh,
    window: window,
    replaced: true,
  );
}

/// Two entries of one kind closer than this are one place.
const noteSamePlace = 50.0;

/// What the driver entered during one drive and may send to OpenStreetMap.
class DriveNotes {
  final _notes = <DriveNote>[];
  int _counter = 0;

  /// The places in the order driven.
  List<DriveNote> get list => List.unmodifiable(_notes..sort((a, b) => a.time.compareTo(b.time)));

  bool get isEmpty => _notes.isEmpty;

  /// The driver set the limit [own] where the map says [map]. Only a value
  /// that differs from a known map value counts: a map without data and a
  /// conditional value say nothing, and an own "no limit" has no number.
  void addOwnLimit(LatLng at, SpeedLimit own, SpeedLimit map, DateTime time, [TimeWindow? window]) {
    final kmh = own.kind == SpeedLimitKind.value ? own.kmh : null;
    if (kmh == null) return;
    final int? mapKmh;
    if (map.conditional || map.kind == SpeedLimitKind.unknown) {
      return;
    } else if (map.kind == SpeedLimitKind.none) {
      mapKmh = null;
    } else {
      mapKmh = map.kmh;
      if (mapKmh == kmh && window == null) {
        // The driver now agrees with the map: an earlier entry here is void.
        _notes.removeWhere((n) => n.kind == NoteKind.speed && distanceMeters(n.position, at) < noteSamePlace);
        return;
      }
    }
    _put(
      DriveNote(
        id: 's${_counter++}',
        kind: NoteKind.speed,
        position: at,
        time: time,
        ownKmh: kmh,
        mapKmh: mapKmh,
        window: window,
      ),
    );
  }

  /// Takes up the reports made since [since]: roadworks and closures, with
  /// their latest limit and end. Reports that are gone are not removed here,
  /// see [forgetReport].
  void syncReports(Iterable<RoadReport> reports, {required DateTime since}) {
    for (final r in reports) {
      if (r.kind == ReportKind.jam || r.announced || r.madeAt.isBefore(since)) continue;
      _put(
        DriveNote(
          id: 'r${r.id}',
          kind: r.kind == ReportKind.closure ? NoteKind.closure : NoteKind.roadworks,
          position: r.position,
          time: r.madeAt,
          kmh: r.kmh,
          ended: r.end != null,
        ),
      );
    }
  }

  /// The driver took a report back: it is not listed.
  void forgetReport(String reportId) => _notes.removeWhere((n) => n.id == 'r$reportId');

  bool hasReport(String reportId) => _notes.any((n) => n.id == 'r$reportId');

  /// The driver said the roadworks [reportId] at [at] are gone. Only what the
  /// driver saw counts: not an announced spot, and not roadworks entered on
  /// this drive (taking those back voids their own entry).
  void addGone(String reportId, bool announced, LatLng at, DateTime time) {
    if (announced || hasReport(reportId)) return;
    _put(DriveNote(id: 'g$reportId', kind: NoteKind.roadworksGone, position: at, time: time));
  }

  void forgetGone(String reportId) => _notes.removeWhere((n) => n.id == 'g$reportId');

  /// Driving the stretch of the latest own limit [kmh] replaced older entries:
  /// the same entry now says so, it is not a second one.
  void markReplaced(int kmh) {
    final i = _notes.lastIndexWhere((n) => n.kind == NoteKind.speed && n.ownKmh == kmh);
    if (i >= 0) _notes[i] = _notes[i].asReplaced();
  }

  /// The driver switched the own limit off: the latest limit entered is taken back.
  void forgetLastSpeed() {
    final speeds = _notes.where((n) => n.kind == NoteKind.speed).toList()..sort((a, b) => a.time.compareTo(b.time));
    if (speeds.isNotEmpty) _notes.remove(speeds.last);
  }

  void clear() => _notes.clear();

  /// Replaces the same entry or, within [noteSamePlace], the one of the same
  /// kind; the newest entry wins.
  void _put(DriveNote note) {
    _notes.removeWhere(
      (n) => n.id == note.id || (n.kind == note.kind && distanceMeters(n.position, note.position) < noteSamePlace),
    );
    _notes.add(note);
  }
}
