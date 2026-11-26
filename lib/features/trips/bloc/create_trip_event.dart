part of 'create_trip_bloc.dart';

sealed class CreateTripEvent {
  const CreateTripEvent();
}

/// "Save" in the form of a new trip. `trip.id` is ignored: the repository
/// gives the new record its id.
final class CreateTripRequested extends CreateTripEvent {
  const CreateTripRequested(this.trip);

  final Trip trip;
}
