// The accept / cancel row of the Fluent date and time pickers, as in
// WinUI's DatePickerFlyout: Accept (E8FB) and Cancel (E711) glyphs of the
// same size. Replaces fluent_ui's YesNoPickerControl in the copied pickers
// (date_picker.dart, time_picker.dart); the layout and style are the same.

import 'package:fluent_ui/fluent_ui.dart';

class YesNoPickerControl extends StatelessWidget {
  const YesNoPickerControl({
    required this.onChanged,
    required this.onCancel,
    super.key,
  });

  /// Called when the user selects the accept button.
  final VoidCallback onChanged;

  /// Called when the user selects the cancel button.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    assert(debugCheckHasFluentTheme(context));

    final buttonStyle = ButtonStyle(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => ButtonThemeData.uncheckedInputColor(
          FluentTheme.of(context),
          states,
        ),
      ),
      shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
    );

    Widget button(VoidCallback? onPressed, IconData icon) => Expanded(
      child: Container(
        margin: const EdgeInsetsDirectional.all(4),
        height: kOneLineTileHeight / 1.2,
        child: Button(
          onPressed: onPressed,
          style: buttonStyle,
          child: WindowsIcon(icon, size: 16),
        ),
      ),
    );

    return FocusTheme(
      data: const FocusThemeData(renderOutside: false),
      child: Row(
        children: [
          button(onChanged, WindowsIcons.accept),
          button(onCancel, WindowsIcons.cancel),
        ],
      ),
    );
  }
}
