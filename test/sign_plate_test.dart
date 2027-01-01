import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/seen_signs.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';

SignPlate plate(PlateKind kind, [int value = 0]) => (kind: kind, value: value);

void main() {
  test('the reader, the phone and the app count the same numbers per sign', () {
    int number(String file, String name) =>
        int.parse(RegExp('$name = (\\d+)').firstMatch(File(file).readAsStringSync())![1]!);
    const main = 'android/app/src/main';
    final reader = number('$main/cpp/sign_reader.h', 'kNaviLook');
    const kotlin = '$main/kotlin/io/github/delorienc/navi/SignReader.kt';
    expect(number(kotlin, 'LOOK'), reader);
    expect(number(kotlin, 'SIGHT'), number('$main/cpp/sign_reader.h', 'kNaviSight'));
    expect(number('$main/cpp/sign_reader.h', 'kNaviCutWide'), SignPictures.width);
    expect(number('$main/cpp/sign_reader.h', 'kNaviCutTall'), SignPictures.height);
    expect(number('lib/services/sign_reader/sign_reader.dart', '_perLook'), reader);
  });

  const limit = (kmh: 80, sign: null), works = (kmh: null, sign: SeenSign.roadworks);
  const ban = (kmh: null, sign: SeenSign.noOvertaking);
  final twoKm = plate(PlateKind.length, 2000), inTwoKm = plate(PlateKind.distance, 2000);
  final night = plate(PlateKind.hours, 2206);

  test('the numbers of the reader', () {
    expect(plateFrom(-1), isNull);
    expect(plateFrom(0), plate(PlateKind.none));
    expect(plateFrom(102000), twoKm);
    expect(plateFrom(302206), night);
    expect(plateFrom(600000), plate(PlateKind.other));
    expect(plateFrom(700000), plate(PlateKind.left));
    expect(plateFrom(800000), plate(PlateKind.right));
    expect(plateFrom(900000), isNull);
  });

  test('what the driver would say at a sign with a plate', () {
    List<VoiceCommand> say(({int? kmh, SeenSign? sign}) what, SignPlate? p) =>
        commandsFor(what, plate: p, inRoadworks: false);
    expect(say(limit, twoKm), [const Lasting(SetLimit(80), 2000)]);
    expect(say(limit, inTwoKm), [const Advance(SetLimit(80), 2000)]);
    expect(say(limit, night), [const SetLimit(80, TimeWindow(22 * 60, 6 * 60))]);
    expect(say(works, plate(PlateKind.distance, 200)), [const RoadworksAhead(200)]);
    expect(say(works, twoKm), [const StartRoadworks(null, 2000)]);
    expect(
      '${say(ban, twoKm)}',
      '${[
        const Lasting(ReportSigns([SignKind.noOvertaking]), 2000),
      ]}',
    );
    expect(say(limit, plate(PlateKind.lorries)), isEmpty);
    for (final p in [null, plate(PlateKind.other)]) {
      expect(say(limit, p), [const SetLimit(80)]);
    }
  });

  test('the name tells it, too', () {
    expect(seenName(limit, twoKm), 'Tempo 80 für 2 km');
    expect(seenName(limit, inTwoKm), 'Tempo 80 in 2 km');
    expect(seenName(limit, night), 'Tempo 80, 22–6 Uhr');
    expect(seenName(works, plate(PlateKind.distance, 200)), 'Baustelle in 200 m');
    expect(seenName(limit, plate(PlateKind.other)), 'Tempo 80');
  });

  test('midnight and hours that are none', () {
    expect(hoursOf(plate(PlateKind.hours, 2024)), const TimeWindow(20 * 60, 0));
    expect(hoursOf(plate(PlateKind.hours, 24)), isNull, reason: '0 to 24 is always');
    expect(hoursOf(twoKm), isNull);
  });

  group('several pictures', () {
    SignPlate? best(List<(SignPlate, double, double)> seen) {
      final votes = PlateVotes();
      for (final (p, sure, px) in seen) {
        votes.add(p, sure, px);
      }
      return votes.best;
    }

    final none = plate(PlateKind.none), other = plate(PlateKind.other);

    test('two clear ones agree', () => expect(best([(twoKm, .95, 90), (twoKm, .9, 120)]), twoKm));
    test('one alone is not enough', () => expect(best([(twoKm, .99, 200)]), isNull));
    test('no plate', () => expect(best([(none, .99, 90), (none, .99, 100), (twoKm, .6, 60)]), isNull));
    test('near ones count more than far ones', () {
      expect(best([(none, .9, 40), (other, .6, 44), (twoKm, .95, 90), (twoKm, .95, 130)]), twoKm);
    });
    test('two of a slow camera, not quite near', () => expect(best([(twoKm, .95, 48), (twoKm, .9, 62)]), twoKm));
    test('not read from far away does not speak against it', () {
      final far = [
        for (final px in [40.0, 44.0, 50.0]) (none, .99, px),
      ];
      expect(best([...far, (other, .7, 56), (twoKm, .9, 64), (twoKm, .95, 80)]), twoKm);
    });
    test('words, misread twice, stay words', () {
      expect(best([for (var i = 0; i < 6; i++) (other, .95, 80), (twoKm, .6, 80), (twoKm, .65, 80)]), isNull);
    });
    test('they disagree', () {
      expect(best([(twoKm, .95, 90), (inTwoKm, .95, 90), (twoKm, .9, 90), (inTwoKm, .9, 90)]), isNull);
    });
  });
}
