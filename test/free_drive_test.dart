import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/free_drive.dart';

void main() {
  late FreeDrive d;
  var now = DateTime(2026, 12, 22, 9);

  bool? fix(double kmh, {int after = 1, bool car = true, bool navigating = false}) {
    now = now.add(Duration(seconds: after));
    return d.update(speedMs: kmh / 3.6, now: now, car: car, navigating: navigating);
  }

  /// Drives [seconds] at [kmh], one fix per second; returns what changed last.
  bool? drive(double kmh, int seconds, {bool car = true}) {
    bool? r;
    for (var i = 0; i < seconds; i++) {
      r = fix(kmh, car: car) ?? r;
    }
    return r;
  }

  setUp(() {
    d = FreeDrive();
    now = DateTime(2026, 12, 22, 9);
    fix(0, after: 0);
  });

  group('beginning', () {
    test('15 km/h for 10 seconds begins it', () {
      expect(drive(15, 9), isNull);
      expect(d.active, isFalse);
      expect(fix(15), isTrue);
      expect(d.active, isTrue);
    });

    test('walking or cycling speed does not', () {
      drive(12, 60);
      expect(d.active, isFalse);
    });

    test('not on foot or by bike, whatever the speed', () {
      drive(40, 60, car: false);
      expect(d.active, isFalse);
    });

    test('a single fix after a long gap counts three seconds at most', () {
      fix(30, after: 120);
      expect(d.active, isFalse);
    });

    test('a stop in between starts the count again', () {
      drive(30, 8);
      fix(0);
      drive(30, 8);
      expect(d.active, isFalse);
    });
  });

  group('staying and ending', () {
    setUp(() => drive(50, 12));

    test('a traffic light does not end it: 2:59 stands, 3:00 ends it', () {
      for (var i = 0; i < 180; i++) {
        expect(fix(0), isNull);
      }
      expect(d.active, isTrue);
      expect(fix(0), isFalse);
      expect(d.active, isFalse);
    });

    test('driving on resets the stop', () {
      drive(0, 170);
      fix(30);
      drive(0, 170);
      expect(d.active, isTrue);
    });

    test('a navigation that starts ends it', () {
      expect(fix(50, navigating: true), isFalse);
      expect(d.active, isFalse);
    });

    test('the end button ends it without asking, and it returns only after a minute of standing', () {
      d.end();
      expect(d.active, isFalse);
      drive(50, 60);
      expect(d.active, isFalse, reason: 'it did not stand yet');
      drive(0, 59);
      drive(50, 30);
      expect(d.active, isFalse);
      drive(0, 61);
      expect(drive(50, 12), isTrue);
    });
  });

  test('after a navigation the free drive goes on without a pause', () {
    d.afterNavigation();
    expect(fix(40), isTrue);
  });
}
