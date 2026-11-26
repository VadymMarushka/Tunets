import 'dart:typed_data';

import 'package:supabase/supabase.dart';

import '../models/stored_photo.dart';

/// Upload or delete in the cloud file storage failed.
class StorageFailure implements Exception {
  const StorageFailure(this.message, {this.isOffline = false});

  final String message;

  /// The server couldn't be reached (no network), as opposed to the server
  /// refusing the request.
  final bool isOffline;

  static const notConfigured = StorageFailure(
    "Photo storage isn't configured in this build.",
  );

  @override
  String toString() => 'StorageFailure: $message';
}

/// Storage for the user's photos (FR-5): profile photo and catch photos.
/// Files are JPEG, already checked and shrunk by `PhotoProcessor`.
abstract interface class PhotoStorageRepository {
  /// Stores [bytes] as a new photo in [folder] of [userId] and returns its
  /// URL and path. An offline-capable implementation may return a
  /// [StoredPhoto.pending] photo instead of failing without network.
  /// Throws [StorageFailure].
  Future<StoredPhoto> upload({
    required String userId,
    required String folder,
    required Uint8List bytes,
  });

  /// Deletes the file at [path]; a missing file is not an error.
  Future<void> delete(String path);
}

/// Bucket path for a new photo: `users/<uid>/<folder>/<ms timestamp>.jpg`.
/// Fixed before the upload, so a photo taken offline keeps it.
String newPhotoPath(String userId, String folder, [DateTime? now]) =>
    'users/$userId/$folder/${(now ?? DateTime.now()).millisecondsSinceEpoch}'
    '.jpg';

/// A remote file bucket with fixed paths (what the offline queue needs).
abstract interface class PhotoBucket {
  /// Uploads [bytes] to [path]; uploading the same path again is not an
  /// error. Throws [StorageFailure] (`isOffline` without network).
  Future<StoredPhoto> put(String path, Uint8List bytes);

  Future<void> delete(String path);
}

/// Photos in Supabase Storage: public bucket `photos`, files at
/// [newPhotoPath].
///
/// The app signs in with Firebase, not Supabase, so requests use the
/// project's public (anon / publishable) key; what that key may do is
/// limited by the bucket's Storage Policies (`supabase/storage_policies.sql`).
class SupabasePhotoStorageRepository
    implements PhotoStorageRepository, PhotoBucket {
  SupabasePhotoStorageRepository({required String url, required String anonKey})
    : _client = url.isEmpty || anonKey.isEmpty
          ? null
          : SupabaseClient(projectUrl(url), anonKey);

  /// `https://<ref>.supabase.co` — the dashboard also shows API URLs with
  /// a path (`…/rest/v1/`), which would send Storage calls to the database
  /// API, so only the origin is kept.
  static String projectUrl(String url) => Uri.parse(url.trim()).origin;

  static const bucket = 'photos';

  static const uploadTimeout = Duration(seconds: 25);

  final SupabaseClient? _client;

  StorageFileApi get _bucket {
    final client = _client;
    if (client == null) throw StorageFailure.notConfigured;
    return client.storage.from(bucket);
  }

  @override
  Future<StoredPhoto> upload({
    required String userId,
    required String folder,
    required Uint8List bytes,
  }) => put(newPhotoPath(userId, folder), bytes);

  /// Uploads [bytes] to [path]. Uploading the same path again (a retry
  /// after a lost answer) is not an error: the file is already there.
  @override
  Future<StoredPhoto> put(String path, Uint8List bytes) async {
    try {
      await _bucket
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              // Files never change (a new photo gets a new path), so they can
              // be cached for a long time.
              cacheControl: '31536000',
            ),
          )
          // A weak signal at the water can stall a request for minutes; after
          // this long the photo goes to the offline queue instead.
          .timeout(uploadTimeout);
    } on StorageFailure {
      rethrow;
    } on StorageException catch (e) {
      if (!_alreadyExists(e)) {
        throw StorageFailure("Couldn't upload the photo: ${e.message}");
      }
    } on Exception {
      // SocketException, http ClientException, TLS errors: the server
      // can't be reached.
      throw const StorageFailure(
        "Couldn't upload the photo: no internet connection.",
        isOffline: true,
      );
    }
    return StoredPhoto(url: _bucket.getPublicUrl(path), path: path);
  }

  static bool _alreadyExists(StorageException e) =>
      e.statusCode == '409' ||
      e.error == 'Duplicate' ||
      e.message.toLowerCase().contains('already exists');

  @override
  Future<void> delete(String path) async {
    try {
      await _bucket.remove([path]);
    } on StorageFailure {
      rethrow;
    } on StorageException catch (e) {
      throw StorageFailure("Couldn't delete the photo: ${e.message}");
    } on Exception {
      throw const StorageFailure(
        "Couldn't delete the photo: no internet connection.",
        isOffline: true,
      );
    }
  }
}
