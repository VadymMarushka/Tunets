part of 'update_trip_bloc.dart';

sealed class UpdateTripEvent {
  const UpdateTripEvent();
}

/// "Save" in the form of an existing trip.
final class UpdateTripRequested extends UpdateTripEvent {
  const UpdateTripRequested({required this.original, required this.updated});

  /// The trip as it was when the form opened (to find removed photos).
  final Trip original;

  /// The edited trip; same id as [original].
  final Trip updated;
}
