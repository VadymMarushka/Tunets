import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../models/stored_photo.dart';
import 'photo_storage_repository.dart';

/// Photos taken offline, waiting on the device to be uploaded.
abstract interface class PendingPhotoQueue {
  /// Bucket paths of the waiting photos (`users/<uid>/<folder>/<id>.jpg`).
  Future<List<String>> pendingPaths();

  /// When the photo at [path] was put into the queue.
  Future<DateTime> pendingSince(String path);

  /// Uploads the waiting photo at [path] and returns the real photo (it
  /// stays in the queue until [discardPending]). Throws [StorageFailure].
  Future<StoredPhoto> uploadPending(String path);

  /// The device copy, e.g. to put into the photo cache after the upload.
  Future<Uint8List> readPending(String path);

  /// Removes the photo from the queue (deletes the device copy).
  Future<void> discardPending(String path);
}

/// Photo storage for a fishing app: works without network.
///
/// Online, photos go straight to Supabase Storage. Offline, the photo is
/// saved on the device under the same bucket path it will get
/// (`<app support>/pending_photos/users/<uid>/<folder>/<id>.jpg`) and a
/// [StoredPhoto.pending] is returned at once, so the trip can be saved and
/// shows the photo. `PhotoSyncBloc` uploads the queue later.
class OfflineFirstPhotoStorage
    implements PhotoStorageRepository, PendingPhotoQueue {
  OfflineFirstPhotoStorage(
    this._remote, {
    Future<Directory> Function()? directory,
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final PhotoBucket _remote;
  final Future<Directory> Function() _directory;

  Future<Directory> _root() async {
    final dir = await _directory();
    return Directory(
      '${dir.path}${Platform.pathSeparator}${StoredPhoto.pendingFolder}',
    );
  }

  Future<File> _file(String path) async {
    final root = await _root();
    final local = path.split('/').join(Platform.pathSeparator);
    return File('${root.path}${Platform.pathSeparator}$local');
  }

  @override
  Future<StoredPhoto> upload({
    required String userId,
    required String folder,
    required Uint8List bytes,
  }) async {
    final path = newPhotoPath(userId, folder);
    try {
      return await _remote.put(path, bytes);
    } on StorageFailure catch (e) {
      if (!e.isOffline) rethrow;
    }
    // No network: keep it on the device, upload later.
    final file = await _file(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return StoredPhoto.pending(path);
  }

  @override
  Future<void> delete(String path) async {
    final file = await _file(path);
    final wasPending = await file.exists();
    if (wasPending) await file.delete();
    try {
      await _remote.delete(path);
    } on StorageFailure catch (e) {
      // A photo that never left the device has nothing to delete remotely.
      if (!(wasPending && e.isOffline)) rethrow;
    }
  }

  @override
  Future<List<String>> pendingPaths() async {
    final root = await _root();
    if (!await root.exists()) return const [];
    final paths = <String>[];
    await for (final entity in root.list(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.jpg')) continue;
      final relative = entity.path.substring(root.path.length + 1);
      paths.add(relative.split(Platform.pathSeparator).join('/'));
    }
    paths.sort(); // Oldest first (the file name is a timestamp).
    return paths;
  }

  @override
  Future<DateTime> pendingSince(String path) async =>
      (await _file(path)).lastModified();

  @override
  Future<Uint8List> readPending(String path) async =>
      (await _file(path)).readAsBytes();

  @override
  Future<StoredPhoto> uploadPending(String path) async =>
      _remote.put(path, await readPending(path));

  @override
  Future<void> discardPending(String path) async {
    final file = await _file(path);
    if (await file.exists()) await file.delete();
  }
}
