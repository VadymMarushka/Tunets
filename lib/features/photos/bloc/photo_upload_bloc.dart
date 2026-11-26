import 'dart:typed_data';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/crash_reporter.dart';
import '../../../core/services/photo_cache.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/photo_processor.dart';
import '../../../data/models/stored_photo.dart';
import '../../../data/repositories/photo_storage_repository.dart';

part 'photo_upload_event.dart';
part 'photo_upload_state.dart';

/// One photo slot (FR-5): a catch row in the trip form or the profile
/// photo dialog.
///
/// pick → check & shrink ([PhotoProcessor]) → upload to the cloud
/// storage ([PhotoStorageRepository]) → URL; an error offers Retry with
/// the same file.
///
/// Files uploaded by this slot but never saved (replaced, removed, or the
/// form was cancelled) are deleted again, so the storage keeps only photos
/// that some record points to. The slot's [initial] photo belongs to the
/// saved record and is left alone: whoever saves the record deletes it
/// when it's no longer used.
class PhotoUploadBloc extends Bloc<PhotoUploadEvent, PhotoUploadState> {
  PhotoUploadBloc({
    required this._userId,
    required this._folder,
    required this._storage,
    required this._cache,
    required this._crashes,
    this._processor = const PhotoProcessor(),
    StoredPhoto? initial,
  }) : _initial = initial,
       super(initial == null ? const PhotoEmpty() : PhotoUploaded(initial)) {
    // One operation at a time, in order (pick, then remove, …).
    on<PhotoUploadEvent>(_onEvent, transformer: sequential());
  }

  final String _userId;

  /// Storage folder: `catches` or `profile`.
  final String _folder;
  final PhotoStorageRepository _storage;
  final PhotoCache _cache;
  final CrashReporter _crashes;
  final PhotoProcessor _processor;
  final StoredPhoto? _initial;

  /// The last picked file, for Retry.
  Uint8List? _picked;

  /// The current photo, when this slot uploaded it (not yet saved anywhere).
  StoredPhoto? get _ownUpload {
    final current = state.photo;
    return current != _initial ? current : null;
  }

  Future<void> _onEvent(
    PhotoUploadEvent event,
    Emitter<PhotoUploadState> emit,
  ) => switch (event) {
    PhotoPicked(:final bytes) => _upload(emit, bytes),
    PhotoUploadRetried() => _retry(emit),
    PhotoRemoved() => _remove(emit),
  };

  Future<void> _upload(Emitter<PhotoUploadState> emit, Uint8List bytes) async {
    _picked = bytes;
    final shown = state.photo;
    final previous = _ownUpload;
    emit(PhotoProcessing(shown));
    final Uint8List prepared;
    try {
      prepared = await _processor.prepare(bytes);
    } on PhotoFailure catch (e) {
      // A wrong file can't be retried, only replaced.
      _picked = null;
      emit(PhotoUploadFailure(e.message, canRetry: false, photo: shown));
      return;
    }
    emit(PhotoUploading(shown));
    try {
      final photo = await _storage.upload(
        userId: _userId,
        folder: _folder,
        bytes: prepared,
      );
      // Shown from the device cache right away, no download needed. (A
      // photo taken offline is shown from the upload queue instead.)
      if (!photo.isPending) {
        await _cache.put(photo.url, prepared).catchError((_) {});
      }
      emit(PhotoUploaded(photo));
      if (previous != null) await _delete(previous);
    } on StorageFailure catch (e) {
      emit(PhotoUploadFailure(e.message, canRetry: true, photo: shown));
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'upload_photo');
      emit(
        PhotoUploadFailure(
          AppStrings.unexpectedError,
          canRetry: true,
          photo: shown,
        ),
      );
    }
  }

  Future<void> _retry(Emitter<PhotoUploadState> emit) async {
    final picked = _picked;
    if (picked != null) await _upload(emit, picked);
  }

  Future<void> _remove(Emitter<PhotoUploadState> emit) async {
    final own = _ownUpload;
    _picked = null;
    emit(const PhotoEmpty());
    if (own != null) await _delete(own);
  }

  /// Closes the slot. With [discardDraft] (the form was left without
  /// saving), the photo this slot uploaded is deleted again: no record
  /// points to it. Not an event: events still queued are dropped on close.
  @override
  Future<void> close({bool discardDraft = false}) async {
    final own = discardDraft ? _ownUpload : null;
    await super.close();
    if (own != null) await _delete(own);
  }

  Future<void> _delete(StoredPhoto photo) async {
    try {
      await _storage.delete(photo.path);
      await _cache.evict(photo.url);
    } on StorageFailure {
      // Offline: the unused file stays in the storage; nothing to show.
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'delete_photo');
    }
  }
}
