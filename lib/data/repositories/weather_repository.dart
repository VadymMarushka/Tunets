import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/trip.dart';
import '../models/weather_api.dart';

/// The weather couldn't be found (unknown place, no data, no network).
class WeatherFailure implements Exception {
  const WeatherFailure(this.message);

  final String message;

  @override
  String toString() => 'WeatherFailure: $message';
}

/// Result of a weather lookup: the place that was found and its weather.
class WeatherReport {
  const WeatherReport({required this.place, required this.weather});

  final GeoLocation place;
  final Weather weather;
}

/// Weather at a fishing spot at a given time, from an external REST API
/// (LR6, task 9). Fills the weather fields of the trip form.
abstract interface class WeatherRepository {
  /// Throws [WeatherFailure].
  Future<WeatherReport> weatherAt(String place, DateTime dateTime);
}

/// [WeatherRepository] on the free Open-Meteo API (no key needed), called
/// with Dio:
///
/// 1. geocoding: water body name → coordinates;
/// 2. forecast (last 3 months and next 2 weeks) or archive (older dates):
///    hourly temperature, pressure and wind for that day.
class OpenMeteoWeatherRepository implements WeatherRepository {
  OpenMeteoWeatherRepository({Dio? dio, DateTime Function()? now})
    : _dio = dio ?? Dio(),
      _now = now ?? DateTime.now {
    _dio.options
      ..connectTimeout = const Duration(seconds: 10)
      ..receiveTimeout = const Duration(seconds: 10)
      ..responseType = ResponseType.json;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (kDebugMode) debugPrint('→ GET ${options.uri}');
          handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            debugPrint('← ${response.statusCode} ${response.realUri.path}');
          }
          handler.next(response);
        },
        onError: (error, handler) {
          if (kDebugMode) debugPrint('✗ ${error.type}: ${error.message}');
          handler.next(error);
        },
      ),
    );
  }

  static const _geocodingUrl = 'https://geocoding-api.open-meteo.com/v1/search';
  static const _forecastUrl = 'https://api.open-meteo.com/v1/forecast';
  static const _archiveUrl = 'https://archive-api.open-meteo.com/v1/archive';

  /// The forecast API keeps this many past days; older dates use the
  /// archive.
  static const _forecastPastDays = 90;
  static const _forecastFutureDays = 15;

  final Dio _dio;
  final DateTime Function() _now;

  @override
  Future<WeatherReport> weatherAt(String place, DateTime dateTime) async {
    final name = place.trim();
    if (name.isEmpty) {
      throw const WeatherFailure('Enter the water body first.');
    }
    final location = await _find(name);
    final weather = await _hourly(location, dateTime);
    return WeatherReport(place: location, weather: weather);
  }

  /// Words that name the kind of water body. The geocoder knows places
  /// ("Svitiaz"), not "Lake Svitiaz", so a second try goes without them.
  /// (`\b` is ASCII-only in Dart, so words are matched between spaces.)
  static final _genericWords = RegExp(
    r'(?<=^|\s)(lake|river|pond|reservoir|bay|sea|канал|озеро|річка|ріка|'
    r'ставок|став|водосховище|затока)(?=\s|$)',
    caseSensitive: false,
    unicode: true,
  );

  Future<GeoLocation> _find(String name) async {
    final short = name
        .replaceAll(_genericWords, ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    for (final query in {name, if (short.length >= 2) short}) {
      final json = await _get(_geocodingUrl, {
        'name': query,
        'count': 1,
        'format': 'json',
      });
      final results = json['results'] as List?;
      if (results != null && results.isNotEmpty) {
        return GeoLocation.fromJson(results.first as Map<String, dynamic>);
      }
    }
    throw WeatherFailure(
      'Couldn\'t find "$name" on the map. Enter the weather manually.',
    );
  }

  Future<Weather> _hourly(GeoLocation location, DateTime dateTime) async {
    final today = _dateOnly(_now());
    final day = _dateOnly(dateTime);
    final daysAgo = today.difference(day).inDays;
    if (daysAgo < -_forecastFutureDays) {
      throw const WeatherFailure(
        'The forecast is available only for the next two weeks.',
      );
    }
    final date = _isoDate(day);
    final json = await _get(
      daysAgo > _forecastPastDays ? _archiveUrl : _forecastUrl,
      {
        'latitude': location.latitude,
        'longitude': location.longitude,
        'hourly':
            'temperature_2m,surface_pressure,wind_speed_10m,wind_direction_10m',
        'wind_speed_unit': 'ms',
        'timezone': 'auto',
        'start_date': date,
        'end_date': date,
      },
    );
    final weather = HourlyWeather.fromJson(
      json['hourly'] as Map<String, dynamic>,
    ).at(dateTime);
    if (weather == null) {
      throw const WeatherFailure('No weather data for this date yet.');
    }
    return weather;
  }

  Future<Map<String, dynamic>> _get(
    String url,
    Map<String, Object> query,
  ) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        url,
        queryParameters: query,
      );
      return response.data ?? const {};
    } on DioException catch (e) {
      throw switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => const WeatherFailure(
          'The weather service is not responding. Try again later.',
        ),
        DioExceptionType.connectionError => const WeatherFailure(
          'No internet connection. Enter the weather manually.',
        ),
        // Open-Meteo explains bad requests in {"error": true, "reason": …}.
        DioExceptionType.badResponse => WeatherFailure(
          'The weather service refused the request'
          '${_reason(e.response?.data)}.',
        ),
        _ => const WeatherFailure("Couldn't load the weather. Try again."),
      };
    }
  }

  static String _reason(Object? data) =>
      data is Map && data['reason'] is String ? ': ${data['reason']}' : '';

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
