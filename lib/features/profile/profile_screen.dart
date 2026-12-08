// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/app_routes.dart';
import '../../app/bloc/auth_bloc.dart';
import '../../app/bloc/theme_bloc.dart';
import '../../core/config/app_config.dart';
import '../../core/platform/platform_style.dart';
import '../../core/services/crash_reporter.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/avatar_picker.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/dialogs.dart';
import '../../core/widgets/filter_bar.dart';
import '../../core/widgets/password_field.dart';
import '../../core/widgets/photo_pickers.dart';
import '../../core/widgets/progress.dart';
import '../../core/widgets/section_header.dart';
import '../../data/models/user_profile.dart';
import '../photos/bloc/photo_sync_bloc.dart';
import '../photos/bloc/photo_upload_bloc.dart';
import 'bloc/profile_bloc.dart';

/// S-8. Profile (FR-2, FR-5): name and photo, password change, theme,
/// sign out. The phone and the photo are kept in the cloud (Firestore,
/// Supabase Storage) since LR6.
///
/// Loading and saving the profile go through [ProfileBloc]; the theme
/// through the app-wide [ThemeBloc] (saved on the device).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => ProfileBloc(
        auth: context.read(),
        profiles: context.read(),
        photos: context.read(),
        photoCache: context.read(),
        analytics: context.read(),
        crashes: context.read(),
      )..add(const ProfileStarted()),
      child: const _ProfileView(),
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

  void _signOut(BuildContext context) {
    final auth = context.read<AuthBloc>();
    // Close pages opened over the shell; AuthGate then shows sign-in.
    context.returnToRoot();
    auth.add(const AuthSignOutRequested());
  }

  /// Shows the outcome of every profile request once, as a notice.
  void _showResult(BuildContext context, ProfileState state) {
    final result = state.result!;
    showNotice(context, result.message, kind: result.kind);
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.select((ProfileBloc bloc) => bloc.state.isLoading);

    return AppPage(
      title: AppStrings.navProfile,
      actions: [
        PageAction(
          label: AppStrings.signOut,
          icon: AppIcons.signOut,
          // Android has the Sign out button at the bottom (mockup).
          showOnMaterial: false,
          onPressed: () => _signOut(context),
        ),
      ],
      body: BlocListener<ProfileBloc, ProfileState>(
        // Only the state that ends a request carries a result (the next
        // request clears it), so each result is shown exactly once. Not
        // `result != previous.result`: a repeated "nothing to save" is the
        // same const object.
        listenWhen: (previous, current) => current.result != null,
        listener: _showResult,
        child: loading
            ? const Center(child: AppProgressIndicator())
            : _buildSections(context),
      ),
    );
  }

  Widget _buildSections(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= Breakpoints.twoColumns;
        const personal = _PersonalInfoSection();
        const password = _ChangePasswordSection();
        const appearance = _AppearanceSection();
        // Test crash buttons: development builds only (SHOW_DIAGNOSTICS, LR7).
        final showDiagnostics = context.read<AppConfig>().showDiagnostics;
        const diagnostics = _DiagnosticsSection();
        // Android: sections are split by dividers (mockup); Windows: cards
        // with a gap.
        final gap = PlatformStyle.isFluent
            ? const SizedBox(height: AppSpacing.l)
            : const AppDivider(spacing: AppSpacing.l);

        return SingleChildScrollView(
          padding: pagePadding(),
          child: ContentConstraint(
            child: twoColumns
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: personal),
                          SizedBox(width: AppSpacing.l),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                password,
                                SizedBox(height: AppSpacing.l),
                                appearance,
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (showDiagnostics) ...[
                        const SizedBox(height: AppSpacing.l),
                        diagnostics,
                      ],
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      personal,
                      gap,
                      password,
                      gap,
                      appearance,
                      if (showDiagnostics) ...[gap, diagnostics],
                      if (!PlatformStyle.isFluent) ...[
                        // Android (Material 3) only
                        gap,
                        AppButton.danger(
                          label: AppStrings.signOut,
                          icon: AppIcons.signOut,
                          expand: true,
                          onPressed: () => _signOut(context),
                        ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Groups a section on a card on Windows; on Android sections are plain.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.leading});

  final String title;

  /// Shown above the title (Android: the profile photo, as in the mockup).
  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (leading != null) ...[
          leading!,
          const SizedBox(height: AppSpacing.l),
        ],
        SectionHeader(title: title),
        const SizedBox(height: AppSpacing.s),
        ...children,
      ],
    );
    return PlatformStyle.isFluent
        ? AppCard(padding: const EdgeInsets.all(AppSpacing.l), child: content)
        : content;
  }
}

class _PersonalInfoSection extends StatefulWidget {
  const _PersonalInfoSection();

  @override
  State<_PersonalInfoSection> createState() => _PersonalInfoSectionState();
}

class _PersonalInfoSectionState extends State<_PersonalInfoSection> {
  final _formKey = GlobalKey<FormState>();

  /// Built after the profile is loaded (the screen shows a spinner first).
  late final _name = TextEditingController(
    text: context.read<ProfileBloc>().state.user!.name,
  );

  /// The phone comes from Firestore and may arrive a moment after the
  /// account data; see [_onUserChanged].
  late final _phone = TextEditingController(
    text: context.read<ProfileBloc>().state.user!.phone ?? '',
  );

  /// Upload of a newly picked profile photo; `null` when none is running
  /// (or its error was dismissed).
  PhotoUploadBloc? _upload;

  /// The user the fields were last built for.
  UserProfile? _shownUser;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _upload?.close();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    context.read<ProfileBloc>().add(
      ProfileSaved(name: _name.text, phone: _phone.text),
    );
  }

  /// Fresh data from the account / Firestore: fill the fields the user
  /// hasn't edited (their text still equals the previous stored value).
  void _onUserChanged(UserProfile? previous, UserProfile current) {
    if (_name.text == (previous?.name ?? '')) _name.text = current.name;
    if (_phone.text == (previous?.phone ?? '')) {
      _phone.text = current.phone ?? '';
    }
  }

  Future<void> _changePhoto() async {
    final profile = context.read<ProfileBloc>();
    final choice = await showProfilePhotoPicker(
      context,
      hasPhoto: profile.state.user?.photoUrl != null,
    );
    if (!mounted) return;
    switch (choice) {
      case RemoveProfilePhoto():
        profile.add(const ProfilePhotoChanged(null));
      case NewProfilePhoto(:final bytes):
        _startUpload(bytes);
      case null:
        break;
    }
  }

  /// Checks, shrinks and uploads the photo (PhotoUploadBloc); when it's in
  /// the storage, ProfileBloc makes it the profile photo.
  void _startUpload(Uint8List bytes) {
    _upload?.close();
    final upload = PhotoUploadBloc(
      userId: context.read<ProfileBloc>().state.user!.uid,
      folder: 'profile',
      storage: context.read(),
      cache: context.read(),
      crashes: context.read(),
    )..add(PhotoPicked(bytes));
    setState(() => _upload = upload);
  }

  void _onUploadChanged(BuildContext context, PhotoUploadState state) {
    if (state is PhotoUploaded) {
      context.read<ProfileBloc>().add(ProfilePhotoChanged(state.photo));
      if (state.photo.isPending) {
        context.read<PhotoSyncBloc>().add(const PhotoSyncRequested());
      }
      _upload?.close();
      setState(() => _upload = null);
    }
  }

  void _dismissUploadError() {
    _upload?.close();
    setState(() => _upload = null);
  }

  /// The avatar, with a spinner over it while a new photo uploads.
  Widget _avatar(UserProfile user, double size, PhotoUploadState? upload) {
    return Stack(
      alignment: Alignment.center,
      children: [
        UserAvatar(size: size, initial: user.initial, photoUrl: user.photoUrl),
        if (upload != null && upload.isBusy)
          Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black45,
            ),
            alignment: Alignment.center,
            child: const AppProgressIndicator(size: 28, color: Colors.white),
          ),
      ],
    );
  }

  /// Error of the last photo upload with Retry (network errors) and close.
  Widget _uploadError(PhotoUploadFailure failure) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.xs,
        children: [
          Icon(AppIcons.error, size: 18, color: palette.error),
          Text(
            failure.message,
            style: AppTextStyles.secondary(context)
                .copyWith(color: palette.error),
          ),
          if (failure.canRetry)
            AppButton.text(
              label: AppStrings.retry,
              icon: AppIcons.retry,
              onPressed: () => _upload?.add(const PhotoUploadRetried()),
            ),
          AppButton.text(
            label: AppStrings.cancel,
            onPressed: _dismissUploadError,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final upload = _upload;
    if (upload == null) return _buildForm(context, null);
    return BlocProvider.value(
      value: upload,
      child: BlocConsumer<PhotoUploadBloc, PhotoUploadState>(
        listener: _onUploadChanged,
        builder: (context, uploadState) => _buildForm(context, uploadState),
      ),
    );
  }

  Widget _buildForm(BuildContext context, PhotoUploadState? upload) {
    final state = context.watch<ProfileBloc>().state;
    final user = state.user!;
    final saving = state.action == ProfileAction.saving;
    final changingPhoto =
        state.action == ProfileAction.changingPhoto ||
        (upload?.isBusy ?? false);
    final isFluent = PlatformStyle.isFluent;
    // For _onUserChanged: the user before the next ProfileBloc update.
    final previousUser = _shownUser;
    _shownUser = user;
    final uploadError = upload is PhotoUploadFailure
        ? _uploadError(upload)
        : null;

    final photo = isFluent
        ? Row(
            children: [
              // Windows: an image dragged from Explorer onto the avatar
              // becomes the new photo ("Drop an image or browse files").
              PhotoDropTarget(
                enabled: !changingPhoto,
                onDropped: _startUpload,
                builder: (context, dragging) => DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: dragging
                        ? Border.all(
                            color: AppPalette.of(context).primary,
                            width: 3,
                          )
                        : null,
                  ),
                  child: _avatar(user, 80, upload),
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppButton.secondary(
                      label: AppStrings.changePhoto,
                      icon: AppIcons.photo,
                      loading: changingPhoto,
                      onPressed: _changePhoto,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      AppStrings.dropImageOrBrowse,
                      style: AppTextStyles.caption(context),
                    ),
                    ?uploadError,
                  ],
                ),
              ),
            ],
          )
        : Column(
            children: [
              _avatar(user, 96, upload),
              const SizedBox(height: AppSpacing.s),
              AppButton.text(
                label: AppStrings.changePhoto,
                icon: AppIcons.camera,
                loading: changingPhoto,
                onPressed: _changePhoto,
              ),
              ?uploadError,
            ],
          );

    return BlocListener<ProfileBloc, ProfileState>(
      listenWhen: (previous, current) =>
          current.user != null && previous.user != current.user,
      listener: (context, state) => _onUserChanged(previousUser, state.user!),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: _Section(
          title: AppStrings.personalInfo,
          // Android (Material 3): the photo above "Personal info" (mockup);
          // Windows: inside the card, under the title.
          leading: isFluent ? null : photo,
          children: [
            if (isFluent) ...[photo, const SizedBox(height: AppSpacing.m)],
            AppTextField(
              label: AppStrings.name,
              hint: AppStrings.nameHint,
              controller: _name,
              enabled: !saving,
              textInputAction: TextInputAction.done,
              validator: Validators.name,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: AppSpacing.m),
            AppTextField(
              // Keyed by email so the field updates if the account changes.
              key: ValueKey(user.email),
              label: AppStrings.email,
              hint: AppStrings.emailHint,
              initialValue: user.email,
              readOnly: true,
              suffixIcon: AppIcons.lock,
              helperText: AppStrings.emailCantBeChanged,
            ),
            const SizedBox(height: AppSpacing.m),
            AppTextField(
              // Saved in Firestore (users/{uid}); Firebase Auth keeps a phone
              // only after SMS verification.
              label: AppStrings.phoneOptional,
              hint: AppStrings.phoneHint,
              controller: _phone,
              enabled: !saving,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              validator: Validators.phone,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: AppSpacing.l),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: AppStrings.saveChanges,
                expand: !isFluent,
                loading: saving,
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChangePasswordSection extends StatefulWidget {
  const _ChangePasswordSection();

  @override
  State<_ChangePasswordSection> createState() => _ChangePasswordSectionState();
}

class _ChangePasswordSectionState extends State<_ChangePasswordSection> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _validateNew(String? value) {
    final error = Validators.newPassword(value);
    if (error != null) return error;
    if (value == _current.text) return AppStrings.newPasswordSameAsCurrent;
    return null;
  }

  void _update() {
    if (!_formKey.currentState!.validate()) return;
    context.read<ProfileBloc>().add(
      ProfilePasswordChangeRequested(
        currentPassword: _current.text,
        newPassword: _new.text,
      ),
    );
  }

  /// After a successful change the fields are cleared.
  void _clear() {
    _current.clear();
    _new.clear();
    _confirm.clear();
    _formKey.currentState?.reset();
  }

  @override
  Widget build(BuildContext context) {
    final isFluent = PlatformStyle.isFluent;
    final saving = context.select(
      (ProfileBloc bloc) => bloc.state.action == ProfileAction.changingPassword,
    );

    return BlocListener<ProfileBloc, ProfileState>(
      listenWhen: (previous, current) {
        final result = current.result;
        return result != null &&
            result.action == ProfileAction.changingPassword &&
            result.isSuccess;
      },
      listener: (context, state) => _clear(),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: _Section(
          title: AppStrings.changePassword,
          children: [
            PasswordField(
              label: AppStrings.currentPassword,
              hint: AppStrings.currentPasswordHint,
              controller: _current,
              enabled: !saving,
              autofillHints: const [AutofillHints.password],
              validator: Validators.passwordEntered,
            ),
            const SizedBox(height: AppSpacing.m),
            PasswordField(
              label: AppStrings.newPassword,
              hint: AppStrings.passwordNewHint,
              controller: _new,
              enabled: !saving,
              helperText: AppStrings.passwordHint,
              autofillHints: const [AutofillHints.newPassword],
              validator: _validateNew,
            ),
            const SizedBox(height: AppSpacing.m),
            PasswordField(
              label: AppStrings.confirmNewPassword,
              hint: AppStrings.passwordRepeatHint,
              controller: _confirm,
              enabled: !saving,
              validator: Validators.confirmPassword(() => _new.text),
              onSubmitted: (_) => _update(),
            ),
            const SizedBox(height: AppSpacing.l),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: AppStrings.updatePassword,
                // Mockup: tonal on Android, accent on Windows.
                variant: isFluent
                    ? AppButtonVariant.primary
                    : AppButtonVariant.tonal,
                expand: !isFluent,
                loading: saving,
                onPressed: _update,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Theme: System / Light / Dark. The choice goes to [ThemeBloc], which
/// saves it on the device (SharedPreferences), so it survives restarts.
class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  static const _modes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];

  @override
  Widget build(BuildContext context) {
    final mode = context.select((ThemeBloc bloc) => bloc.state.mode);
    return _Section(
      title: AppStrings.appearance,
      children: [
        Text(
          AppStrings.appearanceHint,
          style: AppTextStyles.secondary(context),
        ),
        const SizedBox(height: AppSpacing.m),
        FilterBar(
          labels: const [
            AppStrings.themeSystem,
            AppStrings.themeLight,
            AppStrings.themeDark,
          ],
          selectedIndex: _modes.indexOf(mode),
          onSelected: (index) =>
              context.read<ThemeBloc>().add(ThemeModeChanged(_modes[index])),
        ),
      ],
    );
  }
}

/// Test reports for the crash reporting service (LR4, task 2):
/// Crashlytics on Android, Sentry on Windows.
class _DiagnosticsSection extends StatelessWidget {
  const _DiagnosticsSection();

  Future<void> _sendTestError(BuildContext context) async {
    final crashes = context.read<CrashReporter>();
    await crashes.log('Test error requested from the Profile screen');
    try {
      throw StateError('Test non-fatal error from the Profile screen');
    } catch (e, stack) {
      await crashes.recordError(e, stack, reason: 'manual test', fatal: false);
    }
    if (context.mounted) showNotice(context, AppStrings.testErrorSent);
  }

  Future<void> _testCrash(BuildContext context) async {
    final crashes = context.read<CrashReporter>();
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.testCrashTitle,
      message: AppStrings.testCrashMessage,
      confirmLabel: AppStrings.testCrash,
    );
    if (confirmed) crashes.testCrash();
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: AppStrings.diagnostics,
      children: [
        // Development or production build (LR7).
        Text(
          AppStrings.environment(context.read<AppConfig>().env.label),
          style: AppTextStyles.body(context),
        ),
        const SizedBox(height: AppSpacing.s),
        Text(
          AppStrings.diagnosticsHint,
          style: AppTextStyles.secondary(context),
        ),
        const SizedBox(height: AppSpacing.m),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            AppButton.secondary(
              label: AppStrings.sendTestError,
              onPressed: () => _sendTestError(context),
            ),
            AppButton.danger(
              label: AppStrings.testCrash,
              onPressed: () => _testCrash(context),
            ),
          ],
        ),
      ],
    );
  }
}
