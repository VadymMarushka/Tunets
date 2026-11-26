import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/models/stored_photo.dart';

/// Keeps downloaded photos on the device, so photos seen once also show
/// offline: `<app support dir>/photo_cache/<sha1 of the URL>.jpg`.
///
/// Uploaded photos never change (a new photo gets a new URL), so a cached
/// file never goes stale and is only removed with [evict].
class PhotoCache {
  PhotoCache({Dio? dio, Future<Directory> Function()? directory})
    : _dio = dio ?? Dio(),
      _directory = directory ?? getApplicationSupportDirectory;

  final Dio _dio;
  final Future<Directory> Function() _directory;

  /// Downloads in progress, so two widgets showing the same photo share
  /// one download.
  final _pending = <String, Future<File>>{};

  Future<File> _fileFor(String url) async {
    final dir = await _directory();
    final name = sha1.convert(utf8.encode(url)).toString();
    final sep = Platform.pathSeparator;
    return File('${dir.path}${sep}photo_cache$sep$name.jpg');
  }

  /// The photo as a local file: from the cache, or downloaded now.
  /// Throws when it isn't cached and can't be downloaded (offline).
  Future<File> get(String url) {
    // Block body: `=> _pending.remove(url)` would return this very future
    // to whenComplete, which would then wait for itself forever.
    return _pending[url] ??= _get(url).whenComplete(() {
      _pending.remove(url);
    });
  }

  Future<File> _get(String url) async {
    // A photo taken offline: shown from the upload queue on the device.
    final pendingPath = StoredPhoto.pendingPathOf(url);
    if (pendingPath != null) {
      final dir = await _directory();
      final file = File(
        [
          dir.path,
          StoredPhoto.pendingFolder,
          ...pendingPath.split('/'),
        ].join(Platform.pathSeparator),
      );
      if (!await file.exists()) {
        throw FileSystemException('Waiting photo not found', file.path);
      }
      return file;
    }
    final file = await _fileFor(url);
    if (await file.exists()) return file;
    await file.parent.create(recursive: true);
    // Download to a temporary name first: an interrupted download must
    // not leave a broken file in the cache.
    final partial = File('${file.path}.part');
    await _dio.download(url, partial.path);
    return partial.rename(file.path);
  }

  /// Puts a just-uploaded photo into the cache, so it's never downloaded.
  Future<void> put(String url, Uint8List bytes) async {
    final file = await _fileFor(url);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  /// Removes a deleted photo from the cache.
  Future<void> evict(String url) async {
    final file = await _fileFor(url);
    if (await file.exists()) await file.delete();
  }
}
