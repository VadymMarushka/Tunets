import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:fishing_diary/app/bloc/auth_bloc.dart';
import 'package:fishing_diary/app/bloc/theme_bloc.dart';
import 'package:fishing_diary/core/services/analytics_service.dart';
import 'package:fishing_diary/core/services/crash_reporter.dart';
import 'package:fishing_diary/data/models/catch_entry.dart';
import 'package:fishing_diary/data/models/stored_photo.dart';
import 'package:fishing_diary/data/models/trip.dart';
import 'package:fishing_diary/data/models/trip_location.dart';
import 'package:fishing_diary/data/models/user_profile.dart';
import 'package:fishing_diary/data/repositories/location_repository.dart';
import 'package:fishing_diary/data/repositories/settings_repository.dart';
import 'package:fishing_diary/data/repositories/trips_repository.dart';
import 'package:fishing_diary/data/repositories/weather_repository.dart';
import 'package:fishing_diary/features/auth/bloc/auth_form_bloc.dart';
import 'package:fishing_diary/features/home/bloc/conditions_bloc.dart';
import 'package:fishing_diary/features/photos/bloc/photo_upload_bloc.dart';
import 'package:fishing_diary/features/profile/bloc/profile_bloc.dart';
import 'package:fishing_diary/features/trips/bloc/create_trip_bloc.dart';
import 'package:fishing_diary/features/trips/bloc/species_bloc.dart';
import 'package:fishing_diary/features/trips/bloc/trip_location_bloc.dart';
import 'package:fishing_diary/features/trips/bloc/trips_bloc.dart';
import 'package:fishing_diary/features/trips/bloc/update_trip_bloc.dart';
import 'package:fishing_diary/features/trips/bloc/weather_bloc.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'fakes.dart';

/// Business logic of every bloc, without any UI: events go in, the
/// expected sequence of states comes out.
void main() {
  const analytics = NoopAnalyticsService();
  const crashes = NoopCrashReporter();
  const vadym = UserProfile(uid: 'u1', name: 'Vadym', email: 'v@example.com');

  Trip trip(String id, DateTime date, {String waterBody = 'Lake Svitiaz'}) =>
      Trip(
        id: id,
        dateTime: date,
        waterBody: waterBody,
        weather: const Weather(
          temperatureC: 15,
          pressureHpa: 1015,
          windDirection: 'N',
          windSpeed: 2,
        ),
      );

  final older = trip('a', DateTime(2026, 5, 1));
  final newer = trip('b', DateTime(2026, 6, 1));

  group('AuthBloc', () {
    late FakeAuthRepository auth;

    blocTest<AuthBloc, AuthState>(
      'follows the session: signed out → signed in → signed out',
      build: () {
        auth = FakeAuthRepository();
        return AuthBloc(auth: auth, analytics: analytics);
      },
      act: (bloc) async {
        bloc.add(const AuthSubscriptionRequested());
        await Future<void>.delayed(Duration.zero);
        // Signing in happens elsewhere (AuthFormBloc); this bloc only
        // follows the repository's stream.
        await auth.signIn(
          email: 'v@example.com',
          password: FakeAuthRepository.password,
        );
        await Future<void>.delayed(Duration.zero);
        bloc.add(const AuthSignOutRequested());
      },
      expect: () => [
        const AuthState.unauthenticated(),
        isA<AuthState>()
            .having((s) => s.status, 'status', AuthStatus.authenticated)
            .having((s) => s.user?.name, 'name', 'Vadym'),
        const AuthState.unauthenticated(),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'a restored session goes straight to authenticated',
      build: () => AuthBloc(
        auth: FakeAuthRepository(signedIn: vadym),
        analytics: analytics,
      ),
      act: (bloc) => bloc.add(const AuthSubscriptionRequested()),
      expect: () => [const AuthState.authenticated(vadym)],
    );
  });

  group('AuthFormBloc', () {
    AuthFormBloc build() => AuthFormBloc(
      auth: FakeAuthRepository(),
      analytics: analytics,
      crashes: crashes,
    );

    blocTest<AuthFormBloc, AuthFormState>(
      'sign in: loading → success',
      build: build,
      act: (bloc) => bloc.add(
        const SignInSubmitted(
          email: 'v@example.com',
          password: FakeAuthRepository.password,
        ),
      ),
      expect: () => [
        const AuthFormState.loading(),
        const AuthFormState.success(),
      ],
    );

    blocTest<AuthFormBloc, AuthFormState>(
      'wrong password: loading → failure with a readable message',
      build: build,
      act: (bloc) => bloc.add(
        const SignInSubmitted(
          email: 'v@example.com',
          password: FakeAuthRepository.wrongPassword,
        ),
      ),
      expect: () => [
        const AuthFormState.loading(),
        const AuthFormState.failure('Incorrect email or password. Try again.'),
      ],
    );

    blocTest<AuthFormBloc, AuthFormState>(
      'registration: loading → success',
      build: build,
      act: (bloc) => bloc.add(
        const RegisterSubmitted(
          name: 'Olena',
          email: 'olena@example.com',
          password: 'fishing2026',
        ),
      ),
      expect: () => [
        const AuthFormState.loading(),
        const AuthFormState.success(),
      ],
    );

    blocTest<AuthFormBloc, AuthFormState>(
      'password reset: success carries the trimmed email',
      build: build,
      act: (bloc) =>
          bloc.add(const PasswordResetRequested(email: ' v@example.com ')),
      expect: () => [
        const AuthFormState.loading(),
        const AuthFormState.success(email: 'v@example.com'),
      ],
    );
  });

  group('ProfileBloc', () {
    late FakeAuthRepository auth;
    late FakeProfileRepository profiles;
    late FakePhotoStorage storage;

    setUp(() {
      auth = FakeAuthRepository(signedIn: vadym);
      profiles = FakeProfileRepository();
      storage = FakePhotoStorage();
    });

    ProfileBloc build() => ProfileBloc(
      auth: auth,
      profiles: profiles,
      photos: storage,
      photoCache: testPhotoCache(),
      analytics: analytics,
      crashes: crashes,
    );

    test('merges the account with the Firestore details, saves name and '
        'phone', () async {
      await profiles.saveDetails(
        'u1',
        name: 'Vadym',
        email: 'v@example.com',
        phone: '+380 67 000 00 00',
      );
      final bloc = build()..add(const ProfileStarted());
      final loaded = await bloc.stream.firstWhere((s) => s.user?.phone != null);
      expect(loaded.user?.name, 'Vadym');
      expect(loaded.user?.phone, '+380 67 000 00 00');

      bloc.add(
        const ProfileSaved(name: '  Vadym M.  ', phone: '+380 50 111 22 33'),
      );
      final saved = await bloc.stream.firstWhere((s) => s.result != null);
      expect(saved.result?.isSuccess, isTrue);
      expect(saved.user?.name, 'Vadym M.');
      expect(profiles.details('u1').phone, '+380 50 111 22 33');
      await bloc.close();
    });

    blocTest<ProfileBloc, ProfileState>(
      'nothing changed: an info result, no request',
      build: build,
      seed: () => const ProfileState(user: vadym),
      act: (bloc) => bloc.add(const ProfileSaved(name: 'Vadym', phone: '')),
      expect: () => [
        isA<ProfileState>()
            .having(
              (s) => s.result?.message,
              'message',
              'Nothing to save: '
                  'no changes.',
            )
            .having((s) => s.action, 'action', ProfileAction.none),
      ],
    );

    test('a new photo replaces the old one, which is deleted', () async {
      const old = StoredPhoto(
        url: 'https://storage.test/users/u1/profile/1.jpg',
        path: 'users/u1/profile/1.jpg',
      );
      const fresh = StoredPhoto(
        url: 'https://storage.test/users/u1/profile/2.jpg',
        path: 'users/u1/profile/2.jpg',
      );
      await profiles.savePhoto('u1', old);
      final bloc = build()..add(const ProfileStarted());
      await bloc.stream.firstWhere((s) => s.user?.photoPath == old.path);

      bloc.add(const ProfilePhotoChanged(fresh));
      final done = await bloc.stream.firstWhere((s) => s.result != null);
      expect(done.result?.isSuccess, isTrue);
      expect(done.user?.photoUrl, fresh.url);
      expect(auth.currentUser?.photoUrl, fresh.url);
      expect(profiles.details('u1').photo, fresh);
      expect(storage.deleted, [old.path]);
      await bloc.close();
    });

    blocTest<ProfileBloc, ProfileState>(
      'wrong current password ends with an error result',
      build: build,
      seed: () => const ProfileState(user: vadym),
      act: (bloc) => bloc.add(
        const ProfilePasswordChangeRequested(
          currentPassword: 'not-mine',
          newPassword: 'brand-new-pass',
        ),
      ),
      expect: () => [
        isA<ProfileState>().having(
          (s) => s.action,
          'action',
          ProfileAction.changingPassword,
        ),
        isA<ProfileState>()
            .having((s) => s.result?.isSuccess, 'success', false)
            .having(
              (s) => s.result?.message,
              'message',
              'The current password is incorrect.',
            ),
      ],
    );
  });

  group('TripsBloc', () {
    late FakeTripsRepository repository;
    late FakePhotoStorage storage;

    setUp(() {
      repository = FakeTripsRepository(seed: [older, newer]);
      storage = FakePhotoStorage();
    });

    TripsBloc build() => TripsBloc(
      trips: repository,
      photos: storage,
      photoCache: testPhotoCache(),
      crashes: crashes,
    );

    List<String> ids(TripsState state) => [for (final t in state.trips) t.id];

    blocTest<TripsBloc, TripsState>(
      'sign-in watches the trips, newest first',
      build: build,
      act: (bloc) => bloc.add(const TripsUserChanged('u1')),
      expect: () => [
        isA<TripsState>().having(
          (s) => s.status,
          'status',
          TripsStatus.loading,
        ),
        isA<TripsState>()
            .having((s) => s.status, 'status', TripsStatus.success)
            .having(ids, 'ids', ['b', 'a'])
            .having((s) => s.isOffline, 'offline', false),
      ],
    );

    blocTest<TripsBloc, TripsState>(
      'changes in the storage (another screen or device) show up live',
      build: build,
      act: (bloc) async {
        bloc.add(const TripsUserChanged('u1'));
        await Future<void>.delayed(Duration.zero);
        await repository.addTrip('u1', trip('', DateTime(2026, 7, 1)));
        await Future<void>.delayed(Duration.zero);
        await repository.deleteTrip('u1', 'b');
      },
      skip: 2, // loading + the first list
      expect: () => [
        isA<TripsState>().having(ids, 'after add', ['new-1', 'b', 'a']),
        isA<TripsState>().having(ids, 'after delete', ['new-1', 'a']),
      ],
    );

    blocTest<TripsBloc, TripsState>(
      'offline: the list stays, flagged as coming from the device cache',
      build: build,
      act: (bloc) async {
        bloc.add(const TripsUserChanged('u1'));
        await Future<void>.delayed(Duration.zero);
        repository.goOffline();
      },
      skip: 2,
      expect: () => [
        isA<TripsState>()
            .having(ids, 'ids', ['b', 'a'])
            .having((s) => s.isOffline, 'offline', true),
      ],
    );

    blocTest<TripsBloc, TripsState>(
      'deleting a trip also deletes its catch photos',
      build: () {
        repository = FakeTripsRepository(
          seed: [
            trip('p', DateTime(2026, 8, 1)).copyWith(
              catches: const [
                CatchEntry(
                  species: 'Pike',
                  weightKg: 2,
                  count: 1,
                  photo: StoredPhoto(
                    url: 'https://storage.test/users/u1/catches/9.jpg',
                    path: 'users/u1/catches/9.jpg',
                  ),
                ),
              ],
            ),
          ],
        );
        return build();
      },
      act: (bloc) async {
        bloc.add(const TripsUserChanged('u1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(TripDeleted(bloc.state.byId('p')!));
      },
      skip: 2,
      wait: const Duration(milliseconds: 50),
      expect: () => [isA<TripsState>().having(ids, 'ids', isEmpty)],
      verify: (_) => expect(storage.deleted, ['users/u1/catches/9.jpg']),
    );

    blocTest<TripsBloc, TripsState>(
      'a load error becomes the failure state',
      build: () {
        repository.failWith = const TripsFailure("Couldn't load your trips.");
        return build();
      },
      act: (bloc) => bloc.add(const TripsUserChanged('u1')),
      expect: () => [
        isA<TripsState>().having(
          (s) => s.status,
          'status',
          TripsStatus.loading,
        ),
        isA<TripsState>()
            .having((s) => s.status, 'status', TripsStatus.failure)
            .having((s) => s.error, 'error', "Couldn't load your trips."),
      ],
    );

    blocTest<TripsBloc, TripsState>(
      'sign-out clears the list',
      build: build,
      act: (bloc) async {
        bloc.add(const TripsUserChanged('u1'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const TripsUserChanged(null));
      },
      skip: 2,
      expect: () => [
        isA<TripsState>()
            .having((s) => s.status, 'status', TripsStatus.initial)
            .having((s) => s.trips, 'trips', isEmpty),
      ],
    );

    test('water body suggestions: own places, newest first, no repeats', () {
      final state = TripsState(
        status: TripsStatus.success,
        trips: [
          trip('3', DateTime(2026, 9, 3), waterBody: 'Dnister River'),
          trip('2', DateTime(2026, 9, 2), waterBody: 'lake svitiaz'),
          trip('1', DateTime(2026, 9, 1)),
        ],
      );
      expect(state.waterBodies, ['Dnister River', 'lake svitiaz']);
    });
  });

  group('CreateTripBloc', () {
    late FakeTripsRepository repository;

    setUp(() => repository = FakeTripsRepository(seed: []));

    CreateTripBloc build() => CreateTripBloc(
      userId: 'u1',
      trips: repository,
      analytics: analytics,
      crashes: crashes,
    );

    blocTest<CreateTripBloc, CreateTripState>(
      'stores the trip and returns it with its new id',
      build: build,
      act: (bloc) => bloc.add(CreateTripRequested(older)),
      expect: () => [
        isA<TripCreatingState>(),
        isA<TripCreateSuccessState>().having((s) => s.trip.id, 'id', 'new-1'),
      ],
      verify: (_) =>
          expect(repository.trips('u1').single.waterBody, older.waterBody),
    );

    blocTest<CreateTripBloc, CreateTripState>(
      'a storage error keeps the form open with the message',
      build: () {
        repository.failWith = const TripsFailure('Access denied.');
        return build();
      },
      act: (bloc) => bloc.add(CreateTripRequested(older)),
      expect: () => [
        isA<TripCreatingState>(),
        isA<TripCreateErrorState>().having(
          (s) => s.message,
          'message',
          'Access denied.',
        ),
      ],
    );
  });

  group('UpdateTripBloc', () {
    const kept = StoredPhoto(
      url: 'https://storage.test/users/u1/catches/1.jpg',
      path: 'users/u1/catches/1.jpg',
    );
    const removed = StoredPhoto(
      url: 'https://storage.test/users/u1/catches/2.jpg',
      path: 'users/u1/catches/2.jpg',
    );
    final original = trip('t', DateTime(2026, 8, 1)).copyWith(
      catches: const [
        CatchEntry(species: 'Pike', weightKg: 2, count: 1, photo: kept),
        CatchEntry(species: 'Perch', weightKg: 0.3, count: 4, photo: removed),
      ],
    );
    final edited = original.copyWith(catches: [original.catches.first]);

    late FakeTripsRepository repository;
    late FakePhotoStorage storage;

    setUp(() {
      repository = FakeTripsRepository(seed: [original]);
      storage = FakePhotoStorage();
    });

    UpdateTripBloc build() => UpdateTripBloc(
      userId: 'u1',
      trips: repository,
      photos: storage,
      photoCache: testPhotoCache(),
      analytics: analytics,
      crashes: crashes,
    );

    blocTest<UpdateTripBloc, UpdateTripState>(
      'stores the edit and deletes only the photos it removed',
      build: build,
      act: (bloc) =>
          bloc.add(UpdateTripRequested(original: original, updated: edited)),
      expect: () => [isA<TripUpdatingState>(), isA<TripUpdateSuccessState>()],
      verify: (_) {
        expect(repository.trips('u1').single.catches, hasLength(1));
        expect(storage.deleted, [removed.path]);
      },
    );

    blocTest<UpdateTripBloc, UpdateTripState>(
      'a failed update deletes nothing',
      build: () {
        repository.failWith = const TripsFailure('Access denied.');
        return build();
      },
      act: (bloc) =>
          bloc.add(UpdateTripRequested(original: original, updated: edited)),
      expect: () => [isA<TripUpdatingState>(), isA<TripUpdateErrorState>()],
      verify: (_) => expect(storage.deleted, isEmpty),
    );
  });

  group('PhotoUploadBloc', () {
    late FakePhotoStorage storage;

    setUp(() => storage = FakePhotoStorage());

    PhotoUploadBloc build({StoredPhoto? initial}) => PhotoUploadBloc(
      userId: 'u1',
      folder: 'catches',
      storage: storage,
      cache: testPhotoCache(),
      crashes: crashes,
      initial: initial,
    );

    // A real (big) PNG, so the processor really decodes and shrinks it.
    final png = Uint8List.fromList(
      img.encodePng(img.Image(width: 2000, height: 1000)),
    );

    blocTest<PhotoUploadBloc, PhotoUploadState>(
      'a picked image is shrunk to JPEG and uploaded',
      build: build,
      act: (bloc) => bloc.add(PhotoPicked(png)),
      wait: const Duration(milliseconds: 500),
      expect: () => [
        isA<PhotoProcessing>(),
        isA<PhotoUploading>(),
        isA<PhotoUploaded>().having(
          (s) => s.photo.path,
          'path',
          'users/u1/catches/1.jpg',
        ),
      ],
      verify: (_) {
        final stored = storage.files['users/u1/catches/1.jpg']!;
        final image = img.decodeJpg(stored)!;
        expect(image.width, 1600);
        expect(image.height, 800);
      },
    );

    blocTest<PhotoUploadBloc, PhotoUploadState>(
      'not an image: an error without Retry',
      build: build,
      act: (bloc) => bloc.add(PhotoPicked(Uint8List.fromList([1, 2, 3, 4]))),
      expect: () => [
        isA<PhotoProcessing>(),
        isA<PhotoUploadFailure>()
            .having((s) => s.canRetry, 'canRetry', false)
            .having((s) => s.message, 'message', 'Choose a JPEG or PNG image.'),
      ],
    );

    blocTest<PhotoUploadBloc, PhotoUploadState>(
      'upload fails offline; Retry sends the same file again',
      build: () {
        storage.failUploads = true;
        return build();
      },
      act: (bloc) async {
        bloc.add(PhotoPicked(png));
        await bloc.stream.firstWhere((s) => s is PhotoUploadFailure);
        storage.failUploads = false;
        bloc.add(const PhotoUploadRetried());
      },
      wait: const Duration(milliseconds: 500),
      expect: () => [
        isA<PhotoProcessing>(),
        isA<PhotoUploading>(),
        isA<PhotoUploadFailure>().having((s) => s.canRetry, 'canRetry', true),
        isA<PhotoProcessing>(),
        isA<PhotoUploading>(),
        isA<PhotoUploaded>(),
      ],
    );

    test('own uploads are deleted when removed or discarded, the saved '
        'photo is not', () async {
      const saved = StoredPhoto(
        url: 'https://storage.test/users/u1/catches/0.jpg',
        path: 'users/u1/catches/0.jpg',
      );
      // Removing the record's own photo: only the record's save deletes it.
      final slot = build(initial: saved)..add(const PhotoRemoved());
      await slot.stream.firstWhere((s) => s is PhotoEmpty);
      expect(storage.deleted, isEmpty);
      await slot.close(discardDraft: true);
      expect(storage.deleted, isEmpty);

      // A photo uploaded in the form, then the form is left unsaved.
      final draft = build(initial: saved)..add(PhotoPicked(png));
      await draft.stream.firstWhere((s) => s is PhotoUploaded);
      await draft.close(discardDraft: true);
      expect(storage.deleted, ['users/u1/catches/1.jpg']);
    });
  });

  group('SpeciesBloc', () {
    blocTest<SpeciesBloc, SpeciesState>(
      'loads the list',
      build: () => SpeciesBloc(FakeSpeciesRepository(const ['Pike', 'Carp'])),
      act: (bloc) => bloc.add(const SpeciesRequested()),
      expect: () => [
        isA<SpeciesState>().having((s) => s.isLoading, 'loading', true),
        isA<SpeciesState>().having((s) => s.isLoading, 'loading', false).having(
          (s) => s.species,
          'species',
          ['Pike', 'Carp'],
        ),
      ],
    );
  });

  group('ThemeBloc', () {
    setUp(initTestPrefs);

    blocTest<ThemeBloc, ThemeState>(
      'a new mode is applied and saved in SharedPreferences',
      build: () => ThemeBloc(SettingsRepository(testPrefs)),
      act: (bloc) => bloc.add(const ThemeModeChanged(ThemeMode.dark)),
      expect: () => [const ThemeState(ThemeMode.dark)],
      verify: (_) {
        expect(testPrefs.getString(SettingsRepository.themeModeKey), 'dark');
      },
    );

    test('starts with the saved mode', () async {
      await initTestPrefs({SettingsRepository.themeModeKey: 'light'});
      final bloc = ThemeBloc(SettingsRepository(testPrefs));
      expect(bloc.state, const ThemeState(ThemeMode.light));
      await bloc.close();
    });
  });

  group('ConditionsBloc', () {
    final now = DateTime(2026, 12, 1, 14, 20);

    ConditionsBloc build(
      FakeConditionsRepository conditions, {
      FakeLocationRepository? location,
    }) => ConditionsBloc(
      location: location ?? FakeLocationRepository(),
      conditions: conditions,
      analytics: analytics,
      crashes: crashes,
      now: () => now,
    );

    blocTest<ConditionsBloc, ConditionsState>(
      'location → forecast',
      build: () => build(FakeConditionsRepository()),
      act: (bloc) => bloc.add(const ConditionsRequested()),
      expect: () => [
        isA<ConditionsState>().having(
          (s) => s.status,
          'status',
          ConditionsStatus.loading,
        ),
        isA<ConditionsState>()
            .having((s) => s.status, 'status', ConditionsStatus.ready)
            .having((s) => s.conditions, 'conditions', isNotNull)
            .having((s) => s.isStale, 'isStale', isFalse),
      ],
    );

    late FakeConditionsRepository repo;
    blocTest<ConditionsBloc, ConditionsState>(
      'a copy younger than an hour is not downloaded again; refresh is',
      build: () {
        repo = FakeConditionsRepository(
          copy: FakeConditionsRepository.sample(
            fetchedAt: now.subtract(const Duration(minutes: 20)),
          ),
        );
        return build(repo);
      },
      act: (bloc) async {
        bloc.add(const ConditionsRequested());
        await Future<void>.delayed(Duration.zero);
        expect(repo.loads, 0);
        bloc.add(const ConditionsRequested(force: true));
      },
      verify: (_) => expect(repo.loads, 1),
    );

    blocTest<ConditionsBloc, ConditionsState>(
      'offline: the old copy is shown, marked stale',
      build: () => build(
        FakeConditionsRepository(
          failWith: const WeatherFailure('No internet.', isOffline: true),
          copy: FakeConditionsRepository.sample(
            fetchedAt: now.subtract(const Duration(hours: 5)),
          ),
        ),
      ),
      act: (bloc) => bloc.add(const ConditionsRequested()),
      expect: () => [
        isA<ConditionsState>().having(
          (s) => s.status,
          'status',
          ConditionsStatus.loading,
        ),
        isA<ConditionsState>()
            .having((s) => s.status, 'status', ConditionsStatus.ready)
            .having((s) => s.isStale, 'isStale', isTrue)
            .having((s) => s.failure, 'failure', isA<WeatherFailure>()),
      ],
    );

    blocTest<ConditionsBloc, ConditionsState>(
      'location denied and nothing on the device: the reason',
      build: () => build(
        FakeConditionsRepository(),
        location: FakeLocationRepository(failWith: LocationProblem.denied),
      ),
      act: (bloc) => bloc.add(const ConditionsRequested()),
      expect: () => [
        isA<ConditionsState>(),
        isA<ConditionsState>()
            .having((s) => s.status, 'status', ConditionsStatus.failure)
            .having(
              (s) => s.failure,
              'failure',
              isA<LocationFailure>().having(
                (f) => f.problem,
                'problem',
                LocationProblem.denied,
              ),
            ),
      ],
    );
  });

  group('TripLocationBloc', () {
    const saved = TripLocation(latitude: 51.4937, longitude: 23.8512);

    blocTest<TripLocationBloc, TripLocationState>(
      'finds the device location',
      build: () => TripLocationBloc(
        location: FakeLocationRepository(),
        analytics: analytics,
      ),
      act: (bloc) => bloc.add(const TripLocationRequested()),
      expect: () => [
        isA<TripLocationState>().having(
          (s) => s.status,
          'status',
          TripLocationStatus.loading,
        ),
        isA<TripLocationState>()
            .having((s) => s.status, 'status', TripLocationStatus.found)
            .having((s) => s.location, 'location', FakeLocationRepository.here),
      ],
    );

    blocTest<TripLocationBloc, TripLocationState>(
      'denied: the location saved earlier stays',
      build: () => TripLocationBloc(
        location: FakeLocationRepository(failWith: LocationProblem.denied),
        analytics: analytics,
        initial: saved,
      ),
      act: (bloc) => bloc.add(const TripLocationRequested()),
      expect: () => [
        isA<TripLocationState>(),
        isA<TripLocationState>()
            .having((s) => s.status, 'status', TripLocationStatus.error)
            .having((s) => s.location, 'location', saved)
            .having(
              (s) => s.failure?.problem,
              'problem',
              LocationProblem.denied,
            ),
      ],
    );

    late FakeLocationRepository quietRepo;
    blocTest<TripLocationBloc, TripLocationState>(
      'quiet (form opening): no prompt, and a refusal reports nothing',
      build: () {
        quietRepo = FakeLocationRepository(failWith: LocationProblem.denied);
        return TripLocationBloc(location: quietRepo, analytics: analytics);
      },
      act: (bloc) => bloc.add(const TripLocationRequested(quiet: true)),
      expect: () => [
        isA<TripLocationState>(),
        isA<TripLocationState>()
            .having((s) => s.status, 'status', TripLocationStatus.none)
            .having((s) => s.failure, 'failure', isNull),
      ],
      verify: (_) {
        expect(quietRepo.requests, 1);
        expect(quietRepo.prompts, 0);
      },
    );

    blocTest<TripLocationBloc, TripLocationState>(
      'removed',
      build: () => TripLocationBloc(
        location: FakeLocationRepository(),
        analytics: analytics,
        initial: saved,
      ),
      act: (bloc) => bloc.add(const TripLocationCleared()),
      expect: () => [
        isA<TripLocationState>()
            .having((s) => s.status, 'status', TripLocationStatus.none)
            .having((s) => s.location, 'location', isNull),
      ],
    );
  });

  group('WeatherBloc', () {
    const at = TripLocation(latitude: 51.4937, longitude: 23.8512);

    blocTest<WeatherBloc, WeatherState>(
      'weather for the trip place and time',
      build: () => WeatherBloc(
        weather: FakeWeatherRepository(),
        analytics: analytics,
        crashes: crashes,
      ),
      act: (bloc) => bloc.add(
        WeatherRequested(location: at, dateTime: DateTime(2026, 9, 1, 7)),
      ),
      expect: () => [
        isA<WeatherLoading>(),
        isA<WeatherLoaded>().having(
          (s) => s.weather.windLabel,
          'wind',
          'SW 4 m/s',
        ),
      ],
    );

    blocTest<WeatherBloc, WeatherState>(
      'a service error is reported',
      build: () => WeatherBloc(
        weather: FakeWeatherRepository(
          failWith: const WeatherFailure('No weather data for this date yet.'),
        ),
        analytics: analytics,
        crashes: crashes,
      ),
      act: (bloc) => bloc.add(
        WeatherRequested(location: at, dateTime: DateTime(2026, 9, 1)),
      ),
      expect: () => [
        isA<WeatherLoading>(),
        isA<WeatherError>().having(
          (s) => s.message,
          'message',
          'No weather data for this date yet.',
        ),
      ],
    );
  });
}
