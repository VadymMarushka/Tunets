import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// The picked file can't be used as a photo.
class PhotoFailure implements Exception {
  const PhotoFailure(this.message);

  final String message;

  static const wrongFormat = PhotoFailure('Choose a JPEG or PNG image.');
  static const tooLarge = PhotoFailure('The image is larger than 5 MB.');
  static const damaged = PhotoFailure("The image file can't be read.");

  @override
  String toString() => 'PhotoFailure: $message';
}

/// Prepares a picked image for upload (FR-5): checks the format (JPEG,
/// PNG) and size (up to 5 MB), then shrinks it to at most [maxSide] px
/// and re-encodes it as JPEG, so uploads and downloads stay small.
class PhotoProcessor {
  const PhotoProcessor({this.maxSide = 1600, this.quality = 85});

  static const maxBytes = 5 * 1024 * 1024;

  final int maxSide;
  final int quality;

  /// Throws [PhotoFailure].
  Future<Uint8List> prepare(Uint8List bytes) async {
    if (!isJpeg(bytes) && !isPng(bytes)) throw PhotoFailure.wrongFormat;
    if (bytes.length > maxBytes) throw PhotoFailure.tooLarge;
    // Decoding and encoding take a while on big photos: do it off the UI
    // thread.
    final result = await compute(_shrink, (
      bytes: bytes,
      maxSide: maxSide,
      quality: quality,
    ));
    if (result == null) throw PhotoFailure.damaged;
    return result;
  }

  /// JPEG files start with FF D8 FF.
  static bool isJpeg(Uint8List b) =>
      b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

  /// PNG files start with 89 50 4E 47 ("‰PNG").
  static bool isPng(Uint8List b) =>
      b.length > 4 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47;
}

Uint8List? _shrink(({Uint8List bytes, int maxSide, int quality}) input) {
  final decoded = img.decodeImage(input.bytes);
  if (decoded == null) return null;
  // Phone cameras store the rotation as EXIF; apply it before resizing
  // (the EXIF data isn't kept).
  var image = img.bakeOrientation(decoded);
  final longest = image.width > image.height ? image.width : image.height;
  if (longest > input.maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: input.maxSide)
        : img.copyResize(image, height: input.maxSide);
  }
  // JPEG has no transparency: put PNG images on a white background.
  if (image.hasAlpha) {
    final background = img.Image(width: image.width, height: image.height)
      ..clear(img.ColorRgb8(255, 255, 255));
    image = img.compositeImage(background, image);
  }
  return img.encodeJpg(image, quality: input.quality);
}
