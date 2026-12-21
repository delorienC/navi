import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:navi/logic/course_check.dart';

Position fix(double lat, double lon, {double heading = 0, double speed = 30}) => Position(
      latitude: lat,
      longitude: lon,
      timestamp: DateTime(2026, 12, 21),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: heading,
      headingAccuracy: 30,
      speed: speed,
      speedAccuracy: 0,
    );

void main() {
  test('a course of 0 while driving south is replaced by the real course', () {
    final c = CourseCheck();
    c.check(fix(50.0000, 8.6));
    final out = c.check(fix(49.9990, 8.6)); // about 110 m to the south
    expect(out.heading, closeTo(180, 1));
    expect(out.latitude, 49.9990);
    expect(out.speed, 30);
  });

  test('a reported course that fits the movement stays', () {
    final c = CourseCheck();
    c.check(fix(50.0000, 8.6, heading: 175));
    expect(c.check(fix(49.9990, 8.6, heading: 175)).heading, 175);
  });

  test('without movement or when standing the reported course stays', () {
    final c = CourseCheck();
    expect(c.check(fix(50.0, 8.6)).heading, 0);
    c.check(fix(49.999, 8.6, speed: 0));
    expect(c.check(fix(49.998, 8.6, speed: 0.5)).heading, 0);
  });
}
