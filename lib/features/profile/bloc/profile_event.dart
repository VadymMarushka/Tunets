part of 'profile_bloc.dart';

sealed class ProfileEvent {
  const ProfileEvent();
}

/// The profile screen opened: load the user's data and watch it.
final class ProfileStarted extends ProfileEvent {
  const ProfileStarted();
}

/// "Save changes" in Personal info.
final class ProfileSaved extends ProfileEvent {
  const ProfileSaved({required this.name, required this.phone});

  final String name;

  /// Empty when the user cleared the field.
  final String phone;
}

/// A new photo was uploaded (`PhotoUploadBloc`); `null` removes the photo.
final class ProfilePhotoChanged extends ProfileEvent {
  const ProfilePhotoChanged(this.photo);

  final StoredPhoto? photo;
}

final class ProfilePasswordChangeRequested extends ProfileEvent {
  const ProfilePasswordChangeRequested({
    required this.currentPassword,
    required this.newPassword,
  });

  final String currentPassword;
  final String newPassword;
}
