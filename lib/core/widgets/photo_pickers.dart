// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../platform/platform_style.dart';
import '../strings/app_strings.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'dialogs.dart';

/// Asks the user for a photo (FR-5) and returns its bytes, or `null` when
/// cancelled.
///
/// * Android: bottom sheet "Take photo with camera" / "Choose from
///   gallery", then the system camera or photo picker;
/// * Windows: the system file dialog right away (no camera flow).
Future<Uint8List?> choosePhoto(BuildContext context) async {
  // ----- Windows (Fluent); the Android (Material 3) version follows -----
  if (PlatformStyle.isFluent) return pickPhoto(context, ImageSource.gallery);

  final source = await showModalBottomSheet<ImageSource>(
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
              AppStrings.addPhoto,
              style: AppTextStyles.subtitle(context),
            ),
          ),
          ListTile(
            leading: Icon(AppIcons.camera),
            title: const Text(AppStrings.takePhoto),
            onTap: () => Navigator.of(context).pop(ImageSource.camera),
          ),
          ListTile(
            leading: Icon(AppIcons.gallery),
            title: const Text(AppStrings.chooseFromGallery),
            onTap: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  return pickPhoto(context, source);
}

/// Opens the camera or the gallery / file dialog through `image_picker`.
Future<Uint8List?> pickPhoto(BuildContext context, ImageSource source) async {
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      // Android: the picker itself scales big camera photos down, so they
      // stay well under the 5 MB limit. `PhotoProcessor` shrinks further.
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 90,
      requestFullMetadata: false,
    );
    return await file?.readAsBytes();
  } on PlatformException {
    if (context.mounted) {
      showNotice(
        context,
        source == ImageSource.camera
            ? AppStrings.cameraUnavailable
            : AppStrings.galleryUnavailable,
        kind: NoticeKind.error,
      );
    }
    return null;
  }
}

/// Windows (Fluent) only: makes [builder]'s widget accept an image file
/// dragged from Explorer (an LR2 Windows feature). [builder] gets whether
/// a file is being dragged over it, to highlight the drop zone.
/// On Android it just builds the child.
class PhotoDropTarget extends StatefulWidget {
  const PhotoDropTarget({
    super.key,
    required this.onDropped,
    required this.builder,
    this.enabled = true,
  });

  final ValueChanged<Uint8List> onDropped;
  final Widget Function(BuildContext context, bool dragging) builder;
  final bool enabled;

  @override
  State<PhotoDropTarget> createState() => _PhotoDropTargetState();
}

class _PhotoDropTargetState extends State<PhotoDropTarget> {
  bool _dragging = false;

  Future<void> _onDone(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (details.files.length != 1) {
      showNotice(context, AppStrings.onlyOneImage, kind: NoticeKind.info);
      return;
    }
    final bytes = await details.files.single.readAsBytes();
    widget.onDropped(bytes);
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformStyle.isFluent || !widget.enabled) {
      return widget.builder(context, false);
    }
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: _onDone,
      child: widget.builder(context, _dragging),
    );
  }
}
