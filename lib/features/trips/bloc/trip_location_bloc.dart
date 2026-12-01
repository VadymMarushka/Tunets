import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/analytics_service.dart';
import '../../../data/models/trip_location.dart';
import '../../../data/repositories/location_repository.dart';

/// Where the trip in the form took place.
///
/// A new trip asks for the device location as soon as the form opens
/// (GPS works without network, so at the water too). Editing an existing
/// trip never does it by itself — at home that would record the home
/// address — only through "Use current location".
class TripLocationBloc extends Bloc<TripLocationEvent, TripLocationState> {
  TripLocationBloc({
    required this._location,
    required this._analytics,
    TripLocation? initial,
  }) : super(
         TripLocationState(
           status: initial == null
               ? TripLocationStatus.none
               : TripLocationStatus.found,
           location: initial,
         ),
       ) {
    on<TripLocationRequested>(_onRequested, transformer: droppable());
    on<TripLocationCleared>(_onCleared);
  }

  final LocationRepository _location;
  final AnalyticsService _analytics;

  Future<void> _onRequested(
    TripLocationRequested event,
    Emitter<TripLocationState> emit,
  ) async {
    emit(
      TripLocationState(
        status: TripLocationStatus.loading,
        location: state.location,
      ),
    );
    try {
      final at = await _location.currentLocation();
      _analytics.logEvent(AnalyticsEvents.tripLocationSaved);
      emit(TripLocationState(status: TripLocationStatus.found, location: at));
    } on LocationFailure catch (e) {
      // A location saved earlier stays.
      emit(
        TripLocationState(
          status: TripLocationStatus.error,
          location: state.location,
          failure: e,
        ),
      );
    }
  }

  void _onCleared(TripLocationCleared event, Emitter<TripLocationState> emit) {
    emit(const TripLocationState(status: TripLocationStatus.none));
  }
}

sealed class TripLocationEvent {
  const TripLocationEvent();
}

/// Take the device's current location.
final class TripLocationRequested extends TripLocationEvent {
  const TripLocationRequested();
}

/// Remove the location from the trip.
final class TripLocationCleared extends TripLocationEvent {
  const TripLocationCleared();
}

enum TripLocationStatus { none, loading, found, error }

final class TripLocationState {
  const TripLocationState({
    this.status = TripLocationStatus.none,
    this.location,
    this.failure,
  });

  final TripLocationStatus status;

  /// What "Save" puts into the trip.
  final TripLocation? location;

  /// Why the last request failed ([TripLocationStatus.error]).
  final LocationFailure? failure;
}
