import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Ergebnis der Standortfreigabe.
enum LocationAccess { granted, serviceOff, denied, deniedForever }

/// Kapselt GPS-Zugriff und Berechtigungen.
class LocationService {
  Future<LocationAccess> ensureAccess() async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) return LocationAccess.deniedForever;
    if (perm == LocationPermission.denied) return LocationAccess.denied;
    return LocationAccess.granted;
  }

  Future<Position?> lastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  Stream<Position> positions({required bool navigating}) {
    final distanceFilter = navigating ? 0 : 5;
    late final LocationSettings settings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: navigating ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        distanceFilter: distanceFilter,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: navigating
            ? const ForegroundNotificationConfig(
                notificationTitle: 'Navigation aktiv',
                notificationText: 'Die Route wird weiter verfolgt.',
                enableWakeLock: true,
              )
            : null,
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      settings = AppleSettings(
        accuracy: navigating ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: distanceFilter,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: navigating,
        allowBackgroundLocationUpdates: navigating,
      );
    } else {
      settings = LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: distanceFilter);
    }
    return Geolocator.getPositionStream(locationSettings: settings);
  }

  Future<void> openSettings() => Geolocator.openLocationSettings();
  Future<void> openAppSettings() => Geolocator.openAppSettings();
}
