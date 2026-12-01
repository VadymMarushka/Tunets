import '../models/trip.dart';
import '../models/trip_location.dart';
import '../models/weather_api.dart';
import '../remote/open_meteo_client.dart';

export '../remote/open_meteo_client.dart' show WeatherFailure;

/// Weather at a trip's place and time, from an external REST API
/// (LR6, task 9). "Fill weather" in the trip form copies it into the
/// weather fields, which stay editable.
abstract interface class WeatherRepository {
  /// Throws [WeatherFailure].
  Future<Weather> weatherAt(TripLocation at, DateTime dateTime);
}

/// [WeatherRepository] on Open-Meteo: the forecast API (last 3 months and
/// next 2 weeks) or the archive API (older dates), hourly temperature,
/// pressure and wind of that day; the hour closest to the trip time wins.
class OpenMeteoWeatherRepository implements WeatherRepository {
  OpenMeteoWeatherRepository({
    OpenMeteoClient? client,
    DateTime Function()? now,
  }) : _client = client ?? OpenMeteoClient(),
       _now = now ?? DateTime.now;

  /// The forecast API keeps this many past days; older dates use the
  /// archive.
  static const _forecastPastDays = 90;
  static const _forecastFutureDays = 15;

  final OpenMeteoClient _client;
  final DateTime Function() _now;

  @override
  Future<Weather> weatherAt(TripLocation at, DateTime dateTime) async {
    final today = _dateOnly(_now());
    final day = _dateOnly(dateTime);
    final daysAgo = today.difference(day).inDays;
    if (daysAgo < -_forecastFutureDays) {
      throw const WeatherFailure(
        'The forecast is available only for the next two weeks.',
      );
    }
    final date = _isoDate(day);
    final point = at.forWeather; // ~1 km is enough for weather.
    final json = await _client.get(
      daysAgo > _forecastPastDays
          ? OpenMeteoClient.archiveUrl
          : OpenMeteoClient.forecastUrl,
      {
        'latitude': point.latitude,
        'longitude': point.longitude,
        'hourly':
            'temperature_2m,surface_pressure,wind_speed_10m,wind_direction_10m',
        'wind_speed_unit': 'ms',
        'timezone': 'auto',
        'start_date': date,
        'end_date': date,
      },
    );
    final hourly = json['hourly'];
    final weather = hourly is Map<String, dynamic>
        ? HourlyWeather.fromJson(hourly).at(dateTime)
        : null;
    if (weather == null) {
      throw const WeatherFailure('No weather data for this date yet.');
    }
    return weather;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
