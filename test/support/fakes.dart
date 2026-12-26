import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:navi/services/keep_awake.dart';
import 'package:navi/services/location_service.dart';
import 'package:navi/services/voice_service.dart';

/// A GPS that only the test feeds; it keeps track of how it was asked.
class TestLocation extends LocationService {
  final asked = <bool>[]; // `navigating` of every subscription
  final feed = StreamController<Position>.broadcast();

  @override
  Future<LocationAccess> ensureAccess() async => LocationAccess.granted;

  @override
  Future<Position?> lastKnown() async => null;

  @override
  Stream<Position> positions({required bool navigating}) {
    asked.add(navigating);
    return feed.stream;
  }
}

/// Remembers what would have been said instead of speaking.
class TestVoice extends VoiceService {
  final said = <String>[];

  @override
  Future<void> say(String text) async {
    if (!level.saysAll) return;
    onSpoken?.call(text);
    said.add(text);
  }

  @override
  Future<void> warn(String text) async {
    if (!level.saysWarnings) return;
    onSpoken?.call(text);
    said.add(text);
  }

  @override
  Future<void> stop() async {}
}

class TestKeepAwake extends KeepAwake {
  final changes = <bool>[];

  @override
  Future<void> set(bool on) async => changes.add(on);
}

Position testPosition(double lat, double lon) => Position(
      latitude: lat,
      longitude: lon,
      timestamp: DateTime(2026),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 10,
      speedAccuracy: 0,
    );

http.Response jsonResponse(Object body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)), status,
    headers: {'content-type': 'application/json'});

/// An OSRM answer for a way straight north from 50.0, 10.0 (2 km for the default end).
Map<String, dynamic> osrmNorth({double end = 50.018, String? ref, double east = 0}) {
  final lon = 10 + east / (111195 * 0.6428); // [east]: metres beside it
  final start = [lon, 50.0], stop = [lon, end];
  Map<String, Object> step(String type, List<double> at, double distance) => {
        'distance': distance,
        'duration': distance / 14,
        'name': 'Hauptstraße',
        'ref': ?ref,
        'maneuver': {'type': type, 'location': at},
      };
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': 2000.0,
        'duration': 143.0,
        'geometry': {
          'coordinates': [start, [lon, (50.0 + end) / 2], stop]
        },
        'legs': [
          {
            'steps': [step('depart', start, 2000), step('arrive', stop, 0)]
          }
        ],
      }
    ],
  };
}
