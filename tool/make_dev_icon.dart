// Makes the development build's launcher icon (LR7): the app icon with
// its teal turned orange, so "Tunets Dev" is told apart on the home screen.
//
//   dart run tool/make_dev_icon.dart
//   dart run flutter_launcher_icons -f flutter_launcher_icons-dev.yaml
//
// The second command writes the icons into android/app/src/dev/res, which
// Gradle uses for the dev flavor only.

import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  const out = 'assets/icon/dev';
  Directory(out).createSync(recursive: true);

  for (final name in [
    'app_icon.png',
    'adaptive_background.png',
    'adaptive_foreground.png',
  ]) {
    final source = img.decodePng(File('assets/icon/$name').readAsBytesSync())!;
    // Teal (hue ≈ 175°) → orange (hue ≈ 28°); white and transparent stay.
    final orange = img.adjustColor(
      source,
      hue: -147,
      saturation: 1.5,
      brightness: 1.4,
    );
    File('$out/$name').writeAsBytesSync(img.encodePng(orange));
    stdout.writeln('$out/$name');
  }
}
