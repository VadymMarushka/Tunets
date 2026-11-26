part of 'create_trip_bloc.dart';

sealed class CreateTripState {
  const CreateTripState();
}

/// The form is being filled in.
final class TripCreateInitialState extends CreateTripState {
  const TripCreateInitialState();
}

/// The trip is being stored ("Save" shows a spinner).
final class TripCreatingState extends CreateTripState {
  const TripCreatingState();
}

/// Stored; the form closes.
final class TripCreateSuccessState extends CreateTripState {
  const TripCreateSuccessState(this.trip);

  /// The stored trip, with its new id.
  final Trip trip;
}

/// Not stored; the form stays open with the entered data.
final class TripCreateErrorState extends CreateTripState {
  const TripCreateErrorState(this.message);

  final String message;
}
