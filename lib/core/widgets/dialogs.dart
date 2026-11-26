// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:fluent_ui/fluent_ui.dart' as fl;
import 'package:flutter/material.dart';

import '../platform/platform_style.dart';
import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'notice_stack.dart';

/// Confirmation for destructive actions: Material dialog on Android,
/// ContentDialog on Windows. Returns `true` when the user confirms.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
}) async {
  final palette = AppPalette.of(context);
  final bool? result;

  // ----- Windows (Fluent); the Android (Material 3) version follows -----
  if (PlatformStyle.isFluent) {
    result = await fl.showDialog<bool>(
      context: context,
      builder: (context) => fl.ContentDialog(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogWidth),
        title: Text(title),
        content: Text(message),
        actions: [
          fl.FilledButton(
            style: destructive
                ? fl.ButtonStyle(
                    backgroundColor: WidgetStatePropertyAll(palette.error),
                    foregroundColor: WidgetStatePropertyAll(
                      palette.isDark ? Colors.black : Colors.white,
                    ),
                  )
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
          fl.Button(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(AppStrings.cancel),
          ),
        ],
      ),
    );
  } else {
    result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            style: destructive
                ? TextButton.styleFrom(foregroundColor: palette.error)
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }
  return result ?? false;
}

enum NoticeKind { info, success, error }

/// Short non-blocking message: Snackbar on Android, InfoBar on Windows.
void showNotice(
  BuildContext context,
  String message, {
  NoticeKind kind = NoticeKind.success,
}) {
  // ----- Windows (Fluent); the Android (Material 3) version follows -----
  if (PlatformStyle.isFluent) {
    // Bottom-right column of up to 3 notifications (see notice_stack.dart).
    FluentNoticeStack.show(
      context,
      message,
      severity: switch (kind) {
        NoticeKind.info => fl.InfoBarSeverity.info,
        NoticeKind.success => fl.InfoBarSeverity.success,
        NoticeKind.error => fl.InfoBarSeverity.error,
      },
    );
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Error shown inside a form (Windows): an InfoBar with an optional bold
/// [title] before the [message], as in the mockup ("Can't save yet").
class FormErrorBar extends StatelessWidget {
  const FormErrorBar({super.key, required this.message, this.title});

  final String message;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return fl.InfoBar(
      severity: fl.InfoBarSeverity.error,
      title: Text(title ?? message),
      content: title == null ? null : Text(message),
    );
  }
}
