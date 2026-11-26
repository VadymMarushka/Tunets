import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/analytics_service.dart';
import '../../../core/services/crash_reporter.dart';
import '../../../core/services/photo_cache.dart';
import '../../../core/strings/app_strings.dart';
import '../../../data/models/stored_photo.dart';
import '../../../data/models/trip.dart';
import '../../../data/repositories/photo_storage_repository.dart';
import '../../../data/repositories/trips_repository.dart';

part 'update_trip_event.dart';
part 'update_trip_state.dart';

/// Editing an existing trip record (S-6, FR-4).
///
/// Stores the edited trip, then deletes the catch photos that the edit
/// removed or replaced, so the storage doesn't keep unused files.
class UpdateTripBloc extends Bloc<UpdateTripEvent, UpdateTripState> {
  UpdateTripBloc({
    required this._userId,
    required this._trips,
    required this._photos,
    required this._photoCache,
    required this._analytics,
    required this._crashes,
  }) : super(const TripUpdateInitialState()) {
    on<UpdateTripRequested>(_onRequested, transformer: droppable());
  }

  final String _userId;
  final TripsRepository _trips;
  final PhotoStorageRepository _photos;
  final PhotoCache _photoCache;
  final AnalyticsService _analytics;
  final CrashReporter _crashes;

  Future<void> _onRequested(
    UpdateTripRequested event,
    Emitter<UpdateTripState> emit,
  ) async {
    if (state is TripUpdateSuccessState) return;
    emit(const TripUpdatingState());
    try {
      await _trips.updateTrip(_userId, event.updated);
    } on TripsFailure catch (e) {
      emit(TripUpdateErrorState(e.message));
      return;
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'update_trip');
      emit(const TripUpdateErrorState(AppStrings.unexpectedError));
      return;
    }
    _analytics.logEvent(AnalyticsEvents.tripUpdated);
    emit(TripUpdateSuccessState(event.updated));

    final kept = event.updated.photos.toSet();
    for (final photo in event.original.photos) {
      if (!kept.contains(photo)) await _deletePhoto(photo);
    }
  }

  /// Best effort: a photo that can't be deleted now (offline) only stays
  /// as an unused file in the storage.
  Future<void> _deletePhoto(StoredPhoto photo) async {
    try {
      await _photos.delete(photo.path);
      await _photoCache.evict(photo.url);
    } on StorageFailure {
      // See above.
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'delete_photo');
    }
  }
}
