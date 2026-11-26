part of 'photo_upload_bloc.dart';

sealed class PhotoUploadEvent {
  const PhotoUploadEvent();
}

/// The user picked an image (camera, gallery, file dialog or drag & drop).
final class PhotoPicked extends PhotoUploadEvent {
  const PhotoPicked(this.bytes);

  final Uint8List bytes;
}

/// "Retry" after a failed upload: the same file again.
final class PhotoUploadRetried extends PhotoUploadEvent {
  const PhotoUploadRetried();
}

/// "Remove photo".
final class PhotoRemoved extends PhotoUploadEvent {
  const PhotoRemoved();
}
