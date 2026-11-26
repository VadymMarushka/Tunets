import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/stored_photo.dart';
import '../models/user_profile.dart';

/// Profile fields that Firebase Authentication doesn't keep (FR-2, FR-5).
class ProfileDetails {
  const ProfileDetails({this.phone, this.photo});

  final String? phone;
  final StoredPhoto? photo;
}

/// The user's document `users/{uid}` (FR-2): phone number and profile
/// photo. Name and email live in Firebase Authentication and are copied
/// here, so the document is complete on its own.
abstract interface class ProfileRepository {
  /// The current details on listen, then after every change.
  Stream<ProfileDetails> watchDetails(String uid);

  /// Creates the document on the first sign-in (nothing if it exists).
  Future<void> ensureProfile(UserProfile user);

  Future<void> saveDetails(
    String uid, {
    required String name,
    required String email,
    String? phone,
  });

  /// Sets the profile photo; `null` removes it.
  Future<void> savePhoto(String uid, StoredPhoto? photo);

  /// After an offline photo was uploaded: if [pending] is still the
  /// profile photo, makes [uploaded] the photo. Returns whether it was.
  Future<bool> replacePhoto(
    String uid,
    StoredPhoto pending,
    StoredPhoto uploaded,
  );
}

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository({FirebaseFirestore? firestore, this.onSyncError})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Called when the server rejects a change applied on the device.
  final void Function(Object error, StackTrace stack)? onSyncError;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('users').doc(uid);

  @override
  Stream<ProfileDetails> watchDetails(String uid) =>
      _doc(uid).snapshots().map((snapshot) {
        final data = snapshot.data() ?? const <String, dynamic>{};
        final url = data['photoUrl'] as String?;
        final path = data['photoPath'] as String?;
        final phone = (data['phone'] as String?)?.trim();
        return ProfileDetails(
          phone: phone == null || phone.isEmpty ? null : phone,
          photo: url != null && path != null
              ? StoredPhoto(url: url, path: path)
              : null,
        );
      });

  @override
  Future<void> ensureProfile(UserProfile user) async {
    try {
      final snapshot = await _doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 5));
      if (snapshot.exists) return;
      _write(
        _doc(user.uid).set({
          'name': user.name,
          'email': user.email,
          'phone': null,
          'photoUrl': null,
          'photoPath': null,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );
    } on Exception {
      // Offline (FirebaseException / timeout) on the very first sign-in:
      // the document is created by the first save instead (it uses merge).
    }
  }

  @override
  Future<void> saveDetails(
    String uid, {
    required String name,
    required String email,
    String? phone,
  }) async {
    final trimmed = phone?.trim();
    _write(
      _doc(uid).set({
        'name': name.trim(),
        'email': email,
        'phone': trimmed == null || trimmed.isEmpty ? null : trimmed,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
    );
  }

  @override
  Future<void> savePhoto(String uid, StoredPhoto? photo) async {
    _write(
      _doc(uid).set({
        'photoUrl': photo?.url,
        'photoPath': photo?.path,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
    );
  }

  @override
  Future<bool> replacePhoto(
    String uid,
    StoredPhoto pending,
    StoredPhoto uploaded,
  ) async {
    final data = (await _doc(uid).get()).data();
    if (data == null || data['photoUrl'] != pending.url) return false;
    await savePhoto(uid, uploaded);
    return true;
  }

  /// See `FirestoreTripsRepository._write`: the device cache is updated at
  /// once, the server confirmation isn't awaited (it never comes offline).
  void _write(Future<void> write) {
    unawaited(
      write.catchError((Object e, StackTrace stack) {
        onSyncError?.call(e, stack);
      }),
    );
  }
}
