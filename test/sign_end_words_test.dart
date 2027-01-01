import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_command.dart';

void main() {
  test('the end of a sign in one word, with "der" and as "Aufhebung"', () {
    const said = {
      'Autobahnende': SignKind.motorwayEnd,
      'Ende der Autobahn': SignKind.motorwayEnd,
      'Schild Autobahnende': SignKind.motorwayEnd,
      'Aufhebung Autobahn': SignKind.motorwayEnd,
      'Kraftfahrstraßenende': SignKind.motorRoadEnd,
      'Ende der Kraftfahrstraße': SignKind.motorRoadEnd,
      'Ende der Vorfahrtsstraße': SignKind.priorityRoadEnd,
      'Aufhebung der Vorfahrtsstraße': SignKind.priorityRoadEnd,
      'Ende des Überholverbots': SignKind.noOvertakingEnd,
      'Autobahn': SignKind.motorway,
      'Stauende': SignKind.jamDanger, // a sign of its own
    };
    for (final MapEntry(:key, :value) in said.entries) {
      expect(parseVoiceCommand(key), ReportSigns([value]), reason: key);
    }
    expect(parseVoiceCommand('Autobahnende in 500 m'), const Advance(ReportSigns([SignKind.motorwayEnd]), 500));
    expect(parseVoiceCommand('Autobahnende minus 20'), const SetBack(ReportSigns([SignKind.motorwayEnd]), 20));
    expect(hasCommandWord('Autobahnende am'), isTrue, reason: 'the other readings are worth a look');
  });

  test('sign 282 in the words drivers use; one limit alone is still only the limit', () {
    for (final s in [
      'Ende aller Streckenverbote',
      'Ende aller Verbote',
      'alle Verbote aufgehoben',
      'alles aufgehoben',
      'Schild alles aufgehoben',
    ]) {
      expect(parseVoiceCommand(s), const ReportSigns([SignKind.allEnd]), reason: s);
    }
    expect(parseVoiceCommand('Tempo 60 aufgehoben'), const LiftLimit());
    expect(parseVoiceCommand('Aufhebung Tempo 60'), const LiftLimit());
    expect(severalCommands('Ende aller Verbote Tempo 70'), const [
      ReportSigns([SignKind.allEnd]),
      SetLimit(70),
    ], reason: 'the 70 comes after the end');
  });

  test('"kein Tempo 50" deletes the old limit, never sets it', () {
    for (final s in ['kein Tempo 50', 'hier ist kein Tempo 50', 'kein Tempolimit 50 mehr']) {
      expect(parseVoiceCommand(s), const RemoveLimit(50), reason: s);
    }
    expect(parseVoiceCommand('Tempo 50'), const SetLimit(50));
    expect(parseVoiceCommand('Tempo 80 Uhrzeit 6 bis 22'), const SetLimit(80, TimeWindow(360, 1320)));
  });
}
