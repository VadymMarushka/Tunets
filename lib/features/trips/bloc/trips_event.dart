part of 'trips_bloc.dart';

sealed class TripsEvent {
  const TripsEvent();
}

/// Someone signed in (watch their trips) or signed out (`null`: clear).
final class TripsUserChanged extends TripsEvent {
  const TripsUserChanged(this.userId);

  final String? userId;
}

/// Subscribe to the list again (the "Retry" button after an error).
final class TripsRequested extends TripsEvent {
  const TripsRequested();
}

/// Delete a trip together with its catch photos.
final class TripDeleted extends TripsEvent {
  const TripDeleted(this.trip);

  final Trip trip;
}
