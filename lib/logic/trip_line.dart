import '../texts_review.dart';
import 'trip_item.dart';

/// Where, when and which way the car drove at [item]: "Hauptstraße · 14:32 Uhr ·
/// Richtung Norden", to recognise the place after the drive. A [street] not known is
/// left out; on another day than [now] the date stands before the time.
String tripLine(TripItem item, {required DateTime now, String? street}) =>
    [?street, tripTime(item, now: now), towards(item.entry.bearing)].join(' · ');

/// When it was; for old roadworks how long ago they were confirmed.
String tripTime(TripItem item, {required DateTime now}) {
  final weeks = item.weeks, t = item.entry.when;
  if (weeks != null) return ReviewTexts.lastSeen(weeks);
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  final minutes = '${t.minute}'.padLeft(2, '0');
  return ReviewTexts.time('${t.hour}:$minutes', date: today ? null : '${t.day}.${t.month}.');
}

/// The point of the compass the car drove to.
String towards(double? bearing) =>
    bearing == null ? ReviewTexts.towardsUnknown : ReviewTexts.towards[(bearing % 360 / 45).round() % 8];
