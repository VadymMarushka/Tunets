import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/trip_location.dart';

/// Why the device location isn't available.
enum LocationProblem {
  /// Location is turned off on the device (Windows: Privacy & security →
  /// Location).
  serviceDisabled,

  /// The user didn't allow it (can be asked again).
  denied,

  /// Blocked for good: only the app settings can allow it.
  deniedForever,

  /// No fix in time (indoors, no GPS signal) or another error.
  unavailable,
}

class LocationFailure implements Exception {
  const LocationFailure(this.problem);

  final LocationProblem problem;

  @override
  String toString() => 'LocationFailure(${problem.name})';
}

/// The device's current location: for a new trip and for the Home
/// "Fishing conditions" card. GPS needs no network, so this works at the
/// water too.
abstract interface class LocationRepository {
  /// Checks that location is on, asks for the permission if needed, then
  /// gets the position. Throws [LocationFailure].
  ///
  /// [ask] false: never shows the permission prompt — fails with
  /// [LocationProblem.denied] instead (a new trip takes the location
  /// quietly when it's already allowed; "Fill weather" asks).
  Future<TripLocation> currentLocation({bool ask = true});

  /// Opens the app's settings page (permission blocked for good).
  Future<void> openAppSettings();

  /// Opens the system location settings (location turned off).
  Future<void> openLocationSettings();
}

/// [LocationRepository] on the `geolocator` plugin: Android location
/// services (approximate location is enough for weather) and Windows
/// location services.
class GeolocatorLocationRepository implements LocationRepository {
  GeolocatorLocationRepository({this.timeLimit = const Duration(seconds: 15)});

  /// How long to wait for a fix before using the last known position.
  final Duration timeLimit;

  @override
  Future<TripLocation> currentLocation({bool ask = true}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure(LocationProblem.serviceDisabled);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && ask) {
      permission = await Geolocator.requestPermission();
    }
    switch (permission) {
      case LocationPermission.denied:
        throw const LocationFailure(LocationProblem.denied);
      case LocationPermission.deniedForever:
        throw const LocationFailure(LocationProblem.deniedForever);
      case LocationPermission.whileInUse ||
          LocationPermission.always ||
          LocationPermission.unableToDetermine:
        break;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: timeLimit,
        ),
      );
      return TripLocation.fromDevice(position.latitude, position.longitude);
    } on LocationServiceDisabledException {
      throw const LocationFailure(LocationProblem.serviceDisabled);
    } on PermissionDeniedException {
      throw const LocationFailure(LocationProblem.denied);
    } on Exception {
      // Timeout or no fix: the last known position (Android keeps one) is
      // still where the user is most of the time.
    }
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return TripLocation.fromDevice(last.latitude, last.longitude);
      }
    } on Exception {
      // Not supported on this platform.
    }
    throw const LocationFailure(LocationProblem.unavailable);
  }

  @override
  Future<void> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}
