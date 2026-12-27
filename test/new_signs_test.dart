import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/sentence_collector.dart';
import 'package:navi/logic/voice_command.dart';

/// The signs added on 2026-12-23 and the limit for an exit, as they are said.
void main() {
  VoiceCommand? p(String s) => parseVoiceCommand(s);

  test('the new signs by every way to say them', () {
    const said = {
      'Schleudergefahr': SignKind.skid,
      'Achtung Gefahr': SignKind.danger,
      'Schild Fußgänger': SignKind.pedestrians,
      'verengte Fahrbahn': SignKind.narrow,
      'rechts verengte Fahrbahn': SignKind.narrowRight,
      'Engstelle links': SignKind.narrowLeft,
      'Rechtskurve': SignKind.curveRight,
      'Kurve links': SignKind.curveLeft,
      'Doppelkurve': SignKind.doubleCurveRight,
      'Doppelkurve links': SignKind.doubleCurveLeft,
      'Stauende': SignKind.jamDanger,
      'Schild Stau': SignKind.jamDanger,
      'Grünpfeil': SignKind.greenArrow,
      'Pfeil links': SignKind.plateLeft,
      'Gefahr rechts': SignKind.plateDangerRight,
      'Rollsplitt': SignKind.plateChippings,
      'Splitt': SignKind.chippings,
      'Parkscheibe': SignKind.parkingDisc,
      'Parkscheibe 2 Stunden': SignKind.parkingDisc2h,
      'Wendeverbot': SignKind.noUTurn,
      'Bodenwellen': SignKind.unevenRoad,
    };
    said.forEach((s, kind) => expect(p(s), ReportSigns([kind]), reason: s));
  });

  test('"Stau" alone still reports the jam', () {
    expect(p('Stau'), isNotNull);
    expect(p('Stau'), isNot(isA<ReportSigns>()));
  });

  test('two signs in a row are not torn apart by a longer name', () {
    expect(p('Schild Kurve, rechts vor links'), const ReportSigns([SignKind.curve, SignKind.rightBeforeLeft]));
    expect(p('Kurve rechts, Steinschlag'), const ReportSigns([SignKind.curveRight, SignKind.rockfall]));
  });

  test('with metres: a stretch, or how far ahead', () {
    expect(p('Steinschlag 2 km'), const Lasting(ReportSigns([SignKind.rockfall]), 2000));
    expect(p('Grünpfeil 100 Meter'), const Advance(ReportSigns([SignKind.greenArrow]), 100));
  });

  test('the limit for the exit', () {
    for (final s in [
      'Tempo 60 rechts',
      'Ausfahrt 60',
      'Tempo 60 Ausfahrt',
      'Ausfahrt Tempo 60',
      'Abfahrt rechts 60',
      'Tempo sechzig nach rechts',
    ]) {
      expect(p(s), const ExitLimit(60), reason: s);
    }
    expect(p('Tempo 60 links'), const ExitLimit(60, left: true));
  });

  test('no exit: other things to the right, no limit, talk', () {
    for (final s in [
      'Tempo 60 rechts vor links',
      'Tempo 60',
      'Ausfahrt',
      'Ausfahrt 7',
      'Ausfahrt 63',
      'die Ausfahrt 60 war gestern gesperrt',
      'rechts',
      'Kurve rechts',
    ]) {
      expect(p(s), isNot(isA<ExitLimit>()), reason: s);
    }
  });

  test('a pause before "rechts" gives the whole sentence', () {
    final c = SentenceCollector();
    c.result('Tempo 60', isFinal: false);
    c.settled();
    c.result('Tempo 60 rechts', isFinal: false);
    expect(c.settled(), 'Tempo 60 rechts');
  });
}
