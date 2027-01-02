import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/trip_entry.dart';
import 'package:navi/logic/trip_item.dart';
import 'package:navi/logic/trip_line.dart';

void main() {
  const at = LatLng(50, 10);
  final now = DateTime(2026, 12, 31, 18);
  TripItem item({double? bearing, DateTime? when, int? weeks}) => TripItem(
    TripEntry(id: 0, kind: TripKind.works, at: at, when: when ?? DateTime(2026, 12, 31, 14, 5), bearing: bearing),
    const TripWhat.works(),
    at,
    weeks: weeks,
  );

  test('road, time and direction', () {
    expect(
      tripLine(item(bearing: 10), now: now, street: 'Hauptstraße'),
      'Hauptstraße · 14:05 Uhr · Richtung\u00A0Norden',
    );
    expect(tripLine(item(bearing: 10), now: now), '14:05 Uhr · Richtung\u00A0Norden');
    expect(tripLine(item(), now: now), '14:05 Uhr · Richtung\u00A0unbekannt');
  });

  test('another day has its date, old roadworks their age', () {
    expect(tripTime(item(when: DateTime(2026, 12, 30, 9, 30)), now: now), '30.12. 9:30 Uhr');
    expect(tripTime(item(when: DateTime(2025, 12, 31, 9, 30)), now: now), '31.12. 9:30 Uhr');
    expect(tripTime(item(weeks: 5), now: now), 'Zuletzt bestätigt vor 5 Wochen');
  });

  test('the eight points of the compass, also around north', () {
    for (final (bearing, name) in const [
      (359.0, 'Norden'),
      (337.0, 'Nordwesten'),
      (22.0, 'Norden'),
      (23.0, 'Nordosten'),
      (90.0, 'Osten'),
      (135.0, 'Südosten'),
      (180.0, 'Süden'),
      (225.0, 'Südwesten'),
      (-90.0, 'Westen'),
    ]) {
      expect(towards(bearing), 'Richtung\u00A0$name', reason: '$bearing');
    }
  });
}
