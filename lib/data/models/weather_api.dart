import 'trip.dart';

/// A place found by the Open-Meteo geocoding API
/// (`GET https://geocoding-api.open-meteo.com/v1/search`).
class GeoLocation {
  const GeoLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.country,
    this.region,
  });

  /// One item of the response's `results` list.
  factory GeoLocation.fromJson(Map<String, dynamic> json) => GeoLocation(
    name: json['name'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    country: json['country'] as String?,
    region: json['admin1'] as String?,
  );

  final String name;
  final double latitude;
  final double longitude;
  final String? country;

  /// Oblast / state (`admin1`).
  final String? region;

  /// "Svitiaz, Volyn Oblast, Ukraine".
  String get label => [name, region, country].whereType<String>().join(', ');
}

/// Hourly weather from the Open-Meteo forecast / archive APIs: parallel
/// lists, one value per hour of `time`.
class HourlyWeather {
  const HourlyWeather({
    required this.time,
    required this.temperatureC,
    required this.pressureHpa,
    required this.windSpeed,
    required this.windDirectionDeg,
  });

  /// The response's `hourly` object. Missing values come as `null` (e.g.
  /// the archive's last days), so every list is nullable.
  factory HourlyWeather.fromJson(Map<String, dynamic> json) {
    List<double?> numbers(String key) => [
      for (final v in json[key] as List) (v as num?)?.toDouble(),
    ];
    return HourlyWeather(
      // Local time of the place (requested with `timezone=auto`).
      time: [for (final t in json['time'] as List) DateTime.parse(t as String)],
      temperatureC: numbers('temperature_2m'),
      pressureHpa: numbers('surface_pressure'),
      windSpeed: numbers('wind_speed_10m'),
      windDirectionDeg: numbers('wind_direction_10m'),
    );
  }

  final List<DateTime> time;
  final List<double?> temperatureC;
  final List<double?> pressureHpa;

  /// m/s (requested with `wind_speed_unit=ms`).
  final List<double?> windSpeed;
  final List<double?> windDirectionDeg;

  /// The weather in the hour closest to [moment] that has all values;
  /// `null` when there is no such hour.
  Weather? at(DateTime moment) {
    int? best;
    for (var i = 0; i < time.length; i++) {
      if (temperatureC[i] == null ||
          pressureHpa[i] == null ||
          windSpeed[i] == null ||
          windDirectionDeg[i] == null) {
        continue;
      }
      if (best == null ||
          time[i].difference(moment).abs() <
              time[best].difference(moment).abs()) {
        best = i;
      }
    }
    if (best == null) return null;
    return Weather(
      temperatureC: temperatureC[best]!.round(),
      pressureHpa: pressureHpa[best]!.round(),
      windDirection: compassPoint(windDirectionDeg[best]!),
      windSpeed: windSpeed[best]!.round(),
    );
  }

  /// 0° → N, 45° → NE, … (eight points, as in the form).
  static String compassPoint(double degrees) {
    final index = ((degrees % 360 + 22.5) / 45).floor() % 8;
    return Weather.compassPoints[index];
  }
}
