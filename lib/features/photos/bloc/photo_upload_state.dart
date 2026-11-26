part of 'photo_upload_bloc.dart';

sealed class PhotoUploadState {
  const PhotoUploadState();

  /// The photo to save with the record, or `null` (no photo / not ready).
  StoredPhoto? get photo => null;

  /// Checking, shrinking or uploading: the record can't be saved yet.
  bool get isBusy => false;
}

/// No photo ("Add photo").
final class PhotoEmpty extends PhotoUploadState {
  const PhotoEmpty();
}

/// Checking the format and size, shrinking the image. [photo] is the photo
/// shown before (kept if the new one fails).
final class PhotoProcessing extends PhotoUploadState {
  const PhotoProcessing([this.photo]);

  @override
  final StoredPhoto? photo;

  @override
  bool get isBusy => true;
}

/// Sending the file to the cloud storage (progress indicator).
final class PhotoUploading extends PhotoUploadState {
  const PhotoUploading([this.photo]);

  @override
  final StoredPhoto? photo;

  @override
  bool get isBusy => true;
}

/// In the storage: thumbnail with Replace / Remove.
final class PhotoUploaded extends PhotoUploadState {
  const PhotoUploaded(this.photo);

  @override
  final StoredPhoto photo;
}

/// The photo couldn't be used or uploaded; [canRetry] when the same file
/// can be sent again (network error), not when the file itself is wrong.
/// [photo] is the photo the slot had before, which stays.
final class PhotoUploadFailure extends PhotoUploadState {
  const PhotoUploadFailure(this.message, {required this.canRetry, this.photo});

  final String message;
  final bool canRetry;

  @override
  final StoredPhoto? photo;
}
