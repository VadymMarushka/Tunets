import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';

import '../models/catch_entry.dart';
import '../models/stored_photo.dart';
import '../models/trip.dart';

/// A trips operation failed (no access, damaged data, disk error…).
class TripsFailure implements Exception {
  const TripsFailure(this.message);

  final String message;

  @override
  String toString() => 'TripsFailure: $message';
}

/// The user's trips at one moment, as the repository's stream sends them.
class TripsSnapshot {
  const TripsSnapshot(
    this.trips, {
    this.isFromCache = false,
    this.hasPendingWrites = false,
  });

  /// In no particular order.
  final List<Trip> trips;

  /// The data comes from the device cache because the server can't be
  /// reached (the app is offline).
  final bool isFromCache;

  /// Some changes are saved on the device but not on the server yet.
  final bool hasPendingWrites;
}

/// Storage of the user's trip records (FR-3, FR-4).
///
/// The blocs work with this interface only, so the storage can change
/// (local JSON file in LR5, Cloud Firestore since LR6) without touching
/// the UI. Methods throw [TripsFailure] when the operation fails.
abstract interface class TripsRepository {
  /// The trips of [userId]: the current list on listen, then a new list
  /// after every change (also changes made on another device).
  Stream<TripsSnapshot> watchTrips(String userId);

  /// Stores a new trip and returns it with the id the storage gave it
  /// (`trip.id` is ignored).
  Future<Trip> addTrip(String userId, Trip trip);

  /// Replaces the stored trip with the same id.
  Future<void> updateTrip(String userId, Trip trip);

  Future<void> deleteTrip(String userId, String tripId);

  /// After an offline photo was uploaded: points every trip and catch that
  /// shows [pending] to [uploaded]. Returns whether any trip used [pending].
  Future<bool> replacePhoto(
    String userId,
    StoredPhoto pending,
    StoredPhoto uploaded,
  );
}

/// [trip] with the photo [from] (its own or a catch photo) replaced by
/// [to]; `null` when the trip doesn't use [from].
Trip? replaceTripPhoto(Trip trip, StoredPhoto from, StoredPhoto to) {
  var found = trip.photo == from;
  final catches = [
    for (final c in trip.catches)
      if (c.photo == from)
        (() {
          found = true;
          return CatchEntry(
            species: c.species,
            weightKg: c.weightKg,
            count: c.count,
            photo: to,
          );
        })()
      else
        c,
  ];
  if (!found) return null;
  return trip.copyWith(
    catches: catches,
    photo: trip.photo == from ? to : trip.photo,
  );
}

/// [TripsRepository] on Cloud Firestore: `users/{uid}/trips/{tripId}`.
///
/// Firestore keeps a copy of the data on the device (offline
/// persistence, enabled in `main.dart`), so the list opens without
/// network and changes made offline are sent when the connection is back.
class FirestoreTripsRepository implements TripsRepository {
  FirestoreTripsRepository({FirebaseFirestore? firestore, this.onSyncError})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Called when the server rejects a change that the device has already
  /// applied (Firestore then rolls it back in the list by itself).
  final void Function(Object error, StackTrace stack)? onSyncError;

  CollectionReference<Trip> _trips(String userId) => _db
      .collection('users')
      .doc(userId)
      .collection('trips')
      .withConverter<Trip>(
        fromFirestore: (doc, _) => Trip.fromFirestore(doc.id, doc.data()!),
        toFirestore: (trip, _) => trip.toFirestore(),
      );

  @override
  Stream<TripsSnapshot> watchTrips(String userId) => _trips(userId)
      .orderBy('dateTime', descending: true)
      // Metadata changes too: the "offline" / "pending" flags change
      // without the data changing.
      .snapshots(includeMetadataChanges: true)
      .map(
        (snapshot) => TripsSnapshot(
          [for (final doc in snapshot.docs) doc.data()],
          isFromCache: snapshot.metadata.isFromCache,
          hasPendingWrites: snapshot.metadata.hasPendingWrites,
        ),
      )
      .handleError((Object e) => throw _failure(e, "Couldn't load your trips"));

  @override
  Future<Trip> addTrip(String userId, Trip trip) async {
    // The id is generated on the device, so it's known even offline.
    final doc = _db.collection('users').doc(userId).collection('trips').doc();
    _write(
      doc.set({
        ...trip.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
    return trip.copyWith(id: doc.id);
  }

  @override
  Future<void> updateTrip(String userId, Trip trip) async {
    final doc = _db
        .collection('users')
        .doc(userId)
        .collection('trips')
        .doc(trip.id);
    _write(
      doc.update({
        ...trip.toFirestore(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> deleteTrip(String userId, String tripId) async {
    _write(_trips(userId).doc(tripId).delete());
  }

  @override
  Future<bool> replacePhoto(
    String userId,
    StoredPhoto pending,
    StoredPhoto uploaded,
  ) async {
    final snapshot = await _trips(userId).get();
    var found = false;
    for (final doc in snapshot.docs) {
      final updated = replaceTripPhoto(doc.data(), pending, uploaded);
      if (updated == null) continue;
      found = true;
      _write(
        doc.reference.update({
          'catches': [for (final c in updated.catches) c.toJson()],
          'photoUrl': updated.photo?.url,
          'photoPath': updated.photo?.path,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
    }
    return found;
  }

  /// A Firestore write applies to the device cache at once (the list
  /// updates), but its Future completes only when the **server** confirms
  /// it, which never happens offline. So the app doesn't wait for it;
  /// a rejected write is only reported.
  void _write(Future<void> write) {
    unawaited(
      write.catchError((Object e, StackTrace stack) {
        onSyncError?.call(e, stack);
      }),
    );
  }

  static TripsFailure _failure(Object error, String action) {
    if (error is TripsFailure) return error;
    if (error is FirebaseException && error.code == 'permission-denied') {
      return TripsFailure('$action: access denied.');
    }
    return TripsFailure('$action. Try again.');
  }
}

/// [TripsRepository] that keeps each user's trips in a JSON file on the
/// device: `<app support dir>/trips_<uid>.json` (LR5). The app uses
/// [FirestoreTripsRepository] since LR6; this one stays as the offline-only
/// variant and for tests.
class LocalTripsRepository implements TripsRepository {
  LocalTripsRepository({
    Future<Directory> Function()? directory,
    this._seed = const [],
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  final List<Trip> _seed;

  /// Trips already read from disk, by user id.
  final _cache = <String, List<Trip>>{};

  /// Tells open [watchTrips] streams that a user's trips changed.
  final _changes = StreamController<String>.broadcast();

  /// Writes run one after another, so two quick saves can't overwrite each
  /// other's file.
  Future<void> _lastWrite = Future.value();

  Future<File> _file(String userId) async {
    final dir = await _directory();
    // The uid comes from Firebase (letters and digits), but keep the file
    // name safe anyway.
    final safeId = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return File('${dir.path}${Platform.pathSeparator}trips_$safeId.json');
  }

  @override
  Stream<TripsSnapshot> watchTrips(String userId) async* {
    yield TripsSnapshot(await _load(userId));
    await for (final changed in _changes.stream) {
      if (changed == userId) yield TripsSnapshot(await _load(userId));
    }
  }

  Future<List<Trip>> _load(String userId) async {
    final cached = _cache[userId];
    if (cached != null) return List.of(cached);
    try {
      final file = await _file(userId);
      final List<Trip> trips;
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString()) as List;
        trips = [
          for (final item in json) Trip.fromJson(item as Map<String, dynamic>),
        ];
      } else {
        trips = List.of(_seed);
        if (trips.isNotEmpty) await _write(userId, trips);
      }
      _cache[userId] = trips;
      return List.of(trips);
    } on FileSystemException catch (e) {
      throw TripsFailure("Couldn't read your trips: ${e.message}");
    } on FormatException {
      throw const TripsFailure('The trips file is damaged.');
    }
  }

  @override
  Future<Trip> addTrip(String userId, Trip trip) async {
    final added = trip.copyWith(
      id: 'trip-${DateTime.now().microsecondsSinceEpoch}',
    );
    await _change(userId, (trips) => trips.add(added));
    return added;
  }

  @override
  Future<void> updateTrip(String userId, Trip trip) => _change(userId, (trips) {
    final index = trips.indexWhere((t) => t.id == trip.id);
    if (index == -1) throw const TripsFailure('This trip no longer exists.');
    trips[index] = trip;
  });

  @override
  Future<void> deleteTrip(String userId, String tripId) =>
      _change(userId, (trips) => trips.removeWhere((t) => t.id == tripId));

  @override
  Future<bool> replacePhoto(
    String userId,
    StoredPhoto pending,
    StoredPhoto uploaded,
  ) async {
    var found = false;
    await _change(userId, (trips) {
      for (var i = 0; i < trips.length; i++) {
        final updated = replaceTripPhoto(trips[i], pending, uploaded);
        if (updated != null) {
          trips[i] = updated;
          found = true;
        }
      }
    });
    return found;
  }

  Future<void> _change(
    String userId,
    void Function(List<Trip> trips) change,
  ) async {
    final trips = await _load(userId);
    change(trips);
    await _write(userId, trips);
    _cache[userId] = trips;
    _changes.add(userId);
  }

  Future<void> _write(String userId, List<Trip> trips) {
    final json = jsonEncode([for (final t in trips) t.toJson()]);
    final write = _lastWrite.then((_) async {
      try {
        final file = await _file(userId);
        await file.parent.create(recursive: true);
        await file.writeAsString(json, flush: true);
      } on FileSystemException catch (e) {
        throw TripsFailure("Couldn't save your trips: ${e.message}");
      }
    });
    // A failed write must not block the next ones.
    _lastWrite = write.catchError((_) {});
    return write;
  }
}
