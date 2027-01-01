import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/texts_signs.dart';

import 'support/north_drive.dart';

/// Sign 282, the grey one with the strokes: the end of all limits and bans.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void hear(void Function(NaviController c, NorthDrive d, void Function(String) say) body, {bool game = true}) {
    northDrive((c, d, a) {
      c.game.setOn(game);
      c.mic.enable();
      a.flushMicrotasks();
      body(c, d, (s) {
        d.speech.say(s);
        a.elapse(const Duration(seconds: 1));
      });
    });
  }

  for (final game in [true, false]) {
    test('it lifts the limit at once (signs kept: $game)', () {
      hear(game: game, (c, d, say) {
        c.limits.tapSign(60);
        d.to(700);
        expect(c.limits.shownLimit, 60);
        say('Ende aller Streckenverbote');
        expect(c.mic.banner, contains(SignNames.allEnd));
        d.to(760);
        expect(c.limits.shownLimit, isNot(60));
      });
    });

    test('said for later the limit holds until there (signs kept: $game)', () {
      hear(game: game, (c, d, say) {
        c.limits.tapSign(60);
        d.to(700);
        say('Ende aller Streckenverbote in 300 Meter');
        expect(c.mic.banner, contains(SignNames.allEnd));
        d.to(860);
        expect(c.limits.shownLimit, 60);
        d.to(1100);
        expect(c.limits.shownLimit, isNot(60));
      });
    });
  }

  for (final (said, ends) in [
    ('Ende aller Streckenverbote', true),
    ('Ende des Überholverbots', true),
    ('Ende der Vorfahrtsstraße', false),
  ]) {
    test('a ban on overtaking with a length after "$said"', () {
      hear((c, d, say) {
        Iterable<Object> bans() => c.game.spotsNear(c.me!, 0, max: 5).where((s) => s.left != null);
        d.speed = 30; // fast: until it is heard the sign lies far behind
        say('Überholverbot für 3 Kilometer');
        d.to(1000);
        expect(bans(), hasLength(1));
        say('$said in 300 Meter');
        d.to(1090);
        expect(bans(), hasLength(1), reason: 'not there yet');
        d.to(1500);
        expect(bans(), hasLength(ends ? 0 : 1));
      });
      hear((c, d, say) {
        d.speed = 30;
        say('Überholverbot für 3 Kilometer');
        d.to(1000);
        say(said);
        expect(c.game.spotsNear(c.me!, 0, max: 5).where((s) => s.left != null), hasLength(ends ? 0 : 1));
      });
    });
  }

  test('one saved on an earlier drive ends the ban when the car is there', () {
    hear((c, d, say) {
      c.game.add([SignKind.allEnd], NorthDrive.at(1500), 0);
      say('Überholverbot für 3 Kilometer');
      bool holds() => c.game.spotsNear(c.me!, 0, max: 5).any((s) => s.left != null);
      d.to(1400);
      expect(holds(), isTrue);
      d.to(1560);
      expect(holds(), isFalse);
    });
  });

  test('the end of the priority road lifts no limit', () {
    hear((c, d, say) {
      c.limits.tapSign(60);
      d.to(700);
      say('Ende der Vorfahrtsstraße');
      d.to(760);
      expect(c.limits.shownLimit, 60);
    });
  });

  test('it ends the bans on overtaking and nothing else', () {
    expect(SignKind.allEnd.ends, {SignKind.noOvertaking, SignKind.noOvertakingTrucks});
    expect(SignKind.priorityRoadEnd.ends, isNot(contains(SignKind.noOvertaking)));
  });
}
