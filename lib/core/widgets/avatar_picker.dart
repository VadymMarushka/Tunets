// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:fluent_ui/fluent_ui.dart' as fl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../platform/platform_style.dart';
import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';
import 'dashed_border.dart';
import 'photo_pickers.dart';

/// What the user chose in the "Change photo" picker.
sealed class ProfilePhotoChoice {
  const ProfilePhotoChoice();
}

/// A new image to upload as the profile photo.
final class NewProfilePhoto extends ProfilePhotoChoice {
  const NewProfilePhoto(this.bytes);

  final Uint8List bytes;
}

/// "Remove photo": back to the letter avatar.
final class RemoveProfilePhoto extends ProfilePhotoChoice {
  const RemoveProfilePhoto();
}

/// "Change photo" for the profile (FR-5), as in the LR2 mockup:
///
/// * Android: bottom sheet with Camera, Gallery and Remove photo;
/// * Windows: dialog with a drop zone ("Drag an image here",
///   Browse files…), a preview of the chosen image and Save.
///
/// Returns `null` when cancelled. Uploading is up to the caller.
Future<ProfilePhotoChoice?> showProfilePhotoPicker(
  BuildContext context, {
  required bool hasPhoto,
}) async {
  // ----- Windows (Fluent); the Android (Material 3) version follows -----
  if (PlatformStyle.isFluent) {
    return fl.showDialog<ProfilePhotoChoice>(
      context: context,
      builder: (context) => _FluentPhotoDialog(hasPhoto: hasPhoto),
    );
  }
  final palette = AppPalette.of(context);
  final choice = await showModalBottomSheet<_SheetChoice>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              0,
              AppSpacing.l,
              AppSpacing.s,
            ),
            child: Text(
              AppStrings.changePhoto,
              style: AppTextStyles.subtitle(context),
            ),
          ),
          ListTile(
            leading: Icon(AppIcons.camera),
            title: const Text(AppStrings.camera),
            onTap: () => Navigator.of(context).pop(_SheetChoice.camera),
          ),
          ListTile(
            leading: Icon(AppIcons.gallery),
            title: const Text(AppStrings.gallery),
            onTap: () => Navigator.of(context).pop(_SheetChoice.gallery),
          ),
          if (hasPhoto)
            ListTile(
              leading: Icon(AppIcons.delete, color: palette.error),
              title: Text(
                AppStrings.removePhoto,
                style: TextStyle(color: palette.error),
              ),
              onTap: () => Navigator.of(context).pop(_SheetChoice.remove),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return null;
  final Uint8List? bytes;
  switch (choice) {
    case null:
      return null;
    case _SheetChoice.remove:
      return const RemoveProfilePhoto();
    case _SheetChoice.camera:
      bytes = await pickPhoto(context, ImageSource.camera);
    case _SheetChoice.gallery:
      bytes = await pickPhoto(context, ImageSource.gallery);
  }
  return bytes == null ? null : NewProfilePhoto(bytes);
}

enum _SheetChoice { camera, gallery, remove }

// ===== Windows (Fluent) =====

class _FluentPhotoDialog extends StatefulWidget {
  const _FluentPhotoDialog({required this.hasPhoto});

  final bool hasPhoto;

  @override
  State<_FluentPhotoDialog> createState() => _FluentPhotoDialogState();
}

class _FluentPhotoDialogState extends State<_FluentPhotoDialog> {
  /// The image chosen in this dialog (shown as a preview until Save).
  Uint8List? _picked;

  Future<void> _browse() async {
    final bytes = await pickPhoto(context, ImageSource.gallery);
    if (bytes != null && mounted) setState(() => _picked = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final picked = _picked;
    return fl.ContentDialog(
      constraints: const BoxConstraints(maxWidth: AppSizes.dialogWidth),
      title: const Text(AppStrings.changePhoto),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.chooseSquareImage,
            style: AppTextStyles.secondary(context),
          ),
          const SizedBox(height: 20),
          // Drop zone (mockup .f-dropzone): dashed frame, accepts a file
          // dragged from Explorer, opens the file dialog on click.
          PhotoDropTarget(
            onDropped: (bytes) => setState(() => _picked = bytes),
            builder: (context, dragging) => fl.HoverButton(
              onPressed: _browse,
              cursor: SystemMouseCursors.click,
              builder: (context, states) {
                final active = dragging || states.isHovered;
                return CustomPaint(
                  painter: DashedBorderPainter(
                    color: active ? palette.primary : palette.secondaryText,
                    radius: AppRadius.fluent,
                  ),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 160),
                    padding: const EdgeInsets.all(AppSpacing.m),
                    decoration: BoxDecoration(
                      color: active
                          ? Color.alphaBlend(
                              palette.subtleHover,
                              palette.surface2,
                            )
                          : palette.surface2,
                      borderRadius: BorderRadius.circular(AppRadius.fluent),
                    ),
                    child: picked != null
                        ? _Preview(bytes: picked, onChange: _browse)
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                AppIcons.upload,
                                size: 32,
                                color: palette.primary,
                              ),
                              const SizedBox(height: AppSpacing.s),
                              Text(
                                dragging
                                    ? AppStrings.dropImageHere
                                    : AppStrings.dragImageHere,
                                style: AppTextStyles.body(context),
                              ),
                              const SizedBox(height: AppSpacing.s),
                              Text(
                                AppStrings.photoRequirements,
                                style: AppTextStyles.caption(context),
                              ),
                              const SizedBox(height: AppSpacing.m),
                              AppButton.secondary(
                                label: AppStrings.browseFilesButton,
                                icon: AppIcons.gallery,
                                onPressed: _browse,
                              ),
                            ],
                          ),
                  ),
                );
              },
            ),
          ),
          if (widget.hasPhoto) ...[
            // Not in the mockup: needed to go back to the letter avatar.
            const SizedBox(height: AppSpacing.sm),
            AppButton.danger(
              label: AppStrings.removePhoto,
              icon: AppIcons.delete,
              expand: true,
              onPressed: () =>
                  Navigator.of(context).pop(const RemoveProfilePhoto()),
            ),
          ],
        ],
      ),
      actions: [
        fl.FilledButton(
          onPressed: picked == null
              ? null
              : () => Navigator.of(context).pop(NewProfilePhoto(picked)),
          child: const Text(AppStrings.save),
        ),
        fl.Button(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
      ],
    );
  }
}

/// The chosen image, round as it will look, with "Browse files…" to pick
/// another one.
class _Preview extends StatelessWidget {
  const _Preview({required this.bytes, required this.onChange});

  final Uint8List bytes;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ClipOval(
          child: Image.memory(
            bytes,
            width: 96,
            height: 96,
            fit: BoxFit.cover,
            // Not an image after all: the upload will report it.
            errorBuilder: (_, _, _) =>
                const SizedBox.square(dimension: 96, child: Icon(Icons.image)),
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        AppButton.secondary(
          label: AppStrings.browseFilesButton,
          icon: AppIcons.gallery,
          onPressed: onChange,
        ),
      ],
    );
  }
}
