// Parts of fluent_ui 4.17.0 pickers.dart (Copyright 2020 Bruno D'Luka,
// BSD 3-Clause license: see LICENSE_fluent_ui), changed for the copied
// date_picker.dart and time_picker.dart:
//
// * YesNoPickerControl — the accept / cancel row, as in WinUI's
//   DatePickerFlyout: Accept (E8FB) and Cancel (E711) glyphs of the same
//   size (the package uses CheckMark / ChromeClose of different sizes);
// * Picker — the popup is centered on the field and kept inside the
//   window (see the comment in PickerState.open).
//
// ignore_for_file: implementation_imports, type=lint

import 'dart:math';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:fluent_ui/src/controls/pickers/pickers.dart'
    show PickerBuilder;
import 'package:flutter/foundation.dart';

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

/// A widget that provides a flyout-style picker popup.
///
/// This is the base widget used by [DatePicker] and [TimePicker] to display
/// their selection popups.
class Picker extends StatefulWidget {
  /// Creates a picker flyout
  const Picker({
    required this.child,
    required this.pickerContent,
    required this.pickerHeight,
    super.key,
  });

  /// The builder for the picker button.
  final PickerBuilder child;

  /// The builder for the picker popup content.
  final WidgetBuilder pickerContent;

  /// The height of the picker popup.
  final double pickerHeight;

  @override
  State<Picker> createState() => PickerState();
}

/// The state for a [Picker] widget.
class PickerState extends State<Picker> {
  late final GlobalKey _childKey = GlobalKey(debugLabel: '${widget.child} key');

  /// Opens the picker popup.
  Future<void> open() {
    assert(
      _childKey.currentContext != null,
      'The child must have been built at least once',
    );

    final navigator = Navigator.of(context);

    final box = _childKey.currentContext!.findRenderObject()! as RenderBox;
    final childOffset = box.localToGlobal(
      Offset.zero,
      ancestor: navigator.context.findRenderObject(),
    );

    final rootBox = navigator.context.findRenderObject()! as RenderBox;

    final isAcrylicDisabled = DisableAcrylic.of(context) != null;

    return navigator.push(
      PageRouteBuilder(
        barrierColor: Colors.transparent,
        opaque: false,
        barrierDismissible: true,
        fullscreenDialog: true,
        pageBuilder: (context, primary, _) {
          assert(debugCheckHasFluentTheme(context));
          assert(debugCheckHasMediaQuery(context));

          final rootHeight = rootBox.size.height;

          // centeredOffset is the y of the highlight tile. 0.41 is a eyeballed
          // value from the Win UI 3 Gallery
          final centeredOffset = widget.pickerHeight * 0.41;
          // the popup menu y is the [button y] - [y of highlight tile]
          var y = childOffset.dy - centeredOffset;

          // if the popup menu [y] + picker height overlaps the screen height, make
          // it to the bottom of the screen
          if (y + widget.pickerHeight > rootHeight) {
            const bottomMargin = 8.0;
            y = rootHeight - widget.pickerHeight - bottomMargin;
            // y = 0;
            // if the popup menu [y] is off screen on the top, make it to the top of
            // the screen
          } else if (y < 0) {
            y = 0;
          }

          y = clampDouble(y, 0, rootHeight);

          final theme = FluentTheme.of(context);

          // If the screen is smaller than 260, we ensure the popup will fit in the
          // screen. https://github.com/bdlukaa/fluent_ui/issues/544
          final minWidth = min(260, MediaQuery.widthOf(context));
          final width = max(box.size.width, minWidth);
          // Changed from fluent_ui: centered on the field, as WinUI's picker
          // flyout, and kept inside the window. (fluent_ui moves a popup
          // wider than the field a quarter of its width to the left and
          // doesn't clamp it, so next to the navigation pane it went off the
          // content area and its left edge was cut off.)
          const margin = 8.0;
          final maxX = max(margin, rootBox.size.width - width - margin);
          final x = clampDouble(
            childOffset.dx + (box.size.width - width) / 2,
            margin,
            maxX,
          );

          final view = Stack(
            children: [
              // We can not use PositionedDirectional here
              // See https://github.com/bdlukaa/fluent_ui/issues/675
              Positioned(
                left: x,
                top: y,
                height: widget.pickerHeight,
                width: width.toDouble(),
                child: FadeTransition(
                  opacity: primary,
                  child: Acrylic(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                      side: BorderSide(
                        color: theme.resources.surfaceStrokeColorFlyout,
                        width: 0.6,
                      ),
                    ),
                    child: Container(
                      height: widget.pickerHeight,
                      width: box.size.width,
                      decoration: ShapeDecoration(
                        color: theme.menuColor.withValues(
                          alpha: kMenuColorOpacity,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                          side: BorderSide(
                            color: theme.resources.surfaceStrokeColorFlyout,
                            width: 0.6,
                          ),
                        ),
                      ),
                      child: MediaQuery.withNoTextScaling(
                        child: widget.pickerContent(context),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
          if (isAcrylicDisabled) return DisableAcrylic(child: view);
          return view;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    assert(debugCheckHasFluentTheme(context));
    final theme = FluentTheme.of(context);

    return KeyedSubtree(
      key: _childKey,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 296),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: theme.resources.textFillColorPrimary),
          child: widget.child(context, open),
        ),
      ),
    );
  }
}
