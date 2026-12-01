/// Where a trip took place: device coordinates taken when the trip was
/// created (GPS works without network), or where the user is now (the
/// Home "Fishing conditions" card).
///
/// Stored with 4 decimal places (about 10 m) — enough to find the spot on
/// a map. The weather service gets them rounded to 2 places (about 1 km,
/// see [forWeather]): that is enough for weather and doesn't send the
/// exact spot anywhere.
class TripLocation {
  const TripLocation({required this.latitude, required this.longitude});

  /// Device coordinates, rounded to 4 decimal places.
  factory TripLocation.fromDevice(double latitude, double longitude) =>
      TripLocation(
        latitude: _round(latitude, 4),
        longitude: _round(longitude, 4),
      );

  /// Local JSON file ([LocalTripsRepository], the conditions cache).
  factory TripLocation.fromJson(Map<String, dynamic> json) => TripLocation(
    latitude: (json['lat'] as num).toDouble(),
    longitude: (json['lon'] as num).toDouble(),
  );

  final double latitude;
  final double longitude;

  /// Rounded to about 1 km for the weather request (privacy).
  TripLocation get forWeather => TripLocation(
    latitude: _round(latitude, 2),
    longitude: _round(longitude, 2),
  );

  /// `49.8400, 24.0300`
  String get label =>
      '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';

  /// `49.84, 24.03`
  String get shortLabel =>
      '${latitude.toStringAsFixed(2)}, ${longitude.toStringAsFixed(2)}';

  /// The spot on OpenStreetMap (opens in a browser or a map app).
  Uri get mapUrl => Uri.https('www.openstreetmap.org', '/', {
    'mlat': '$latitude',
    'mlon': '$longitude',
  }).replace(fragment: 'map=15/$latitude/$longitude');

  Map<String, dynamic> toJson() => {'lat': latitude, 'lon': longitude};

  static double _round(double value, int places) =>
      double.parse(value.toStringAsFixed(places));

  @override
  bool operator ==(Object other) =>
      other is TripLocation &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'TripLocation($label)';
}
