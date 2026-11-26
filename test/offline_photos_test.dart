import 'dart:io';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:fishing_diary/core/services/crash_reporter.dart';
import 'package:fishing_diary/core/services/photo_cache.dart';
import 'package:fishing_diary/data/models/catch_entry.dart';
import 'package:fishing_diary/data/models/stored_photo.dart';
import 'package:fishing_diary/data/models/trip.dart';
import 'package:fishing_diary/data/models/user_profile.dart';
import 'package:fishing_diary/data/repositories/offline_photo_storage.dart';
import 'package:fishing_diary/data/repositories/photo_storage_repository.dart';
import 'package:fishing_diary/data/repositories/trips_repository.dart';
import 'package:fishing_diary/features/photos/bloc/photo_sync_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// A bucket that can lose the network.
class FakeBucket implements PhotoBucket {
  final files = <String, Uint8List>{};
  var offline = false;

  void _check() {
    if (offline) {
      throw const StorageFailure('No internet connection.', isOffline: true);
    }
  }

  @override
  Future<StoredPhoto> put(String path, Uint8List bytes) async {
    _check();
    files[path] = bytes;
    return StoredPhoto(url: 'https://storage.test/$path', path: path);
  }

  @override
  Future<void> delete(String path) async {
    _check();
    files.remove(path);
  }
}

/// Photos taken without network (at the water): queued on the device,
/// shown from there, uploaded and linked to their records later.
void main() {
  final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]);

  group('OfflineFirstPhotoStorage', () {
    late Directory dir;
    late FakeBucket bucket;
    late OfflineFirstPhotoStorage storage;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tunets_');
      bucket = FakeBucket();
      storage = OfflineFirstPhotoStorage(bucket, directory: () async => dir);
    });
    tearDown(() => dir.delete(recursive: true));

    test('online: straight to the bucket', () async {
      final photo = await storage.upload(
        userId: 'u1',
        folder: 'catches',
        bytes: bytes,
      );
      expect(photo.isPending, isFalse);
      expect(bucket.files.keys, [photo.path]);
      expect(await storage.pendingPaths(), isEmpty);
    });

    test('offline: kept on the device and shown from there', () async {
      bucket.offline = true;
      final photo = await storage.upload(
        userId: 'u1',
        folder: 'catches',
        bytes: bytes,
      );
      expect(photo.isPending, isTrue);
      expect(photo.url, 'pending:${photo.path}');
      expect(await storage.pendingPaths(), [photo.path]);

      // The photo cache finds it in the queue.
      final file = await PhotoCache(directory: () async => dir).get(photo.url);
      expect(await file.readAsBytes(), bytes);

      // Back online: uploaded to the same path, then dropped from the queue.
      bucket.offline = false;
      final uploaded = await storage.uploadPending(photo.path);
      expect(uploaded.path, photo.path);
      expect(bucket.files[photo.path], bytes);
      await storage.discardPending(photo.path);
      expect(await storage.pendingPaths(), isEmpty);
    });

    test('deleting a queued photo offline just drops it', () async {
      bucket.offline = true;
      final photo = await storage.upload(
        userId: 'u1',
        folder: 'catches',
        bytes: bytes,
      );
      await storage.delete(photo.path); // No network, but no error either.
      expect(await storage.pendingPaths(), isEmpty);
    });
  });

  group('PhotoSyncBloc', () {
    late FakePhotoStorage storage;
    late FakeTripsRepository trips;
    late FakeProfileRepository profiles;
    late FakeAuthRepository auth;

    setUp(() {
      storage = FakePhotoStorage()..offline = true;
      trips = FakeTripsRepository(seed: []);
      profiles = FakeProfileRepository();
      auth = FakeAuthRepository(
        signedIn: const UserProfile(uid: 'u1', name: 'V', email: 'v@x.com'),
      );
    });

    PhotoSyncBloc build({Duration orphanAfter = const Duration(days: 1)}) =>
        PhotoSyncBloc(
          queue: storage,
          storage: storage,
          trips: trips,
          profiles: profiles,
          auth: auth,
          cache: testPhotoCache(),
          crashes: const NoopCrashReporter(),
          retryEvery: const Duration(hours: 1),
          orphanAfter: orphanAfter,
        );

    /// The state at the end of the next sync run (the reset on sign-in
    /// comes before it and is skipped).
    Future<PhotoSyncState> settle(PhotoSyncBloc bloc) => bloc.stream
        .skipWhile((s) => !s.isSyncing)
        .firstWhere((s) => !s.isSyncing);

    Future<Trip> tripWithPhoto(StoredPhoto photo) => trips.addTrip(
      'u1',
      Trip(
        id: '',
        dateTime: DateTime(2026, 11, 20, 7),
        waterBody: 'Svitiaz',
        weather: const Weather(
          temperatureC: 4,
          pressureHpa: 1001,
          windDirection: 'SW',
          windSpeed: 4,
        ),
        catches: [
          CatchEntry(species: 'Pike', weightKg: 2, count: 1, photo: photo),
        ],
      ),
    );

    test('at the water: the trip is saved with the queued photo; back '
        'home it is uploaded and the trip gets the real URL', () async {
      final queued = await storage.upload(
        userId: 'u1',
        folder: 'catches',
        bytes: bytes,
      );
      final trip = await tripWithPhoto(queued);

      final bloc = build()..add(const PhotoSyncUserChanged('u1'));
      // Still offline: nothing changes, the photo keeps waiting.
      expect((await settle(bloc)).waiting, 1);

      storage.offline = false;
      bloc.add(const PhotoSyncRequested());
      final done = await settle(bloc);
      expect(done.waiting, 0);

      final photo = trips.trips('u1').single.catches.single.photo!;
      expect(photo.isPending, isFalse);
      expect(photo.url, FakePhotoStorage.urlOf(queued.path));
      expect(trips.trips('u1').single.id, trip.id);
      expect(storage.files.keys, [queued.path]);
      expect(storage.queue, isEmpty);
      await bloc.close();
    });

    test(
      'a profile photo taken offline reaches Firestore and the account',
      () async {
        final queued = await storage.upload(
          userId: 'u1',
          folder: 'profile',
          bytes: bytes,
        );
        await profiles.savePhoto('u1', queued);
        storage.offline = false;

        final bloc = build()..add(const PhotoSyncUserChanged('u1'));
        await settle(bloc);

        final url = FakePhotoStorage.urlOf(queued.path);
        expect(profiles.details('u1').photo?.url, url);
        expect(auth.currentUser?.photoUrl, url);
        await bloc.close();
      },
    );

    test('a photo of a form that is still open keeps waiting; a long '
        'forgotten one is deleted', () async {
      await storage.upload(userId: 'u1', folder: 'catches', bytes: bytes);
      storage.offline = false;

      final keep = build()..add(const PhotoSyncUserChanged('u1'));
      expect((await settle(keep)).waiting, 1);
      await keep.close();

      final cleanup = build(orphanAfter: Duration.zero)
        ..add(const PhotoSyncUserChanged('u1'));
      await settle(cleanup);
      expect(storage.queue, isEmpty);
      expect(storage.files, isEmpty, reason: 'the uploaded copy is deleted');
      await cleanup.close();
    });
  });

  test('Firestore: replacePhoto swaps the pending photo in every trip that '
      'uses it', () async {
    final db = FakeFirebaseFirestore();
    final repo = FirestoreTripsRepository(firestore: db);
    const pending = StoredPhoto.pending('users/u1/catches/1.jpg');
    const uploaded = StoredPhoto(
      url: 'https://storage.test/users/u1/catches/1.jpg',
      path: 'users/u1/catches/1.jpg',
    );
    await repo.addTrip(
      'u1',
      Trip(
        id: '',
        dateTime: DateTime(2026, 11, 20),
        waterBody: 'Svitiaz',
        weather: const Weather(
          temperatureC: 4,
          pressureHpa: 1001,
          windDirection: 'SW',
          windSpeed: 4,
        ),
        catches: const [
          CatchEntry(species: 'Pike', weightKg: 2, count: 1, photo: pending),
          CatchEntry(species: 'Perch', weightKg: 0.3, count: 2),
        ],
      ),
    );
    await pumpEventQueue();

    expect(await repo.replacePhoto('u1', pending, uploaded), isTrue);
    await pumpEventQueue();
    final trip = (await repo.watchTrips('u1').first).trips.single;
    expect(trip.catches.first.photo, uploaded);
    expect(trip.catches.last.photo, isNull);
    expect(await repo.replacePhoto('u1', pending, uploaded), isFalse);
  });

  test('the trip photo: kept, cleared by an update, and swapped after an '
      'offline upload', () async {
    final db = FakeFirebaseFirestore();
    final repo = FirestoreTripsRepository(firestore: db);
    const pending = StoredPhoto.pending('users/u1/trips/5.jpg');
    const uploaded = StoredPhoto(
      url: 'https://storage.test/users/u1/trips/5.jpg',
      path: 'users/u1/trips/5.jpg',
    );
    final added = await repo.addTrip(
      'u1',
      Trip(
        id: '',
        dateTime: DateTime(2026, 11, 20),
        waterBody: 'Svitiaz',
        weather: const Weather(
          temperatureC: 4,
          pressureHpa: 1001,
          windDirection: 'SW',
          windSpeed: 4,
        ),
        photo: pending,
      ),
    );
    await pumpEventQueue();
    var trip = (await repo.watchTrips('u1').first).trips.single;
    expect(trip.photo, pending);
    expect(trip.coverPhoto, pending);

    expect(await repo.replacePhoto('u1', pending, uploaded), isTrue);
    await pumpEventQueue();
    trip = (await repo.watchTrips('u1').first).trips.single;
    expect(trip.photo, uploaded);
    expect(trip.photos, [uploaded]);

    await repo.updateTrip('u1', added.copyWith(clearPhoto: true));
    await pumpEventQueue();
    trip = (await repo.watchTrips('u1').first).trips.single;
    expect(trip.photo, isNull);
  });
}
