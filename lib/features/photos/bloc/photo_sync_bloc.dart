import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/crash_reporter.dart';
import '../../../core/services/photo_cache.dart';
import '../../../data/models/stored_photo.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/offline_photo_storage.dart';
import '../../../data/repositories/photo_storage_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/trips_repository.dart';

/// Uploads photos taken offline (at the water there's often no network).
///
/// A photo added without network waits on the device ([PendingPhotoQueue])
/// and the trip / profile points to it with a `pending:` URL. When the
/// network is back (the trips list stops coming from the device cache) and
/// once a minute while photos wait, this bloc uploads each photo, puts the
/// real URL into the trips and the profile that use it, and drops the
/// device copy.
///
/// A waiting photo that no record uses yet belongs to a form that is still
/// open; it's kept, unless it's older than [orphanAfter] (the form was
/// left without saving while offline), then it's deleted.
class PhotoSyncBloc extends Bloc<PhotoSyncEvent, PhotoSyncState> {
  PhotoSyncBloc({
    required this._queue,
    required this._storage,
    required this._trips,
    required this._profiles,
    required this._auth,
    required this._cache,
    required this._crashes,
    this.retryEvery = const Duration(minutes: 1),
    this.orphanAfter = const Duration(days: 1),
  }) : super(const PhotoSyncState()) {
    on<PhotoSyncUserChanged>(_onUserChanged);
    // A sync already running covers a new request.
    on<PhotoSyncRequested>(_onRequested, transformer: droppable());
  }

  final PendingPhotoQueue _queue;
  final PhotoStorageRepository _storage;
  final TripsRepository _trips;
  final ProfileRepository _profiles;
  final AuthRepository _auth;
  final PhotoCache _cache;
  final CrashReporter _crashes;
  final Duration retryEvery;
  final Duration orphanAfter;

  String? _userId;
  Timer? _timer;

  void _onUserChanged(
    PhotoSyncUserChanged event,
    Emitter<PhotoSyncState> emit,
  ) {
    _userId = event.userId;
    _timer?.cancel();
    _timer = null;
    emit(const PhotoSyncState());
    if (_userId == null) return;
    _timer = Timer.periodic(retryEvery, (_) => add(const PhotoSyncRequested()));
    add(const PhotoSyncRequested());
  }

  Future<void> _onRequested(
    PhotoSyncRequested event,
    Emitter<PhotoSyncState> emit,
  ) async {
    final userId = _userId;
    if (userId == null) return;
    final paths = await _mine(userId);
    if (paths.isEmpty) {
      emit(const PhotoSyncState());
      return;
    }
    emit(PhotoSyncState(waiting: paths.length, isSyncing: true));
    var left = paths.length;
    for (final path in paths) {
      if (_userId != userId) return; // Signed out meanwhile.
      try {
        if (await _sync(userId, path)) left--;
      } on StorageFailure catch (e) {
        // Still offline (or the storage refused): try again later.
        if (e.isOffline) break;
      } catch (e, stack) {
        _crashes.recordError(e, stack, reason: 'photo_sync');
      }
      emit(PhotoSyncState(waiting: left, isSyncing: true));
    }
    emit(PhotoSyncState(waiting: (await _mine(userId)).length));
  }

  /// Uploads one waiting photo. Returns whether it left the queue.
  Future<bool> _sync(String userId, String path) async {
    final pending = StoredPhoto.pending(path);
    final uploaded = await _queue.uploadPending(path);
    // Shown from the device right away, no download needed.
    try {
      await _cache.put(uploaded.url, await _queue.readPending(path));
    } on Exception {
      // Only the cache; the photo will be downloaded when shown.
    }

    final inTrips = await _trips.replacePhoto(userId, pending, uploaded);
    final inProfile = await _profiles.replacePhoto(userId, pending, uploaded);
    if (inProfile) await _auth.updateProfile(photoUrl: uploaded.url);
    if (inTrips || inProfile) {
      await _queue.discardPending(path);
      return true;
    }

    // Not used by any record yet: a form is still open — or was left
    // without saving long ago.
    final since = await _queue.pendingSince(path);
    if (DateTime.now().difference(since) > orphanAfter) {
      await _queue.discardPending(path);
      await _storage.delete(path);
      return true;
    }
    return false;
  }

  /// Waiting photos of [userId] (the rules let a user write only own
  /// records, so other accounts' photos wait for their owner).
  Future<List<String>> _mine(String userId) async => [
    for (final path in await _queue.pendingPaths())
      if (path.startsWith('users/$userId/')) path,
  ];

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}

sealed class PhotoSyncEvent {
  const PhotoSyncEvent();
}

/// Sign-in (start syncing this user's photos) or sign-out (`null`).
final class PhotoSyncUserChanged extends PhotoSyncEvent {
  const PhotoSyncUserChanged(this.userId);

  final String? userId;
}

/// Try to upload the waiting photos now (network is back, a photo was
/// queued, or the periodic retry).
final class PhotoSyncRequested extends PhotoSyncEvent {
  const PhotoSyncRequested();
}

final class PhotoSyncState {
  const PhotoSyncState({this.waiting = 0, this.isSyncing = false});

  /// Photos still on the device only.
  final int waiting;
  final bool isSyncing;
}
