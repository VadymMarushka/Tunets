import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/crash_reporter.dart';
import '../../../core/services/photo_cache.dart';
import '../../../core/strings/app_strings.dart';
import '../../../data/models/stored_photo.dart';
import '../../../data/models/trip.dart';
import '../../../data/repositories/photo_storage_repository.dart';
import '../../../data/repositories/trips_repository.dart';

part 'trips_event.dart';
part 'trips_state.dart';

/// The signed-in user's trips (FR-3, FR-4): a live list from the
/// repository (Cloud Firestore) and deleting. Home, the trips list and
/// details all read this one bloc; creating and editing have their own
/// blocs (`CreateTripBloc`, `UpdateTripBloc`), and their changes come back
/// here through the repository's stream.
class TripsBloc extends Bloc<TripsEvent, TripsState> {
  TripsBloc({
    required this._trips,
    required this._photos,
    required this._photoCache,
    required this._crashes,
  }) : super(const TripsState()) {
    // restartable: a new user (or Retry) cancels the previous subscription.
    on<TripsUserChanged>(_onUserChanged, transformer: restartable());
    on<TripsRequested>(_onRequested, transformer: restartable());
    on<TripDeleted>(_onDeleted);
  }

  final TripsRepository _trips;
  final PhotoStorageRepository _photos;
  final PhotoCache _photoCache;
  final CrashReporter _crashes;

  /// Whose trips are shown; `null` when signed out.
  String? _userId;

  Future<void> _onUserChanged(
    TripsUserChanged event,
    Emitter<TripsState> emit,
  ) async {
    if (event.userId == _userId && state.status != TripsStatus.initial) {
      return;
    }
    _userId = event.userId;
    if (_userId == null) {
      emit(const TripsState());
      return;
    }
    await _watch(emit);
  }

  Future<void> _onRequested(TripsRequested event, Emitter<TripsState> emit) =>
      _watch(emit);

  /// Shows every new list from the repository until the user changes.
  Future<void> _watch(Emitter<TripsState> emit) async {
    final userId = _userId;
    if (userId == null) return;
    emit(TripsState(status: TripsStatus.loading, trips: state.trips));
    await emit.forEach<TripsSnapshot>(
      _trips.watchTrips(userId),
      onData: (snapshot) => TripsState(
        status: TripsStatus.success,
        trips: _sorted(snapshot.trips),
        isOffline: snapshot.isFromCache,
        hasPendingWrites: snapshot.hasPendingWrites,
      ),
      onError: (error, stack) {
        if (error is! TripsFailure) {
          _crashes.recordError(error, stack, reason: 'watch_trips');
        }
        return TripsState(status: TripsStatus.failure, error: _message(error));
      },
    );
  }

  Future<void> _onDeleted(TripDeleted event, Emitter<TripsState> emit) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await _trips.deleteTrip(userId, event.trip.id);
    } catch (e, stack) {
      if (e is! TripsFailure) {
        _crashes.recordError(e, stack, reason: 'delete_trip');
      }
      emit(
        TripsState(
          status: state.status,
          trips: state.trips,
          isOffline: state.isOffline,
          hasPendingWrites: state.hasPendingWrites,
          error: _message(e),
        ),
      );
      return;
    }
    // The record is gone; its photos are cleaned up in the background.
    // A failure here (offline) only leaves an unused file in the storage.
    for (final photo in event.trip.photos) {
      _deletePhoto(photo);
    }
  }

  void _deletePhoto(StoredPhoto photo) {
    _photos
        .delete(photo.path)
        .then((_) => _photoCache.evict(photo.url))
        .catchError((Object e, StackTrace stack) {
          if (e is! StorageFailure) {
            _crashes.recordError(e, stack, reason: 'delete_photo');
          }
        });
  }

  static List<Trip> _sorted(List<Trip> trips) =>
      List.of(trips)..sort((a, b) => b.dateTime.compareTo(a.dateTime));

  static String _message(Object error) =>
      error is TripsFailure ? error.message : AppStrings.unexpectedError;
}
