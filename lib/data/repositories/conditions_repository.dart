import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/fishing_conditions.dart';
import '../models/trip_location.dart';
import '../remote/open_meteo_client.dart';

/// Forecast for the Home "Fishing conditions" card (LR6, task 9).
abstract interface class ConditionsRepository {
  /// Downloads the forecast for [at] and keeps a copy on the device.
  ///
  /// Throws [WeatherFailure].
  Future<FishingConditions> load(TripLocation at);

  /// The last forecast kept on the device, or `null` if there is none.
  /// Shown at the water, where there's usually no network.
  Future<FishingConditions?> cached();
}

/// [ConditionsRepository] on the Open-Meteo forecast API with a copy in a
/// JSON file on the device (`<app support dir>/conditions.json`, like the
/// species list).
///
/// The file keeps the raw API response with the place and the download
/// time, so the copy is parsed exactly like a fresh answer.
class CachedConditionsRepository implements ConditionsRepository {
  CachedConditionsRepository({
    OpenMeteoClient? client,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
  }) : _client = client ?? OpenMeteoClient(),
       _directory = directory ?? getApplicationSupportDirectory,
       _now = now ?? DateTime.now;

  final OpenMeteoClient _client;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  /// What one request asks for: weather now, hourly pressure from
  /// yesterday (for the trend) and three days of daily values.
  static Map<String, Object> query(TripLocation at) {
    final point = at.forWeather; // ~1 km is enough for weather.
    return {
      'latitude': point.latitude,
      'longitude': point.longitude,
      'current':
          'temperature_2m,surface_pressure,wind_speed_10m,'
          'wind_direction_10m,weather_code',
      'hourly': 'surface_pressure',
      'daily':
          'temperature_2m_max,temperature_2m_min,sunrise,sunset,'
          'weather_code,wind_speed_10m_max',
      'past_days': 1,
      'forecast_days': 3,
      'wind_speed_unit': 'ms',
      'timezone': 'auto',
    };
  }

  @override
  Future<FishingConditions> load(TripLocation at) async {
    final json = await _client.get(OpenMeteoClient.forecastUrl, query(at));
    final fetchedAt = _now();
    final FishingConditions conditions;
    try {
      conditions = FishingConditions.fromApi(
        json,
        location: at,
        fetchedAt: fetchedAt,
      );
    } on Object {
      throw const WeatherFailure('The weather service sent unexpected data.');
    }
    await _writeCopy({
      'fetchedAt': fetchedAt.toIso8601String(),
      'location': at.toJson(),
      'response': json,
    });
    return conditions;
  }

  @override
  Future<FishingConditions?> cached() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final json =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return FishingConditions.fromApi(
        json['response'] as Map<String, dynamic>,
        location: TripLocation.fromJson(
          json['location'] as Map<String, dynamic>,
        ),
        fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      );
    } on Object {
      return null; // Missing or damaged copy.
    }
  }

  Future<File> _file() async {
    final dir = await _directory();
    return File('${dir.path}${Platform.pathSeparator}conditions.json');
  }

  Future<void> _writeCopy(Map<String, dynamic> json) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(json), flush: true);
    } on FileSystemException {
      // The copy is only a fallback; the forecast itself was loaded.
    }
  }
}
