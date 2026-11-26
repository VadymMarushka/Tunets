import 'dart:typed_data';

import 'package:supabase/supabase.dart';

import '../models/stored_photo.dart';

/// Upload or delete in the cloud file storage failed.
class StorageFailure implements Exception {
  const StorageFailure(this.message);

  final String message;

  static const notConfigured = StorageFailure(
    "Photo storage isn't configured in this build.",
  );

  @override
  String toString() => 'StorageFailure: $message';
}

/// Cloud storage for the user's photos (FR-5): profile photo and catch
/// photos. Files are JPEG, already checked and shrunk by `PhotoProcessor`.
abstract interface class PhotoStorageRepository {
  /// Uploads [bytes] as a new file in [folder] of [userId] and returns its
  /// public URL and path. Throws [StorageFailure].
  Future<StoredPhoto> upload({
    required String userId,
    required String folder,
    required Uint8List bytes,
  });

  /// Deletes the file at [path]; a missing file is not an error.
  Future<void> delete(String path);
}

/// [PhotoStorageRepository] on Supabase Storage: public bucket `photos`,
/// files at `users/<uid>/<folder>/<timestamp>.jpg`.
///
/// The app signs in with Firebase, not Supabase, so requests use the
/// project's public (anon) key; what that key may do is limited by the
/// bucket's Storage Policies (see `supabase/storage_policies.sql`).
class SupabasePhotoStorageRepository implements PhotoStorageRepository {
  SupabasePhotoStorageRepository({required String url, required String anonKey})
    : _client = url.isEmpty || anonKey.isEmpty
          ? null
          : SupabaseClient(url, anonKey);

  static const bucket = 'photos';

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
  }) async {
    final path =
        'users/$userId/$folder/${DateTime.now().millisecondsSinceEpoch}.jpg';
    try {
      await _bucket.uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(
          contentType: 'image/jpeg',
          // Files never change (a new photo gets a new path), so they can
          // be cached for a long time.
          cacheControl: '31536000',
        ),
      );
      return StoredPhoto(url: _bucket.getPublicUrl(path), path: path);
    } on StorageFailure {
      rethrow;
    } on StorageException catch (e) {
      throw StorageFailure("Couldn't upload the photo: ${e.message}");
    } on Exception {
      // SocketException, http ClientException, TLS errors: the server
      // can't be reached.
      throw const StorageFailure(
        "Couldn't upload the photo: no internet connection.",
      );
    }
  }

  @override
  Future<void> delete(String path) async {
    try {
      await _bucket.remove([path]);
    } on StorageFailure {
      rethrow;
    } on StorageException catch (e) {
      throw StorageFailure("Couldn't delete the photo: ${e.message}");
    } on Exception {
      // SocketException, http ClientException, TLS errors: the server
      // can't be reached.
      throw const StorageFailure(
        "Couldn't delete the photo: no internet connection.",
      );
    }
  }
}
