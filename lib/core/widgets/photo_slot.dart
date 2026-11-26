// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:fluent_ui/fluent_ui.dart' as fl;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/photos/bloc/photo_upload_bloc.dart';
import '../platform/platform_style.dart';
import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_button.dart';
import 'brand.dart';
import 'dashed_border.dart';
import 'photo_pickers.dart';
import 'photo_viewer.dart';
import 'progress.dart';

/// Catch photo in the trip form (FR-5), driven by the [PhotoUploadBloc]
/// above it.
///
/// * no photo: Android — tonal "Add photo" button (camera / gallery sheet);
///   Windows — dashed drop zone ("Drag a photo here or browse files");
/// * preparing / uploading: spinner with the step;
/// * uploaded: thumbnail (tap to enlarge) with Replace and Remove;
/// * failed: the reason, Retry (network errors) and Choose another.
class PhotoSlot extends StatelessWidget {
  const PhotoSlot({super.key, this.addLabel});

  /// Label of the Android "Add photo" button (e.g. "Add trip photo").
  final String? addLabel;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<PhotoUploadBloc>();
    final state = context.watch<PhotoUploadBloc>().state;

    Future<void> choose() async {
      final bytes = await choosePhoto(context);
      if (bytes != null) bloc.add(PhotoPicked(bytes));
    }

    return PhotoDropTarget(
      enabled: !state.isBusy,
      onDropped: (bytes) => bloc.add(PhotoPicked(bytes)),
      builder: (context, dragging) => switch (state) {
        PhotoEmpty() =>
          PlatformStyle.isFluent
              ? _FluentDropZone(dragging: dragging, onBrowse: choose)
              : AppButton.tonal(
                  label: addLabel ?? AppStrings.addPhoto,
                  icon: AppIcons.camera,
                  expand: true,
                  onPressed: choose,
                ),
        PhotoProcessing() || PhotoUploading() => _Row(
          photoUrl: state.photo?.url,
          dragging: dragging,
          leading: const AppProgressIndicator(size: 20),
          message: state is PhotoProcessing
              ? AppStrings.preparingPhoto
              : AppStrings.uploadingPhoto,
        ),
        PhotoUploaded(:final photo) => _Row(
          photoUrl: photo.url,
          dragging: dragging,
          // Taken offline: kept on the device until the network is back.
          message: photo.isPending ? AppStrings.photoWaitingUpload : null,
          leading: photo.isPending ? Icon(AppIcons.offline, size: 18) : null,
          actions: [
            AppButton.secondary(
              label: AppStrings.replacePhoto,
              icon: AppIcons.photo,
              onPressed: choose,
            ),
            AppButton.text(
              label: AppStrings.remove,
              icon: AppIcons.delete,
              onPressed: () => bloc.add(const PhotoRemoved()),
            ),
          ],
        ),
        PhotoUploadFailure(:final message, :final canRetry) => _Row(
          photoUrl: state.photo?.url,
          dragging: dragging,
          message: message,
          isError: true,
          actions: [
            if (canRetry)
              AppButton.secondary(
                label: AppStrings.retry,
                icon: AppIcons.retry,
                onPressed: () => bloc.add(const PhotoUploadRetried()),
              ),
            AppButton.text(
              label: AppStrings.chooseAnotherPhoto,
              icon: AppIcons.photo,
              onPressed: choose,
            ),
          ],
        ),
      },
    );
  }
}

/// Thumbnail (when there is a photo) + status text and/or buttons.
class _Row extends StatelessWidget {
  const _Row({
    required this.dragging,
    this.photoUrl,
    this.leading,
    this.message,
    this.isError = false,
    this.actions = const [],
  });

  final bool dragging;
  final String? photoUrl;
  final Widget? leading;
  final String? message;
  final bool isError;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final url = photoUrl;
    final content = Row(
      children: [
        if (url != null) ...[
          Semantics(
            button: true,
            label: AppStrings.openPhoto,
            child: GestureDetector(
              onTap: () => showPhotoViewer(context, url),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: FishThumbnail(size: 64, photoUrl: url),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.m),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message != null)
                Row(
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: AppSpacing.s),
                    ] else if (isError) ...[
                      Icon(AppIcons.error, size: 18, color: palette.error),
                      const SizedBox(width: AppSpacing.s),
                    ],
                    Flexible(
                      child: Text(
                        message!,
                        style: AppTextStyles.secondary(context)
                            .copyWith(color: isError ? palette.error : null),
                      ),
                    ),
                  ],
                ),
              if (message != null && actions.isNotEmpty)
                const SizedBox(height: AppSpacing.s),
              if (actions.isNotEmpty)
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: actions,
                ),
            ],
          ),
        ),
      ],
    );
    // Windows: a file dragged over an existing photo highlights the row.
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.fluent),
        border: Border.all(
          color: dragging ? palette.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: content,
    );
  }
}

// ===== Windows (Fluent) =====

/// Dashed drop zone from the mockup; a dragged file highlights it.
class _FluentDropZone extends StatelessWidget {
  const _FluentDropZone({required this.dragging, required this.onBrowse});

  final bool dragging;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return fl.HoverButton(
      onPressed: onBrowse,
      cursor: SystemMouseCursors.click,
      builder: (context, states) {
        final active = dragging || states.isHovered;
        return fl.FocusBorder(
          focused: states.isFocused,
          child: CustomPaint(
            painter: DashedBorderPainter(
              color: active ? palette.primary : palette.secondaryText,
              radius: AppRadius.fluent,
            ),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 96),
              padding: const EdgeInsets.all(AppSpacing.m),
              decoration: BoxDecoration(
                color: active
                    ? Color.alphaBlend(palette.subtleHover, palette.surface2)
                    : palette.surface2,
                borderRadius: BorderRadius.circular(AppRadius.fluent),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(AppIcons.photo, size: 24, color: palette.primary),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    dragging
                        ? AppStrings.dropImageHere
                        : AppStrings.dragPhotoHere,
                    style: AppTextStyles.body(context),
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: AppStrings.browseFilesPrefix),
                        TextSpan(
                          text: AppStrings.browseFiles,
                          style: TextStyle(color: palette.primary),
                        ),
                        const TextSpan(text: ' · '),
                        const TextSpan(text: AppStrings.photoRequirements),
                      ],
                    ),
                    style: AppTextStyles.caption(context),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
