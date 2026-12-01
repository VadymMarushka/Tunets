import 'package:dio/dio.dart';
import 'package:fishing_diary/data/models/trip_location.dart';
import 'package:fishing_diary/data/models/weather_api.dart';
import 'package:fishing_diary/data/remote/open_meteo_client.dart';
import 'package:fishing_diary/data/repositories/weather_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stub_adapter.dart';

/// The Open-Meteo trip weather (REST API via Dio, LR6 task 9): the weather
/// at the trip's coordinates and time.
void main() {
  final now = DateTime(2026, 11, 25, 12);
  const pond = TripLocation(latitude: 51.4937, longitude: 23.8512);

  final hourly = {
    'time': ['2026-11-20T06:00', '2026-11-20T07:00', '2026-11-20T08:00'],
    'temperature_2m': [3.4, 4.6, 6.1],
    'surface_pressure': [1001.2, 1000.6, 1000.1],
    'wind_speed_10m': [2.2, 3.7, 4.0],
    'wind_direction_10m': [200.0, 230.0, 260.0],
  };

  (OpenMeteoWeatherRepository, StubAdapter) build(
    Object? Function(RequestOptions) respond,
  ) {
    final adapter = StubAdapter(respond);
    final dio = Dio()..httpClientAdapter = adapter;
    return (
      OpenMeteoWeatherRepository(
        client: OpenMeteoClient(dio: dio),
        now: () => now,
      ),
      adapter,
    );
  }

  test('takes the hour closest to the trip at the trip coordinates', () async {
    final (repo, adapter) = build((r) => {'hourly': hourly});

    final w = await repo.weatherAt(pond, DateTime(2026, 11, 20, 7, 20));

    expect(
      [w.temperatureC, w.pressureHpa, w.windSpeed, w.windDirection],
      [5, 1001, 4, 'SW'],
    );
    final request = adapter.requests.single;
    expect(request.host, 'api.open-meteo.com');
    expect(request.queryParameters['start_date'], '2026-11-20');
    expect(request.queryParameters['end_date'], '2026-11-20');
    expect(request.queryParameters['wind_speed_unit'], 'ms');
    expect(request.queryParameters['timezone'], 'auto');
  });

  test(
    'coordinates are rounded to ~1 km before they leave the device',
    () async {
      final (repo, adapter) = build((r) => {'hourly': hourly});
      await repo.weatherAt(pond, DateTime(2026, 11, 20, 7));
      final query = adapter.requests.single.queryParameters;
      expect(query['latitude'], '51.49');
      expect(query['longitude'], '23.85');
    },
  );

  test('old dates go to the archive API', () async {
    final (repo, adapter) = build(
      (r) => {
        'hourly': {
          ...hourly,
          'time': ['2025-06-01T07:00', '2025-06-01T08:00', '2025-06-01T09:00'],
        },
      },
    );
    await repo.weatherAt(pond, DateTime(2025, 6, 1, 8));
    expect(adapter.requests.last.host, 'archive-api.open-meteo.com');
  });

  test('no network, no data and the far future are explained', () async {
    final (offline, _) = build((r) => DioExceptionType.connectionError);
    await expectLater(
      offline.weatherAt(pond, now),
      throwsA(
        isA<WeatherFailure>()
            .having((e) => e.message, 'message', contains('No internet'))
            .having((e) => e.isOffline, 'isOffline', isTrue),
      ),
    );

    final (slow, _) = build((r) => DioExceptionType.receiveTimeout);
    await expectLater(
      slow.weatherAt(pond, now),
      throwsA(
        isA<WeatherFailure>().having(
          (e) => e.message,
          'message',
          contains('not responding'),
        ),
      ),
    );

    final (empty, _) = build(
      (r) => {
        'hourly': {
          ...hourly,
          'temperature_2m': [null, null, null],
        },
      },
    );
    await expectLater(
      empty.weatherAt(pond, DateTime(2026, 11, 20, 7)),
      throwsA(
        isA<WeatherFailure>().having(
          (e) => e.message,
          'message',
          contains('No weather data'),
        ),
      ),
    );

    final (future, adapter) = build((r) => {'hourly': hourly});
    await expectLater(
      future.weatherAt(pond, now.add(const Duration(days: 30))),
      throwsA(isA<WeatherFailure>()),
    );
    expect(adapter.requests, isEmpty);
  });

  test('a bad request shows the reason Open-Meteo gives', () async {
    final (repo, _) = build(
      (r) => (400, {'error': true, 'reason': 'Invalid date'}),
    );
    await expectLater(
      repo.weatherAt(pond, now),
      throwsA(
        isA<WeatherFailure>().having(
          (e) => e.message,
          'message',
          contains('Invalid date'),
        ),
      ),
    );
  });

  test('compass points', () {
    expect(
      [0.0, 44.0, 46.0, 180.0, 300.0, 350.0].map(HourlyWeather.compassPoint),
      ['N', 'NE', 'NE', 'S', 'NW', 'N'],
    );
  });

  test('trip location: stored to ~10 m, map link', () {
    final at = TripLocation.fromDevice(49.839712345, 24.029687);
    expect(at.label, '49.8397, 24.0297');
    expect(
      at.forWeather,
      const TripLocation(latitude: 49.84, longitude: 24.03),
    );
    expect(
      at.mapUrl.toString(),
      'https://www.openstreetmap.org/?mlat=49.8397&mlon=24.0297'
      '#map=15/49.8397/24.0297',
    );
    expect(TripLocation.fromJson(at.toJson()), at);
  });
}
