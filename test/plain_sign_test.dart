import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';

/// Signs said as they stand on the road: without "Schild", with metres and
/// kilometres.
void main() {
  VoiceCommand? p(String s) => parseVoiceCommand(s);

  test('every name counts alone, but never inside talk', () {
    for (final kind in SignKind.values) {
      if (kind == SignKind.trafficLight) continue; // "Schild Ampel"
      final name = kind.words.first;
      expect(p(name), ReportSigns([kind]), reason: name);
      if (kind == SignKind.digitalSign) continue;
      for (final talk in ['da ist $name', '$name war gestern schlimm', 'ich mag $name nicht', 'die $name']) {
        expect(p(talk), isNull, reason: talk);
      }
    }
  });

  test('sentences of the drives that were not understood', () {
    expect(severalCommands('Tempo 60 Überholverbot'), const [
      SetLimit(60),
      ReportSigns([SignKind.noOvertaking]),
    ]);
    for (final s in ['Schild Überholverbot aufgehoben', 'Überholverbot aufgehoben', 'Überholverbot zu Ende']) {
      expect(p(s), const ReportSigns([SignKind.noOvertakingEnd]), reason: s);
    }
    expect(p('Vorfahrt achten'), const ReportSigns([SignKind.giveWay]));
    expect(p('Baustelle voraus in 90 m'), const RoadworksAhead(90));
  });

  test('a stretch in metres and kilometres', () {
    for (final s in [
      'Tempo 30 für 50 Meter',
      'Tempo 30 für 50 m',
      'Tempo 30 auf 50m',
      'Tempo 30, 50 Meter',
      'Tempo 30 noch 50 Meter',
      'Tempo 30 auf den nächsten 50 Metern',
      'Tempo 30 50 Meter lang',
    ]) {
      expect(p(s), const Lasting(SetLimit(30), 50), reason: s);
    }
    expect(p('Überholverbot 2 km'), const Lasting(ReportSigns([SignKind.noOvertaking]), 2000));
    expect(p('Überholverbot für Lkw 3 km'), const Lasting(ReportSigns([SignKind.noOvertakingTrucks]), 3000));
    expect(p('Überholverbot für Lkw aufgehoben'), const ReportSigns([SignKind.noOvertakingTrucksEnd]));
  });

  test('a sign that stands at one place: the metres are how far ahead it is', () {
    expect(p('Stopp 100 Meter'), const Advance(ReportSigns([SignKind.stop]), 100));
    expect(p('Vorfahrt achten 150 m'), const Advance(ReportSigns([SignKind.giveWay]), 150));
    expect(p('Stopp minus 100 Meter'), const SetBack(ReportSigns([SignKind.stop]), 100));
  });

  test('the end of a limit is not the limit', () {
    expect(p('Ende Tempo 30'), const LiftLimit());
    expect(p('Tempo 30 Ende'), const LiftLimit());
    expect(p('Tempo 80 aufgehoben'), const LiftLimit());
    expect(p('Tempo 30'), const SetLimit(30));
    expect(p('Ende Zone 30'), const ReportSigns([SignKind.zone30End]));
  });

  test('a pause inside the name gives the whole name again', () {
    String? after(String first, String then) {
      final c = SentenceCollector();
      c.result(first, isFinal: false);
      c.settled();
      c.result(then, isFinal: false);
      return c.settled();
    }

    expect(after('Vorfahrt', 'Vorfahrt achten'), 'Vorfahrt achten');
    expect(after('Überholverbot', 'Überholverbot aufgehoben'), 'Überholverbot aufgehoben');
    expect(after('Kurve', 'Kurve Schild Stopp'), 'Schild Stopp');
    expect(after('Kurve', 'Kurve Tempo 60'), 'Tempo 60');
  });
}
