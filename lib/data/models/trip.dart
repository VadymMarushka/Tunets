import 'package:cloud_firestore/cloud_firestore.dart' show GeoPoint, Timestamp;

import 'catch_entry.dart';
import 'stored_photo.dart';
import 'trip_location.dart';

class Weather {
  const Weather({
    required this.temperatureC,
    required this.pressureHpa,
    required this.windDirection,
    required this.windSpeed,
  });

  factory Weather.fromJson(Map<String, dynamic> json) => Weather(
    temperatureC: json['temperatureC'] as int,
    pressureHpa: json['pressureHpa'] as int,
    windDirection: json['windDirection'] as String,
    windSpeed: json['windSpeed'] as int,
  );

  /// Wind directions offered in the form, clockwise from north.
  static const compassPoints = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

  final int temperatureC;
  final int pressureHpa;

  /// Compass point (N, NE…); empty when not set.
  final String windDirection;

  /// Wind speed in m/s.
  final int windSpeed;

  String get temperatureLabel => '$temperatureC°C';
  String get pressureLabel => '$pressureHpa hPa';
  String get windLabel => '$windDirection $windSpeed m/s'.trim();

  Map<String, dynamic> toJson() => {
    'temperatureC': temperatureC,
    'pressureHpa': pressureHpa,
    'windDirection': windDirection,
    'windSpeed': windSpeed,
  };
}

/// A fishing trip record (FR-4).
class Trip {
  const Trip({
    required this.id,
    required this.dateTime,
    required this.waterBody,
    required this.weather,
    this.tackle = const [],
    this.catches = const [],
    this.notes = '',
    this.photo,
    this.location,
  });

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
    id: json['id'] as String,
    dateTime: DateTime.parse(json['dateTime'] as String),
    waterBody: json['waterBody'] as String,
    weather: Weather.fromJson(json['weather'] as Map<String, dynamic>),
    tackle: [for (final t in json['tackle'] as List) t as String],
    catches: [
      for (final c in json['catches'] as List)
        CatchEntry.fromJson(c as Map<String, dynamic>),
    ],
    notes: json['notes'] as String? ?? '',
    photo: _photoFrom(json),
    location: switch (json['location']) {
      final Map<String, dynamic> at => TripLocation.fromJson(at),
      _ => null,
    },
  );

  final String id;
  final DateTime dateTime;
  final String waterBody;
  final Weather weather;
  final List<String> tackle;
  final List<CatchEntry> catches;
  final String notes;

  /// Photo of the trip itself (the place, the company), shown at the top
  /// of the trip (FR-5). Catch photos are in [catches].
  final StoredPhoto? photo;

  /// Where the trip took place (device GPS when the trip was created);
  /// "Fill weather" in the form takes the weather for this point.
  final TripLocation? location;

  /// Document `users/{uid}/trips/{id}` in Cloud Firestore. The id is the
  /// document id, not a field; the date is a Firestore [Timestamp].
  factory Trip.fromFirestore(String id, Map<String, dynamic> data) => Trip(
    id: id,
    dateTime: (data['dateTime'] as Timestamp).toDate(),
    waterBody: data['waterBody'] as String,
    weather: Weather.fromJson(_intMap(data['weather'])),
    tackle: [for (final t in data['tackle'] as List? ?? const []) t as String],
    catches: [
      for (final c in data['catches'] as List? ?? const [])
        CatchEntry.fromJson(Map<String, dynamic>.from(c as Map)),
    ],
    notes: data['notes'] as String? ?? '',
    photo: _photoFrom(data),
    location: switch (data['location']) {
      final GeoPoint at => TripLocation(
        latitude: at.latitude,
        longitude: at.longitude,
      ),
      _ => null,
    },
  );

  bool get hasCatch => catches.isNotEmpty;

  int get fishCount => catches.fold(0, (sum, c) => sum + c.count);

  double get totalKg => catches.fold(0.0, (sum, c) => sum + c.totalKg);

  /// All photos of this trip: its own and the catch photos (to delete
  /// with the trip, or after an edit removed some).
  List<StoredPhoto> get photos => [
    ?photo,
    for (final c in catches)
      if (c.photo != null) c.photo!,
  ];

  /// The picture at the top of the trip: its own photo, otherwise the
  /// first catch photo.
  StoredPhoto? get coverPhoto {
    if (photo != null) return photo;
    for (final c in catches) {
      if (c.photo != null) return c.photo;
    }
    return null;
  }

  /// For the local JSON file ([LocalTripsRepository]).
  Map<String, dynamic> toJson() => {
    'id': id,
    'dateTime': dateTime.toIso8601String(),
    'waterBody': waterBody,
    'weather': weather.toJson(),
    'tackle': tackle,
    'catches': [for (final c in catches) c.toJson()],
    'notes': notes,
    if (photo != null) ...{'photoUrl': photo!.url, 'photoPath': photo!.path},
    if (location != null) 'location': location!.toJson(),
  };

  /// Fields of the Firestore document (without the id and timestamps,
  /// which the repository adds).
  Map<String, dynamic> toFirestore() => {
    'dateTime': Timestamp.fromDate(dateTime),
    'waterBody': waterBody,
    'weather': weather.toJson(),
    'tackle': tackle,
    'catches': [for (final c in catches) c.toJson()],
    'notes': notes,
    // Always written, so an update that removes the photo clears them.
    'photoUrl': photo?.url,
    'photoPath': photo?.path,
    // A Firestore GeoPoint; null clears it, like the photo.
    'location': switch (location) {
      final at? => GeoPoint(at.latitude, at.longitude),
      null => null,
    },
  };

  Trip copyWith({
    String? id,
    Weather? weather,
    List<CatchEntry>? catches,
    StoredPhoto? photo,
    bool clearPhoto = false,
    TripLocation? location,
    bool clearLocation = false,
  }) => Trip(
    id: id ?? this.id,
    dateTime: dateTime,
    waterBody: waterBody,
    weather: weather ?? this.weather,
    tackle: tackle,
    catches: catches ?? this.catches,
    notes: notes,
    photo: clearPhoto ? null : (photo ?? this.photo),
    location: clearLocation ? null : (location ?? this.location),
  );

  static StoredPhoto? _photoFrom(Map<String, dynamic> data) {
    final url = data['photoUrl'] as String?;
    final path = data['photoPath'] as String?;
    return url != null && path != null
        ? StoredPhoto(url: url, path: path)
        : null;
  }

  /// Firestore returns numbers as `num` (an int may come back as a double
  /// on some platforms), so the weather map is normalised to ints.
  static Map<String, dynamic> _intMap(Object? value) => {
    for (final e in (value as Map).entries)
      e.key as String: e.value is num ? (e.value as num).toInt() : e.value,
  };
}
