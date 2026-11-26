part of 'trips_bloc.dart';

enum TripsStatus {
  /// Nobody is signed in yet.
  initial,
  loading,

  /// [TripsState.trips] holds the user's trips.
  success,

  /// The list couldn't be loaded ([TripsState.error] says why).
  failure,
}

final class TripsState {
  const TripsState({
    this.status = TripsStatus.initial,
    this.trips = const [],
    this.error,
    this.isOffline = false,
    this.hasPendingWrites = false,
  });

  final TripsStatus status;

  /// Newest first.
  final List<Trip> trips;

  /// Why the last operation failed: loading (with [TripsStatus.failure])
  /// or deleting (the list stays as it was).
  final String? error;

  /// The list comes from the device cache: the server can't be reached.
  final bool isOffline;

  /// Changes saved on the device are waiting to be sent to the server.
  final bool hasPendingWrites;

  /// Show the "Offline / not synced yet" indicator.
  bool get showSyncNotice =>
      status == TripsStatus.success && (isOffline || hasPendingWrites);

  /// Water bodies the user has already fished at, most recent first
  /// (suggestions in the trip form).
  List<String> get waterBodies {
    final seen = <String>{};
    return [
      for (final trip in trips)
        if (seen.add(trip.waterBody.toLowerCase())) trip.waterBody,
    ];
  }

  Trip? byId(String id) {
    for (final trip in trips) {
      if (trip.id == id) return trip;
    }
    return null;
  }
}
