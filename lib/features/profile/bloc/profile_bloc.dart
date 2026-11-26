import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/analytics_service.dart';
import '../../../core/services/crash_reporter.dart';
import '../../../core/services/photo_cache.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/widgets/dialogs.dart' show NoticeKind;
import '../../../data/models/stored_photo.dart';
import '../../../data/models/user_profile.dart';
import '../../../data/repositories/auth_failure.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/photo_storage_repository.dart';
import '../../../data/repositories/profile_repository.dart';

part 'profile_event.dart';
part 'profile_state.dart';

/// Profile screen (S-8, FR-2, FR-5).
///
/// The user is put together from two sources: the account (name, email)
/// from Firebase Authentication and the document `users/{uid}` (phone,
/// photo) from Cloud Firestore, watched live. Saves the name, phone and
/// photo, changes the password; one request at a time, each ending with a
/// [ProfileResult] that the screen shows as a notice.
class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  ProfileBloc({
    required this._auth,
    required this._profiles,
    required this._photos,
    required this._photoCache,
    required this._analytics,
    required this._crashes,
  }) : super(const ProfileState()) {
    on<ProfileStarted>(_onStarted);
    on<ProfileSaved>(_onSaved);
    on<ProfilePhotoChanged>(_onPhotoChanged);
    on<ProfilePasswordChangeRequested>(_onPasswordChange);
  }

  final AuthRepository _auth;
  final ProfileRepository _profiles;
  final PhotoStorageRepository _photos;
  final PhotoCache _photoCache;
  final AnalyticsService _analytics;
  final CrashReporter _crashes;

  /// The latest Firestore part of the profile.
  ProfileDetails _details = const ProfileDetails();

  /// Account data + Firestore details.
  UserProfile? get _user {
    final account = _auth.currentUser;
    if (account == null) return null;
    return UserProfile(
      uid: account.uid,
      name: account.name,
      email: account.email,
      phone: _details.phone,
      photoUrl: _details.photo?.url ?? account.photoUrl,
      photoPath: _details.photo?.path,
    );
  }

  Future<void> _onStarted(
    ProfileStarted event,
    Emitter<ProfileState> emit,
  ) async {
    final account = _auth.currentUser;
    if (account == null) return;
    emit(ProfileState(user: _user));
    await _profiles.ensureProfile(account);
    // Live: phone / photo changed on another device show up here too.
    await emit.forEach<ProfileDetails>(
      _profiles.watchDetails(account.uid),
      onData: (details) {
        _details = details;
        return state.withUser(_user);
      },
      // The account data is still shown; the details just don't update.
      onError: (error, stack) => state,
    );
  }

  Future<void> _onSaved(ProfileSaved event, Emitter<ProfileState> emit) async {
    final user = state.user;
    if (user == null) return;
    final name = event.name.trim();
    final phone = event.phone.trim();
    final nameChanged = name != user.name;
    final phoneChanged = phone != (user.phone ?? '');
    if (!nameChanged && !phoneChanged) {
      emit(
        state.done(
          const ProfileResult(
            ProfileAction.saving,
            AppStrings.nothingToSave,
            kind: NoticeKind.info,
          ),
        ),
      );
      return;
    }
    await _run(
      emit,
      ProfileAction.saving,
      () async {
        // The account name needs the network (Firebase Auth), so it goes
        // first: if it fails, nothing is half-saved.
        if (nameChanged) await _auth.updateProfile(displayName: name);
        await _profiles.saveDetails(
          user.uid,
          name: name,
          email: user.email,
          phone: phone,
        );
      },
      success: AppStrings.profileSaved,
      analyticsEvent: AnalyticsEvents.profileUpdated,
    );
  }

  Future<void> _onPhotoChanged(
    ProfilePhotoChanged event,
    Emitter<ProfileState> emit,
  ) async {
    final user = state.user;
    if (user == null) return;
    final photo = event.photo;
    final old = user.photo;
    final ok = await _run(
      emit,
      ProfileAction.changingPhoto,
      () async {
        // The URL in the Auth profile (avatar everywhere) and the URL with
        // the storage path in Firestore (to delete the file later).
        // A photo taken offline reaches the Auth profile when the photo
        // sync uploads it (Auth needs the network; Firestore doesn't).
        if (photo == null) {
          await _auth.updateProfile(clearPhoto: true);
        } else if (!photo.isPending) {
          await _auth.updateProfile(photoUrl: photo.url);
        }
        await _profiles.savePhoto(user.uid, photo);
        _details = ProfileDetails(phone: _details.phone, photo: photo);
      },
      success: photo == null
          ? AppStrings.photoRemoved
          : AppStrings.photoUpdated,
      analyticsEvent: AnalyticsEvents.profilePhotoChanged,
    );
    if (ok && old != null && old != photo) await _deletePhoto(old);
  }

  Future<void> _onPasswordChange(
    ProfilePasswordChangeRequested event,
    Emitter<ProfileState> emit,
  ) => _run(
    emit,
    ProfileAction.changingPassword,
    () => _auth.changePassword(
      currentPassword: event.currentPassword,
      newPassword: event.newPassword,
    ),
    success: AppStrings.passwordUpdated,
    analyticsEvent: AnalyticsEvents.passwordChanged,
  );

  /// busy(action) → request → done(success | error). Returns whether the
  /// request succeeded.
  Future<bool> _run(
    Emitter<ProfileState> emit,
    ProfileAction action,
    Future<void> Function() request, {
    required String success,
    required String analyticsEvent,
  }) async {
    if (state.action != ProfileAction.none) return false;
    emit(state.busy(action));
    try {
      await request();
      _analytics.logEvent(analyticsEvent);
      emit(state.done(ProfileResult(action, success), user: _user));
      return true;
    } on AuthFailure catch (e) {
      emit(
        state.done(ProfileResult(action, e.message, kind: NoticeKind.error)),
      );
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'profile_${action.name}');
      emit(
        state.done(
          ProfileResult(
            action,
            AppStrings.unexpectedError,
            kind: NoticeKind.error,
          ),
        ),
      );
    }
    return false;
  }

  /// The replaced photo isn't used anymore. Best effort: offline it just
  /// stays in the storage.
  Future<void> _deletePhoto(StoredPhoto photo) async {
    try {
      await _photos.delete(photo.path);
      await _photoCache.evict(photo.url);
    } on StorageFailure {
      // See above.
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'delete_photo');
    }
  }
}
