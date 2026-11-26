import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:fishing_diary/core/services/photo_cache.dart';
import 'package:fishing_diary/data/repositories/species_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Firestore that is never reachable (the device is offline and has no
/// cached copy).
class OfflineFirestore extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
}

/// Serves fixed bytes for every download and counts the requests.
class BytesAdapter implements HttpClientAdapter {
  BytesAdapter(this.bytes);

  final List<int> bytes;
  var requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// Data kept on the device for offline use (LR6): the species list copy
/// and the photo cache.
void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('tunets_'));
  tearDown(() => dir.delete(recursive: true));

  group('CachedSpeciesRepository', () {
    test('online: loads from Firestore in order and keeps a copy', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('species').add({'name': 'Perch', 'order': 2});
      await db.collection('species').add({'name': 'Pike', 'order': 1});

      final species = await CachedSpeciesRepository(
        firestore: db,
        directory: () async => dir,
      ).loadSpecies();

      expect(species, ['Pike', 'Perch']);
      expect(File('${dir.path}/species.json').existsSync(), isTrue);
    });

    test('offline: the copy from the last load is used', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('species').add({'name': 'Carp', 'order': 1});
      await CachedSpeciesRepository(
        firestore: db,
        directory: () async => dir,
      ).loadSpecies();

      final offline = await CachedSpeciesRepository(
        firestore: OfflineFirestore(),
        directory: () async => dir,
      ).loadSpecies();
      expect(offline, ['Carp']);
    });

    test('offline with no copy yet: an empty list, no crash', () async {
      final species = await CachedSpeciesRepository(
        firestore: OfflineFirestore(),
        directory: () async => dir,
      ).loadSpecies();
      expect(species, isEmpty);
    });
  });

  group('PhotoCache', () {
    const url = 'https://storage.test/users/u1/catches/1.jpg';

    test('downloads a photo once, then serves the file', () async {
      final adapter = BytesAdapter([1, 2, 3]);
      final cache = PhotoCache(
        dio: Dio()..httpClientAdapter = adapter,
        directory: () async => dir,
      );

      final first = await cache.get(url);
      final second = await cache.get(url);
      expect(await first.readAsBytes(), [1, 2, 3]);
      expect(second.path, first.path);
      expect(adapter.requests, 1);
    });

    test('an uploaded photo is cached without a download; evict removes '
        'it', () async {
      final adapter = BytesAdapter([9]);
      final cache = PhotoCache(
        dio: Dio()..httpClientAdapter = adapter,
        directory: () async => dir,
      );

      await cache.put(url, Uint8List.fromList([4, 5]));
      final file = await cache.get(url);
      expect(await file.readAsBytes(), [4, 5]);
      expect(adapter.requests, 0);

      await cache.evict(url);
      expect(file.existsSync(), isFalse);
    });
  });
}
