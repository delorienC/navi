import 'package:fake_async/fake_async.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_speech.dart';
import 'fakes.dart';

const _metre = 1 / 111195.0;

/// A free drive due north from 50 N, 10 E.
class NorthDrive {
  late final NaviController c;
  final FakeAsync _async;
  final TestVoice voice;
  final speech = FakeSpeech();
  DateTime now = DateTime(2026, 5, 4, 12);
  double _at = 0;
  double speed = 20;

  NorthDrive._(this._async, this.voice, NaviController Function(NorthDrive d) make) {
    c = make(this);
  }

  static LatLng at(double m) => LatLng(50 + m * _metre, 10);

  /// Metres driven so far.
  double get driven => _at;

  void _fix(double ms) {
    now = now.add(const Duration(seconds: 1));
    c.applyPosition(at(_at), speed: ms, accuracy: 5, heading: 0, time: now);
    _async.elapse(const Duration(seconds: 1));
  }

  void to(double m) {
    while (_at < m) {
      _at += speed;
      _fix(speed);
    }
  }

  /// Stands until the free drive ends.
  void park() {
    for (var i = 0; i < 5; i++) {
      now = now.add(const Duration(minutes: 1));
      _fix(0);
    }
  }

  /// The next drive on the same road.
  void restart() {
    now = now.add(const Duration(hours: 5));
    _at = -400;
    to(0);
  }
}

/// Runs [body] in a free drive that has begun, with the game mode on.
void northDrive(
  void Function(NaviController c, NorthDrive d, FakeAsync a) body, {
  OverpassService? overpass,
  StorageService Function()? storage,
}) {
  SharedPreferences.setMockInitialValues({});
  fakeAsync((async) {
    final voice = TestVoice();
    final d = NorthDrive._(
      async,
      voice,
      (d) => NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        storage: storage?.call() ?? StorageService(),
        voice: voice,
        speech: d.speech,
        keepAwake: TestKeepAwake(),
        overpass: overpass ?? OverpassService(client: MockClient((_) async => jsonResponse({'elements': []}))),
        now: () => d.now,
      ),
    );
    d.c.game.setOn(true);
    async.flushMicrotasks();
    d.to(400);
    body(d.c, d, async);
    d.c.dispose();
    async.flushTimers();
  });
}
