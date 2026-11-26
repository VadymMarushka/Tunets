import 'stored_photo.dart';

/// Signed-in user as the UI sees it.
///
/// The account (uid, email, name) comes from Firebase Authentication;
/// the phone and the photo's storage path come from the Firestore
/// document `users/{uid}` (since LR6).
class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    this.uid = '',
    this.phone,
    this.photoUrl,
    this.photoPath,
  });

  final String uid;
  final String name;
  final String email;
  final String? phone;

  /// HTTPS link to the profile photo in the cloud storage.
  final String? photoUrl;

  /// The photo's path in the storage bucket (to delete it when replaced).
  final String? photoPath;

  StoredPhoto? get photo => photoUrl != null && photoPath != null
      ? StoredPhoto(url: photoUrl!, path: photoPath!)
      : null;

  String get initial => name.isEmpty ? '?' : name[0].toUpperCase();

  UserProfile copyWith({
    String? name,
    String? phone,
    StoredPhoto? photo,
    bool clearPhoto = false,
  }) => UserProfile(
    uid: uid,
    email: email,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    photoUrl: clearPhoto ? null : (photo?.url ?? photoUrl),
    photoPath: clearPhoto ? null : (photo?.path ?? photoPath),
  );

  // Value equality: widgets that select the user rebuild only when
  // something they show has actually changed.
  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.uid == uid &&
      other.name == name &&
      other.email == email &&
      other.phone == phone &&
      other.photoUrl == photoUrl &&
      other.photoPath == photoPath;

  @override
  int get hashCode => Object.hash(uid, name, email, phone, photoUrl, photoPath);
}
