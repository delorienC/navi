import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/caution_watch.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_road.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_level.dart';
import 'package:navi/models.dart';
import 'package:navi/services/accident_spots.dart';
import 'package:navi/texts_caution.dart';

import 'support/accident_file.dart';
import 'support/known_roads.dart';
import 'support/north_drive.dart';

/// The hint to be especially careful, in a free drive due north at 72 km/h.
void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => AccidentSpots.instance = AccidentSpots());

  void drive(
    List<LatLng> places,
    void Function(NaviController c, NorthDrive d, List<String> Function() said) body, {
    TravelMode mode = TravelMode.car,
  }) {
    AccidentSpots.instance = accidentSpots(places);
    northDrive((c, d, a) {
      c.plan.mode = mode;
      body(
        c,
        d,
        () => [
          for (final s in d.voice.said)
            if (s.contains('Unfälle')) s,
        ],
      );
    });
  }

  test('shown and said once, about ten seconds before the place, until its end', () {
    drive([NorthDrive.at(1500)], (c, d, said) {
      d.to(1280);
      expect(c.ahead.caution.hint, isNull);
      expect(said(), isEmpty);
      d.to(1340);
      expect(c.ahead.caution.hint!.shownMeters, 160);
      expect(said(), ['In 200 Metern gab es viele Unfälle. Sei dort besonders vorsichtig.']);
      d.to(1540);
      expect(c.ahead.caution.hint!.shownMeters, isNull, reason: 'in the middle of it');
      d.to(1580);
      expect(c.ahead.caution.hint, isNull);
      expect(said(), hasLength(1));
    });
  });

  test('one fix off the road ends neither the hint nor its words; more do', () {
    drive([NorthDrive.at(1500)], (c, d, said) {
      void aside() => c.applyPosition(
        LatLng(NorthDrive.at(1340).latitude, 10.002),
        speed: 20,
        accuracy: 5,
        heading: 90,
        time: d.now = d.now.add(const Duration(seconds: 1)),
      );
      d.to(1340);
      expect(c.ahead.caution.hint, isNotNull);
      aside();
      expect(c.way.ahead(NorthDrive.at(1500), null), closeTo(160, 2), reason: 'the car stays on its road');
      expect(c.ahead.caution.hint, isNotNull);
      d.to(1380);
      expect(c.ahead.caution.hint!.shownMeters, 120);
      for (var i = 1; i < OwnRoad.leaves + CautionWatch.patience; i++) {
        aside();
      }
      expect(c.way.ahead(NorthDrive.at(1500), null), isNull, reason: 'the way is not known now');
      expect(c.ahead.caution.hint, isNotNull);
      for (var i = 0; i < 2; i++) {
        aside();
      }
      expect(c.ahead.caution.hint, isNull);
      expect(said(), hasLength(1));
    });
  });

  test('a place beside the road is none', () {
    drive([LatLng(NorthDrive.at(1500).latitude, 10.001)], (c, d, said) {
      d.to(1700);
      expect(said(), isEmpty);
    });
  });

  test('it comes seldom: three minutes rest, then again', () {
    // 20 m a second: 1500 and 2500 are 50 s apart, 5500 is 200 s after the first.
    drive(
      [
        for (final m in const [1500.0, 2500.0, 5500.0]) NorthDrive.at(m),
      ],
      (c, d, said) {
        d.to(3000);
        expect(said(), hasLength(1));
        d.to(5600);
        expect(said(), hasLength(2));
      },
    );
  });

  test('switched off: neither shown nor said', () {
    drive([NorthDrive.at(1500)], (c, d, said) {
      c.ahead.caution.on = false;
      d.to(1400);
      expect(c.ahead.caution.hint, isNull);
      expect(said(), isEmpty);
    });
  });

  test('sound off: shown, not said', () {
    drive([NorthDrive.at(1500)], (c, d, said) {
      c.prefs.voiceLevel = VoiceLevel.off;
      d.to(1400);
      expect(c.ahead.caution.hint, isNotNull);
      expect(said(), isEmpty);
    });
  });

  test('not on foot or by bike', () {
    drive([NorthDrive.at(1500)], (c, d, said) {
      d.to(1400);
      expect(c.ahead.caution.hint, isNull);
    }, mode: TravelMode.bike);
  });

  group('a limit that falls', () {
    final now = DateTime(2026, 12, 29, 12);
    AheadHint limit(int? from, int kmh, {String key = 'a', double meters = 200}) =>
        AheadHint(AheadSpot(key, AheadKind.limit, 1000, kmh: kmh, from: from), meters);
    bool strong(AheadHint h, double kmh) =>
        (CautionWatch(accidentSpots([]))..noteLimits([h], kmh / 3.6, now)).isStrong(h);

    test('counts from 40 km/h less on, for a car that is too fast', () {
      expect(strong(limit(100, 60), 100), isTrue);
      expect(strong(limit(100, 70), 100), isFalse);
      expect(strong(limit(100, 60), 60), isFalse);
      expect(strong(limit(null, 60), 100), isFalse, reason: 'the limit before is not known');
    });

    test('stays one while the car brakes, and takes the place of the normal sentence', () {
      final w = CautionWatch(accidentSpots([]))..noteLimits([limit(100, 60)], 28, now);
      final h = limit(100, 60, meters: 100);
      w.noteLimits([h], 15, now);
      expect(w.isStrong(h), isTrue);
      expect(w.spoken(h), 'Besonders vorsichtig. Höchstens 60 in 100 Metern.');
      w.on = false;
      expect(w.spoken(h), 'Höchstens 60 in 100 Metern');
    });

    test('it comes seldom: within three minutes the next one is a normal hint', () {
      final w = CautionWatch(accidentSpots([]))..noteLimits([limit(100, 60)], 28, now);
      final next = limit(100, 50, key: 'b'), later = limit(100, 50, key: 'c');
      w.noteLimits([next], 28, now.add(const Duration(minutes: 2)));
      expect(w.isStrong(next), isFalse);
      w.noteLimits([later], 28, now.add(const Duration(minutes: 4)));
      expect(w.isStrong(later), isTrue);
    });
  });

  test('the choice is kept; on without one', () {
    expect(MapViewSettings.decode(null).caution, isTrue);
    expect(MapViewSettings.decode(const MapViewSettings(caution: false).encode()).caution, isFalse);
  });

  test('no announcement is a command for the microphone', () {
    for (final s in [CautionTexts.spoken(200), CautionTexts.spokenLimit(60, 200)]) {
      expect(parseVoiceCommand(s), isNull, reason: s);
      expect(severalCommands(s), anyOf(isNull, isEmpty), reason: s);
    }
  });
}
