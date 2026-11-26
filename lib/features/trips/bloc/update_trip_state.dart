part of 'update_trip_bloc.dart';

sealed class UpdateTripState {
  const UpdateTripState();
}

/// The form is being edited.
final class TripUpdateInitialState extends UpdateTripState {
  const TripUpdateInitialState();
}

/// The changes are being stored ("Save" shows a spinner).
final class TripUpdatingState extends UpdateTripState {
  const TripUpdatingState();
}

/// Stored; the form closes.
final class TripUpdateSuccessState extends UpdateTripState {
  const TripUpdateSuccessState(this.trip);

  final Trip trip;
}

/// Not stored; the form stays open with the edits.
final class TripUpdateErrorState extends UpdateTripState {
  const TripUpdateErrorState(this.message);

  final String message;
}
