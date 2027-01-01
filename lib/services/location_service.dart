import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../texts_screen.dart';

/// Whether the position may be used.
enum LocationAccess { granted, serviceOff, denied, deniedForever }

/// Access to GPS and its permissions.
class LocationService {
  static const _plainKey = 'gps_without_google';

  /// Android only: the driver declined "Location Accuracy", so Google's service
  /// gives no position and the GPS of the phone is asked directly.
  bool _plain = false;

  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  /// After a refused position: take the GPS of the phone from now on, also after
  /// a restart. False if that cannot help (not Android, taken already, or
  /// location is switched off altogether).
  Future<bool> fallBackToPlainGps() async {
    if (!_android || _plain) return false;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
    } catch (_) {
      // unknown: no change to plain GPS
      return false;
    }
    _plain = true;
    try {
      await (await SharedPreferences.getInstance()).setBool(_plainKey, true);
    } catch (_) {} // then it holds until the app is closed
    return true;
  }

  Future<LocationAccess> ensureAccess() async {
    if (_android) {
      try {
        _plain = _plain || ((await SharedPreferences.getInstance()).getBool(_plainKey) ?? false);
      } catch (_) {} // without the saved choice the usual way is tried first
    }
    if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) return LocationAccess.deniedForever;
    if (perm == LocationPermission.denied) return LocationAccess.denied;
    return LocationAccess.granted;
  }

  Future<Position?> lastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition(forceAndroidLocationManager: _plain);
    } catch (_) {
      // none: the first fix is waited for
      return null;
    }
  }

  Stream<Position> positions({required bool navigating}) {
    // With a filter a car that has stopped sends nothing more, and its last
    // speed stays on the screen.
    const distanceFilter = 0;
    late final LocationSettings settings;
    if (_android) {
      settings = AndroidSettings(
        forceLocationManager: _plain,
        accuracy: navigating ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        distanceFilter: distanceFilter,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: navigating
            ? const ForegroundNotificationConfig(
                notificationTitle: ScreenTexts.trackingTitle,
                notificationText: ScreenTexts.trackingText,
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
