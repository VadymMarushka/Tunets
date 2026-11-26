import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:fishing_diary/data/models/catch_entry.dart';
import 'package:fishing_diary/data/models/stored_photo.dart';
import 'package:fishing_diary/data/models/trip.dart';
import 'package:fishing_diary/data/models/user_profile.dart';
import 'package:fishing_diary/data/repositories/profile_repository.dart';
import 'package:fishing_diary/data/repositories/trips_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Cloud Firestore repositories against an in-memory Firestore
/// (`fake_cloud_firestore`): document layout, mapping and live updates.
void main() {
  late FakeFirebaseFirestore db;

  setUp(() => db = FakeFirebaseFirestore());

  final trip = Trip(
    id: '',
    dateTime: DateTime(2026, 10, 4, 6, 15),
    waterBody: 'Lake Svitiaz',
    weather: const Weather(
      temperatureC: 11,
      pressureHpa: 1019,
      windDirection: 'NW',
      windSpeed: 3,
    ),
    tackle: const ['Spinning rod 2.4 m'],
    catches: const [
      CatchEntry(
        species: 'Pike',
        weightKg: 2.3,
        count: 1,
        photo: StoredPhoto(
          url: 'https://x.supabase.co/storage/v1/object/public/photos/a.jpg',
          path: 'users/u1/catches/1.jpg',
        ),
      ),
      CatchEntry(species: 'Perch', weightKg: 0.4, count: 5),
    ],
    notes: 'Calm morning.',
  );

  group('FirestoreTripsRepository', () {
    late FirestoreTripsRepository repo;

    setUp(() => repo = FirestoreTripsRepository(firestore: db));

    test(
      'a trip is a document in users/{uid}/trips with typed fields',
      () async {
        final added = await repo.addTrip('u1', trip);
        // Writes aren't awaited (offline-friendly); let the fake apply it.
        await pumpEventQueue();

        final doc = await db
            .collection('users')
            .doc('u1')
            .collection('trips')
            .doc(added.id)
            .get();
        final data = doc.data()!;
        expect(data['dateTime'], isA<Timestamp>());
        expect(data['waterBody'], 'Lake Svitiaz');
        expect(data['weather'], {
          'temperatureC': 11,
          'pressureHpa': 1019,
          'windDirection': 'NW',
          'windSpeed': 3,
        });
        expect((data['catches'] as List).first, {
          'species': 'Pike',
          'weightKg': 2.3,
          'count': 1,
          'photoUrl': trip.catches.first.photo!.url,
          'photoPath': 'users/u1/catches/1.jpg',
        });
        expect(data, contains('createdAt'));
        expect(data.containsKey('id'), isFalse, reason: 'the id is the doc id');
      },
    );

    test('the stream delivers the trips back, newest first', () async {
      await repo.addTrip('u1', trip);
      await repo.addTrip(
        'u1',
        Trip(
          id: '',
          dateTime: DateTime(2026, 10, 20),
          waterBody: 'Dnister River',
          weather: trip.weather,
        ),
      );
      await pumpEventQueue();

      final snapshot = await repo.watchTrips('u1').first;
      expect(snapshot.trips.map((t) => t.waterBody), [
        'Dnister River',
        'Lake Svitiaz',
      ]);
      final svitiaz = snapshot.trips.last;
      expect(svitiaz.dateTime, trip.dateTime);
      expect(svitiaz.totalKg, closeTo(4.3, 1e-9));
      expect(svitiaz.photos.single.path, 'users/u1/catches/1.jpg');
    });

    test('update and delete change the live list', () async {
      final added = await repo.addTrip('u1', trip);
      await pumpEventQueue();
      final lists = repo
          .watchTrips('u1')
          .map((s) => [for (final t in s.trips) t.waterBody])
          .take(3)
          .toList();
      await pumpEventQueue();

      await repo.updateTrip(
        'u1',
        Trip(
          id: added.id,
          dateTime: trip.dateTime,
          waterBody: 'Shatsk Pond',
          weather: trip.weather,
        ),
      );
      await pumpEventQueue();
      await repo.deleteTrip('u1', added.id);

      expect(await lists, [
        ['Lake Svitiaz'],
        ['Shatsk Pond'],
        <String>[],
      ]);
    });

    test("users don't see each other's trips", () async {
      await repo.addTrip('u1', trip);
      await pumpEventQueue();
      expect((await repo.watchTrips('u2').first).trips, isEmpty);
    });
  });

  group('FirestoreProfileRepository', () {
    late FirestoreProfileRepository repo;
    const user = UserProfile(uid: 'u1', name: 'Vadym', email: 'v@example.com');

    setUp(() => repo = FirestoreProfileRepository(firestore: db));

    test('the first sign-in creates users/{uid}', () async {
      await repo.ensureProfile(user);
      await pumpEventQueue();
      final data = (await db.collection('users').doc('u1').get()).data()!;
      expect(data['name'], 'Vadym');
      expect(data['email'], 'v@example.com');
      expect(data['phone'], isNull);
    });

    test('phone and photo are saved and watched', () async {
      await repo.ensureProfile(user);
      await pumpEventQueue();
      // Collect everything the live stream sends while the user edits.
      final seen = <ProfileDetails>[];
      final sub = repo.watchDetails('u1').listen(seen.add);

      await repo.saveDetails(
        'u1',
        name: 'Vadym',
        email: 'v@example.com',
        phone: ' +380 67 123 45 67 ',
      );
      await pumpEventQueue();
      expect(seen.last.phone, '+380 67 123 45 67');

      const photo = StoredPhoto(
        url: 'https://x/photos/2.jpg',
        path: 'users/u1/profile/2.jpg',
      );
      await repo.savePhoto('u1', photo);
      await pumpEventQueue();
      expect(seen.last.phone, '+380 67 123 45 67', reason: 'merge keeps it');
      expect(seen.last.photo, photo);
      await sub.cancel();
    });

    test('an empty phone is stored as null', () async {
      await repo.saveDetails('u1', name: 'V', email: 'v@x.com', phone: '  ');
      await pumpEventQueue();
      final data = (await db.collection('users').doc('u1').get()).data()!;
      expect(data['phone'], isNull);
    });
  });
}
