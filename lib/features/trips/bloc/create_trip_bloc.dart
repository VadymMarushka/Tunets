import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/analytics_service.dart';
import '../../../core/services/crash_reporter.dart';
import '../../../core/strings/app_strings.dart';
import '../../../data/models/trip.dart';
import '../../../data/repositories/trips_repository.dart';

part 'create_trip_event.dart';
part 'create_trip_state.dart';

/// Creating a trip record from the form (S-6, FR-4).
///
/// The form validates its fields and builds the [Trip]; this bloc stores
/// it through [TripsRepository] and reports the outcome. Photos are
/// already uploaded by then (`PhotoUploadBloc`), the trip only holds their
/// URLs. The new trip reaches the lists through `TripsBloc`'s stream.
class CreateTripBloc extends Bloc<CreateTripEvent, CreateTripState> {
  CreateTripBloc({
    required this._userId,
    required this._trips,
    required this._analytics,
    required this._crashes,
  }) : super(const TripCreateInitialState()) {
    // A second "Save" while the first is running is ignored.
    on<CreateTripRequested>(_onRequested, transformer: droppable());
  }

  final String _userId;
  final TripsRepository _trips;
  final AnalyticsService _analytics;
  final CrashReporter _crashes;

  Future<void> _onRequested(
    CreateTripRequested event,
    Emitter<CreateTripState> emit,
  ) async {
    if (state is TripCreateSuccessState) return; // Already saved.
    emit(const TripCreatingState());
    try {
      final trip = await _trips.addTrip(_userId, event.trip);
      _analytics.logEvent(AnalyticsEvents.tripCreated, {
        'catches': trip.catches.length,
        'photos': trip.photos.length,
      });
      emit(TripCreateSuccessState(trip));
    } on TripsFailure catch (e) {
      emit(TripCreateErrorState(e.message));
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'create_trip');
      emit(const TripCreateErrorState(AppStrings.unexpectedError));
    }
  }
}
