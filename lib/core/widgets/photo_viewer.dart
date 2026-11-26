import 'package:flutter/material.dart';

import '../strings/app_strings.dart';
import 'cached_photo.dart';
import 'progress.dart';

/// Full-screen photo (catch or profile): pinch / scroll to zoom, tap
/// outside or Esc / back to close. Shown from the device cache, so it
/// works offline for photos already seen.
Future<void> showPhotoViewer(BuildContext context, String url) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (context) => Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: CachedPhoto(
                    url: url,
                    fit: BoxFit.contain,
                    semanticLabel: AppStrings.openPhoto,
                    placeholder: const AppProgressIndicator(),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
