import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/car_glide.dart';
import '../logic/drive_camera.dart';
import '../logic/map_view.dart';
import '../logic/navi_controller.dart';
import 'user_marker.dart';

/// Runs [CarGlide] with the screen while driving and tells its listeners each
/// new pose. It rests while the car stands and when no fix comes.
class DriveGlide extends ChangeNotifier {
  /// About 30 pictures a second: smooth, and half the work for the phone.
  static const _picture = Duration(milliseconds: 30);

  final _glide = CarGlide();
  late final Ticker _ticker;
  Duration _start = Duration.zero, _now = Duration.zero, _shown = Duration.zero;
  LatLng? _fix;

  /// Where the map was when it began to go back to the car, and since when.
  (MapCamera, Duration)? _from;
  static const _back = Duration(milliseconds: 600);

  DriveGlide(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  /// Where to show the car; null while not driving.
  CarPose? get pose => _glide.pose(_now);

  /// Takes the state of [c] if it holds a new fix. [zoom] is asked for then.
  void feed(NaviController c, {required bool driving, required double zoom, double? bearing, bool jump = false}) {
    final me = c.me;
    if (!driving || me == null) {
      if (_glide.hasFix) stop();
      return;
    }
    final nav = c.nav;
    final on = c.navigating && nav != null && !nav.offRoute && !nav.beside;
    _fix = me;
    _glide.fix(_now, on ? nav.snappedPosition : me,
        bearing: driveBearing(heading: c.heading ?? bearing, routeBearing: nav?.routeBearing, onRoute: on) ?? 0,
        speed: nav?.arrived ?? false ? 0 : c.speed,
        zoom: zoom,
        route: on ? c.engine?.route : null,
        along: c.along,
        jump: jump);
    if (!jump && !_ticker.isActive && !_glide.still(_now + const Duration(microseconds: 1))) {
      _start = _now;
      _ticker.start();
    }
  }

  /// Whether [c] has a fix that was not fed yet.
  bool isNew(NaviController c) => !identical(c.me, _fix);

  /// From now on [place] leads softly from [camera] to the car.
  void easeFrom(MapCamera camera) {
    _from = (camera, _now);
    if (_ticker.isActive) return;
    _start = _now;
    _ticker.start();
  }

  void stop() {
    _from = null;
    _ticker.stop();
    _glide.clear();
    _fix = null;
  }

  void _tick(Duration elapsed) {
    _now = _start + elapsed;
    if (_now - _shown < _picture) return;
    _shown = _now;
    if (_from case (_, final since) when _now - since >= _back) _from = null;
    if (_from == null && _glide.still(_now)) _ticker.stop();
    notifyListeners();
  }

  /// Puts [map] where the car is shown now, the arrow [shift] below the middle.
  void place(MapController map, MapOrientation orientation, double shift) {
    final car = pose;
    if (car == null) return;
    final to = driveCamera(me: car.at, zoom: car.zoom, bearing: mapBearing(orientation, car.bearing), shift: shift);
    final from = _from;
    if (from == null) {
      map.moveAndRotate(to.center, to.zoom, to.rotation);
      return;
    }
    final (old, since) = from;
    final t = Curves.easeInOut.transform(((_now - since).inMicroseconds / _back.inMicroseconds).clamp(0.0, 1.0));
    double way(double a, double b) => a + (b - a) * t;
    final turn = (to.rotation - old.rotation + 540) % 360 - 180; // the shorter way round
    map.moveAndRotate(
        LatLng(way(old.center.latitude, to.center.latitude), way(old.center.longitude, to.center.longitude)),
        way(old.zoom, to.zoom),
        old.rotation + turn * t);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// The own position on the map, moving with [glide] while driving.
class CarLayer extends StatelessWidget {
  final DriveGlide? glide;
  final LatLng? me;
  final double? heading;
  final bool navigating;
  const CarLayer({super.key, required this.glide, required this.me, required this.heading, required this.navigating});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([glide]),
        builder: (_, _) {
          final pose = glide?.pose;
          final at = pose?.at ?? me;
          final size = heading != null ? 34.0 : 22.0;
          return MarkerLayer(markers: [
            if (at != null)
              Marker(
                point: at,
                width: size,
                height: size,
                child: UserMarker(heading: heading == null ? null : pose?.bearing ?? heading, navigating: navigating),
              ),
          ]);
        },
      );
}
