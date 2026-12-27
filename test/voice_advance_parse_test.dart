import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/voice_command.dart';

void main() {
  VoiceCommand? p(String s) => parseVoiceCommand(s);

  test('a limit in N metres, with and without the word Tempo', () {
    expect(p('Tempo 70 in 300 Metern'), const Advance(SetLimit(70), 300));
    expect(p('70 in 30 Meter'), const Advance(SetLimit(70), 30));
    expect(p('Tempolimit 50 in 1,5 Kilometern'), const Advance(SetLimit(50), 1500));
  });

  test('signs ahead, with and without a distance', () {
    expect(p('Stoppschild in 200 Metern'), const Advance(ReportSigns([SignKind.stop]), 200));
    expect(p('Ampel voraus'), const Advance(ReportSigns([SignKind.trafficLightHere]), null));
    expect(p('Ampel, Kreuzung voraus'), const Advance(ReportSigns([SignKind.trafficLightHere]), null));
    expect(p('Ampel 200 Meter voraus'), const Advance(ReportSigns([SignKind.trafficLightHere]), 200));
  });

  test('roadworks 1500 m ahead, also when "minus" was heard', () {
    expect(p('Baustelle in 1500 Meter'), const RoadworksAhead(1500));
    expect(p('Baustelle minus 1500 Meter'), const RoadworksAhead(1500));
    expect(p('Baustelle voraus'), const Advance(StartRoadworks(), null));
    expect(p('Baustelle 80 in 1000 Meter'), const RoadworksAhead(1000, 80));
    expect(p('Baustelle 80 voraus'), const Advance(StartRoadworks(80), null));
    expect(p('Baustelle 80'), const StartRoadworks(80));
    // up to 500 m "minus" still means back
    expect(p('Tempo 80 minus 20 Meter'), const SetBack(SetLimit(80), 20));
  });

  test('a limit that only lasts is not an announcement', () {
    expect(p('Tempo 80 für 2 Kilometer'), isA<Lasting>());
    expect(p('Tempo 70'), const SetLimit(70));
  });

  test('common mis-hearings are mapped, a wrong limit never guessed', () {
    expect(p('Baustele in 1500 Meter'), const RoadworksAhead(1500));
    expect(p('Tempolimit fümpf'), isNull); // fünf or fünfzig: not guessed
    expect(p('Tempo siebzich'), const SetLimit(70));
    expect(p('Tempo 75'), isA<RejectedLimit>());
  });

  test('talk without a command is nothing', () {
    expect(p('wir sind gleich in 300 Metern da'), isNull);
    expect(p('das ist voraus'), isNull);
  });
}
