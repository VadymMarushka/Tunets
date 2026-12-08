import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fishing_diary/core/config/app_config.dart';
import 'package:fishing_diary/app/app_providers.dart';
import 'package:fishing_diary/app/tunets_app.dart';
import 'package:fishing_diary/core/services/analytics_service.dart';
import 'package:fishing_diary/core/services/crash_reporter.dart';
import 'package:fishing_diary/core/services/photo_cache.dart';
import 'package:fishing_diary/data/models/fishing_conditions.dart';
import 'package:fishing_diary/data/models/stored_photo.dart';
import 'package:fishing_diary/data/models/trip.dart';
import 'package:fishing_diary/data/models/trip_location.dart';
import 'package:fishing_diary/data/models/user_profile.dart';
import 'package:fishing_diary/data/repositories/auth_failure.dart';
import 'package:fishing_diary/data/repositories/auth_repository.dart';
import 'package:fishing_diary/data/repositories/conditions_repository.dart';
import 'package:fishing_diary/data/repositories/location_repository.dart';
import 'package:fishing_diary/data/repositories/offline_photo_storage.dart';
import 'package:fishing_diary/data/repositories/photo_storage_repository.dart';
import 'package:fishing_diary/data/repositories/profile_repository.dart';
import 'package:fishing_diary/data/repositories/settings_repository.dart';
import 'package:fishing_diary/data/repositories/species_repository.dart';
import 'package:fishing_diary/data/repositories/trips_repository.dart';
import 'package:fishing_diary/data/repositories/weather_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mock_data.dart';
import 'open_meteo_samples.dart';

/// In-memory [AuthRepository] for widget tests (no Firebase).
/// Accepts any credentials except the password [wrongPassword].
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({UserProfile? signedIn}) : _user = signedIn;

  static const password = 'fishing2026';
  static const wrongPassword = 'wrong-password';

  UserProfile? _user;
  final _changes = StreamController<UserProfile?>.broadcast();

  void _set(UserProfile? user) {
    _user = user;
    _changes.add(user);
  }

  @override
  Stream<UserProfile?> userChanges() async* {
    yield _user;
    yield* _changes.stream;
  }

  @override
  UserProfile? get currentUser => _user;

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (password == wrongPassword) {
      throw const AuthFailure('Incorrect email or password. Try again.');
    }
    _set(UserProfile(uid: 'u1', name: 'Vadym', email: email));
  }

  @override
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async => _set(UserProfile(uid: 'u2', name: name, email: email));

  @override
  Future<void> sendPasswordReset({required String email}) async {}

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<void> updateProfile({
    String? displayName,
    String? photoUrl,
    bool clearPhoto = false,
  }) async {
    final user = _user!;
    _set(
      UserProfile(
        uid: user.uid,
        name: displayName ?? user.name,
        email: user.email,
        photoUrl: clearPhoto ? null : photoUrl ?? user.photoUrl,
      ),
    );
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword != password) {
      throw const AuthFailure('The current password is incorrect.');
    }
  }
}

/// In-memory [TripsRepository] that behaves like the Firestore one: a
/// live stream per user, every change re-emits the list. Every user
/// starts with [seed] (the demo trips by default).
///
/// [failWith] makes every call (and the stream) fail; [goOffline] /
/// [goOnline] flip the "from cache" flag like a lost connection.
class FakeTripsRepository implements TripsRepository {
  FakeTripsRepository({List<Trip>? seed}) : _seed = seed ?? MockData.trips;

  final List<Trip> _seed;
  final _byUser = <String, List<Trip>>{};
  final _changes = StreamController<String>.broadcast();
  var _offline = false;
  var _nextId = 1;

  TripsFailure? failWith;

  List<Trip> trips(String userId) =>
      _byUser.putIfAbsent(userId, () => List.of(_seed));

  void _check() {
    if (failWith != null) throw failWith!;
  }

  void _changed(String userId) => _changes.add(userId);

  void goOffline() {
    _offline = true;
    _byUser.keys.forEach(_changed);
  }

  void goOnline() {
    _offline = false;
    _byUser.keys.forEach(_changed);
  }

  TripsSnapshot _snapshot(String userId) =>
      TripsSnapshot(List.of(trips(userId)), isFromCache: _offline);

  @override
  Stream<TripsSnapshot> watchTrips(String userId) async* {
    _check();
    yield _snapshot(userId);
    await for (final changed in _changes.stream) {
      if (changed == userId) yield _snapshot(userId);
    }
  }

  @override
  Future<Trip> addTrip(String userId, Trip trip) async {
    _check();
    final added = trip.copyWith(id: 'new-${_nextId++}');
    trips(userId).add(added);
    _changed(userId);
    return added;
  }

  @override
  Future<void> updateTrip(String userId, Trip trip) async {
    _check();
    final list = trips(userId);
    final index = list.indexWhere((t) => t.id == trip.id);
    if (index == -1) throw const TripsFailure('This trip no longer exists.');
    list[index] = trip;
    _changed(userId);
  }

  @override
  Future<void> deleteTrip(String userId, String tripId) async {
    _check();
    trips(userId).removeWhere((t) => t.id == tripId);
    _changed(userId);
  }

  @override
  Future<bool> replacePhoto(
    String userId,
    StoredPhoto pending,
    StoredPhoto uploaded,
  ) async {
    _check();
    final list = trips(userId);
    var found = false;
    for (var i = 0; i < list.length; i++) {
      final updated = replaceTripPhoto(list[i], pending, uploaded);
      if (updated != null) {
        list[i] = updated;
        found = true;
      }
    }
    if (found) _changed(userId);
    return found;
  }
}

/// In-memory [ProfileRepository] (Firestore `users/{uid}`).
class FakeProfileRepository implements ProfileRepository {
  final _details = <String, ProfileDetails>{};
  final _changes = StreamController<String>.broadcast();

  ProfileDetails details(String uid) => _details[uid] ?? const ProfileDetails();

  @override
  Stream<ProfileDetails> watchDetails(String uid) async* {
    yield details(uid);
    await for (final changed in _changes.stream) {
      if (changed == uid) yield details(uid);
    }
  }

  @override
  Future<void> ensureProfile(UserProfile user) async {}

  @override
  Future<void> saveDetails(
    String uid, {
    required String name,
    required String email,
    String? phone,
  }) async {
    final trimmed = phone?.trim();
    _details[uid] = ProfileDetails(
      phone: trimmed == null || trimmed.isEmpty ? null : trimmed,
      photo: details(uid).photo,
    );
    _changes.add(uid);
  }

  @override
  Future<void> savePhoto(String uid, StoredPhoto? photo) async {
    _details[uid] = ProfileDetails(phone: details(uid).phone, photo: photo);
    _changes.add(uid);
  }

  @override
  Future<bool> replacePhoto(
    String uid,
    StoredPhoto pending,
    StoredPhoto uploaded,
  ) async {
    if (details(uid).photo != pending) return false;
    await savePhoto(uid, uploaded);
    return true;
  }
}

/// In-memory photo storage with an offline queue, like
/// `OfflineFirstPhotoStorage`: [files] are in the "cloud", [queue] waits on
/// the "device". [offline] queues new photos instead of uploading;
/// [failUploads] makes the server refuse uploads.
class FakePhotoStorage implements PhotoStorageRepository, PendingPhotoQueue {
  final files = <String, Uint8List>{};
  final queue = <String, Uint8List>{};
  final queuedAt = <String, DateTime>{};
  final deleted = <String>[];
  var failUploads = false;
  var offline = false;
  var _next = 1;

  static String urlOf(String path) => 'https://storage.test/$path';

  StoredPhoto _put(String path, Uint8List bytes) {
    if (offline) {
      throw const StorageFailure('No internet connection.', isOffline: true);
    }
    if (failUploads) {
      throw const StorageFailure("Couldn't upload the photo: server error.");
    }
    files[path] = bytes;
    return StoredPhoto(url: urlOf(path), path: path);
  }

  @override
  Future<StoredPhoto> upload({
    required String userId,
    required String folder,
    required Uint8List bytes,
  }) async {
    final path = 'users/$userId/$folder/${_next++}.jpg';
    if (offline) {
      queue[path] = bytes;
      queuedAt[path] = DateTime.now();
      return StoredPhoto.pending(path);
    }
    return _put(path, bytes);
  }

  @override
  Future<void> delete(String path) async {
    queue.remove(path);
    files.remove(path);
    deleted.add(path);
  }

  @override
  Future<List<String>> pendingPaths() async => queue.keys.toList()..sort();

  @override
  Future<DateTime> pendingSince(String path) async => queuedAt[path]!;

  @override
  Future<Uint8List> readPending(String path) async => queue[path]!;

  @override
  Future<StoredPhoto> uploadPending(String path) async =>
      _put(path, queue[path]!);

  @override
  Future<void> discardPending(String path) async {
    queue.remove(path);
    queuedAt.remove(path);
  }
}

/// [SpeciesRepository] returning a fixed list.
class FakeSpeciesRepository implements SpeciesRepository {
  FakeSpeciesRepository([this.species = MockData.species]);

  final List<String> species;

  @override
  Future<List<String>> loadSpecies() async => species;
}

/// [LocationRepository] at a fixed place, or failing with [failWith].
class FakeLocationRepository implements LocationRepository {
  FakeLocationRepository({this.failWith});

  static const here = TripLocation(latitude: 49.8397, longitude: 24.0297);

  LocationProblem? failWith;
  var requests = 0;

  /// Requests that could show the permission prompt (`ask: true`).
  var prompts = 0;
  var openedAppSettings = 0;
  var openedLocationSettings = 0;

  @override
  Future<TripLocation> currentLocation({bool ask = true}) async {
    requests++;
    if (ask) prompts++;
    if (failWith != null) throw LocationFailure(failWith!);
    return here;
  }

  @override
  Future<void> openAppSettings() async => openedAppSettings++;

  @override
  Future<void> openLocationSettings() async => openedLocationSettings++;
}

/// [WeatherRepository] returning [weather], or throwing [failWith].
class FakeWeatherRepository implements WeatherRepository {
  FakeWeatherRepository({this.failWith});

  static const weather = Weather(
    temperatureC: 9,
    pressureHpa: 998,
    windDirection: 'SW',
    windSpeed: 4,
  );

  WeatherFailure? failWith;
  final requests = <(TripLocation, DateTime)>[];

  @override
  Future<Weather> weatherAt(TripLocation at, DateTime dateTime) async {
    requests.add((at, dateTime));
    if (failWith != null) throw failWith!;
    return weather;
  }
}

/// [ConditionsRepository] answering with a forecast built around the
/// current time ([conditionsJson]); [failWith] makes downloads fail, and
/// [copy] is what's "on the device".
class FakeConditionsRepository implements ConditionsRepository {
  FakeConditionsRepository({this.failWith, this.copy});

  WeatherFailure? failWith;
  FishingConditions? copy;
  var loads = 0;

  static FishingConditions sample({DateTime? fetchedAt}) {
    final now = fetchedAt ?? DateTime.now();
    return FishingConditions.fromApi(
      conditionsJson(now),
      location: FakeLocationRepository.here,
      fetchedAt: now,
    );
  }

  @override
  Future<FishingConditions> load(TripLocation at) async {
    loads++;
    if (failWith != null) throw failWith!;
    return copy = sample();
  }

  @override
  Future<FishingConditions?> cached() async => copy;
}

/// [PhotoCache] in a temporary folder of the test run.
PhotoCache testPhotoCache() =>
    PhotoCache(directory: () => Directory.systemTemp.createTemp('tunets_'));

/// SharedPreferences backed by memory; [initTestPrefs] resets it.
late SharedPreferences testPrefs;

Future<void> initTestPrefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  testPrefs = await SharedPreferences.getInstance();
}

/// The app with fake repositories and services, as `main.dart` builds it
/// with real ones. Call [initTestPrefs] first (e.g. in `setUp`).
Widget testApp({
  AuthRepository? auth,
  TripsRepository? trips,
  ProfileRepository? profiles,
  FakePhotoStorage? photos,
  LocationRepository? location,
  WeatherRepository? weather,
  ConditionsRepository? conditions,
  AppConfig config = AppConfig.prod,
}) {
  final storage = photos ?? FakePhotoStorage();
  return AppProviders(
    auth: auth ?? FakeAuthRepository(),
    trips: trips ?? FakeTripsRepository(),
    profiles: profiles ?? FakeProfileRepository(),
    photos: storage,
    photoQueue: storage,
    photoCache: testPhotoCache(),
    species: FakeSpeciesRepository(),
    location: location ?? FakeLocationRepository(),
    weather: weather ?? FakeWeatherRepository(),
    conditions: conditions ?? FakeConditionsRepository(),
    settings: SettingsRepository(testPrefs),
    analytics: const NoopAnalyticsService(),
    crashes: const NoopCrashReporter(),
    config: config,
    child: const TunetsApp(),
  );
}
