import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/voice_command.dart';

void main() {
  group('Baustelle voraus: a distance is never a limit', () {
    for (final (said, meters) in [
      ('Baustelle 2 Kilometer voraus', 2000),
      ('Baustelle in 2 Kilometern', 2000),
      ('Baustelle in 800 Metern', 800),
      ('Baustelle 800 Meter voraus', 800),
      ('Baustelle 2 km', 2000),
      ('Baustelle 2,5 km voraus', 2500),
      ('Baustelle zwei Komma fünf Kilometer voraus', 2500),
      ('Baustelle anderthalb Kilometer', 1500),
      ('Baustelle eineinhalb Kilometer voraus', 1500),
      ('Baustelle einen halben Kilometer voraus', 500),
      ('Baustelle achthundert Meter voraus', 800),
      ('Baustelle tausend Meter', 1000),
      ('Baustelle 10 Kilometer voraus', 10000),
      ('Baustelle in 20 Kilometern', 20000),
      ('Radio Baustelle 3 Kilometer voraus', 3000),
    ]) {
      test('"$said" is $meters m ahead', () {
        expect(parseVoiceCommand(said), RoadworksAhead(meters));
      });
    }

    test('more than 10 km is too far', () {
      expect((parseVoiceCommand('Baustelle in 20 Kilometern') as RoadworksAhead).tooFar, isTrue);
      expect((parseVoiceCommand('Baustelle 10 Kilometer voraus') as RoadworksAhead).tooFar, isFalse);
    });

    test('limits stay limits', () {
      expect(parseVoiceCommand('Baustelle 70'), const StartRoadworks(70));
      expect(parseVoiceCommand('Baustelle 50 km/h'), const StartRoadworks(50));
      expect(parseVoiceCommand('Baustelle 60 Kilometer'), const StartRoadworks(60));
      expect(parseVoiceCommand('Baustelle 70 Kilometer pro Stunde'), const StartRoadworks(70));
      expect(parseVoiceCommand('Baustelle'), const StartRoadworks());
      expect(parseVoiceCommand('Baustelle Ende'), const EndRoadworks());
      expect(parseVoiceCommand('Baustelle 2'), isA<RejectedLimit>());
    });

    test('a few metres or nonsense is no distance', () {
      expect(parseVoiceCommand('Baustelle 20 Meter voraus'), isNull);
      expect(parseVoiceCommand('Baustelle 2 Kilometer voraus und Tschüss'), isNull);
    });
  });

  group('Baustelle weg', () {
    for (final said in [
      'Baustelle weg',
      'Baustelle ist weg',
      'Baustelle ist nicht mehr da',
      'Baustelle nicht mehr da',
      'keine Baustelle mehr',
      'Baustelle entfernt',
    ]) {
      test('"$said"', () => expect(parseVoiceCommand(said), isA<RoadworksGone>()));
    }
    test('"Baustelle Ende" stays the end', () {
      expect(parseVoiceCommand('Baustelle Ende'), const EndRoadworks());
    });
    test('"mehr" alone is nothing', () => expect(parseVoiceCommand('Baustelle mehr'), isNull));
  });

  group('Tempolimit geändert', () {
    for (final said in [
      'Tempolimit 50 geändert',
      'Tempolimit in 50 geändert',
      'Tempolimit auf 50 geändert',
      'Tempo 50',
    ]) {
      test('"$said" is 50', () => expect(parseVoiceCommand(said), const SetLimit(50)));
    }
  });
}
