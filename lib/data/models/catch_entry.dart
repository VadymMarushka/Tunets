import 'stored_photo.dart';

/// One kind of fish caught during a trip (a trip has 0…N entries).
class CatchEntry {
  const CatchEntry({
    required this.species,
    required this.weightKg,
    required this.count,
    this.photo,
  });

  /// Reads both the local JSON file and a Firestore map (same keys).
  factory CatchEntry.fromJson(Map<String, dynamic> json) {
    final url = json['photoUrl'] as String?;
    final path = json['photoPath'] as String?;
    return CatchEntry(
      species: json['species'] as String,
      weightKg: (json['weightKg'] as num).toDouble(),
      count: (json['count'] as num).toInt(),
      photo: url != null && path != null
          ? StoredPhoto(url: url, path: path)
          : null,
    );
  }

  final String species;

  /// Weight of a single fish.
  final double weightKg;
  final int count;

  /// Catch photo in the cloud storage, if the user added one (FR-5).
  final StoredPhoto? photo;

  double get totalKg => weightKg * count;

  Map<String, dynamic> toJson() => {
    'species': species,
    'weightKg': weightKg,
    'count': count,
    if (photo != null) ...{'photoUrl': photo!.url, 'photoPath': photo!.path},
  };
}
