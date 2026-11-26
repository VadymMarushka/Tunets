import 'dart:typed_data';

import 'package:fishing_diary/core/utils/photo_processor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Checks and shrinks a picked image before upload (FR-5).
void main() {
  const processor = PhotoProcessor();

  Uint8List png(int width, int height) =>
      img.encodePng(img.Image(width: width, height: height, numChannels: 4));

  test('a big PNG becomes a JPEG of at most 1600 px', () async {
    final result = await processor.prepare(png(1000, 3200));
    expect(PhotoProcessor.isJpeg(result), isTrue);
    final image = img.decodeJpg(result)!;
    expect([image.width, image.height], [500, 1600]);
  });

  test('a small JPEG keeps its size', () async {
    final jpeg = img.encodeJpg(img.Image(width: 300, height: 200));
    final image = img.decodeJpg(await processor.prepare(jpeg))!;
    expect([image.width, image.height], [300, 200]);
  });

  test('other formats and files over 5 MB are rejected', () async {
    final gif = img.encodeGif(img.Image(width: 10, height: 10));
    await expectLater(
      processor.prepare(gif),
      throwsA(same(PhotoFailure.wrongFormat)),
    );

    // A JPEG header followed by 5 MB + 1 byte.
    final huge = Uint8List(PhotoProcessor.maxBytes + 1)
      ..setAll(0, [0xFF, 0xD8, 0xFF]);
    await expectLater(
      processor.prepare(huge),
      throwsA(same(PhotoFailure.tooLarge)),
    );
  });

  test('a file that only looks like an image is reported', () async {
    final broken = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0, 1, 2, 3]);
    await expectLater(
      processor.prepare(broken),
      throwsA(same(PhotoFailure.damaged)),
    );
  });
}
