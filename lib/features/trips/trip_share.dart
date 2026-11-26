// PLATFORM-SPECIFIC CODE: Android only (LR2: "share the catch through the
// system Share menu"). Windows has no share sheet in the mockup.

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/services/photo_cache.dart';
import '../../core/strings/app_strings.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/trip.dart';

/// Opens the system share sheet with a short summary of [trip] and its
/// first catch photo (taken from the device cache, downloaded if needed;
/// offline and not cached — the text alone is shared).
Future<void> shareTrip(BuildContext context, Trip trip) async {
  final catchSummary = trip.hasCatch
      ? '${AppStrings.fishCount(trip.fishCount)}, '
            '${Formatters.kg(trip.totalKg)}'
      : AppStrings.noCatch;
  final text = AppStrings.shareText(
    waterBody: trip.waterBody,
    date: Formatters.date(trip.dateTime),
    catchSummary: catchSummary,
  );

  final files = <XFile>[];
  final photos = trip.photos;
  if (photos.isNotEmpty) {
    try {
      final file = await context.read<PhotoCache>().get(photos.first.url);
      files.add(XFile(file.path, mimeType: 'image/jpeg'));
    } on Exception {
      // No photo available offline: share the text only.
    }
  }

  await SharePlus.instance.share(
    ShareParams(
      text: text,
      subject: trip.waterBody,
      files: files.isEmpty ? null : files,
    ),
  );
}
