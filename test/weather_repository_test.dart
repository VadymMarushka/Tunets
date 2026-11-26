import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fishing_diary/data/models/weather_api.dart';
import 'package:fishing_diary/data/repositories/weather_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers Dio requests with canned JSON instead of the network.
class StubAdapter implements HttpClientAdapter {
  StubAdapter(this.respond);

  final Object? Function(RequestOptions request) respond;
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final body = respond(options);
    if (body is DioExceptionType) {
      throw DioException(requestOptions: options, type: body);
    }
    final (status, json) = body is (int, Object) ? body : (200, body);
    return ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The Open-Meteo weather repository (REST API via Dio, LR6 task 9).
void main() {
  final now = DateTime(2026, 11, 25, 12);

  final hourly = {
    'time': ['2026-11-20T06:00', '2026-11-20T07:00', '2026-11-20T08:00'],
    'temperature_2m': [3.4, 4.6, 6.1],
    'surface_pressure': [1001.2, 1000.6, 1000.1],
    'wind_speed_10m': [2.2, 3.7, 4.0],
    'wind_direction_10m': [200.0, 230.0, 260.0],
  };

  Map<String, Object> place(String name) => {
    'results': [
      {
        'name': name,
        'latitude': 51.49,
        'longitude': 23.85,
        'country': 'Ukraine',
        'admin1': 'Volyn Oblast',
      },
    ],
  };

  (OpenMeteoWeatherRepository, StubAdapter) build(
    Object? Function(RequestOptions) respond,
  ) {
    final adapter = StubAdapter(respond);
    final dio = Dio()..httpClientAdapter = adapter;
    return (OpenMeteoWeatherRepository(dio: dio, now: () => now), adapter);
  }

  test('finds the place, then takes the hour closest to the trip', () async {
    final (repo, adapter) = build(
      (r) => r.uri.host.startsWith('geocoding')
          ? place('Svitiaz')
          : {'hourly': hourly},
    );

    final report = await repo.weatherAt(
      'Svitiaz',
      DateTime(2026, 11, 20, 7, 20),
    );

    expect(report.place.label, 'Svitiaz, Volyn Oblast, Ukraine');
    final w = report.weather;
    expect(
      [w.temperatureC, w.pressureHpa, w.windSpeed, w.windDirection],
      [5, 1001, 4, 'SW'],
    );
    final forecast = adapter.requests.last;
    expect(forecast.host, 'api.open-meteo.com');
    expect(forecast.queryParameters['start_date'], '2026-11-20');
    expect(forecast.queryParameters['wind_speed_unit'], 'ms');
  });

  test('"Lake Svitiaz" is retried as "Svitiaz"', () async {
    final (repo, adapter) = build((r) {
      if (!r.uri.host.startsWith('geocoding')) return {'hourly': hourly};
      return r.uri.queryParameters['name'] == 'Svitiaz'
          ? place('Svitiaz')
          : <String, Object>{};
    });

    await repo.weatherAt('Lake Svitiaz', DateTime(2026, 11, 20, 7));

    final names = [
      for (final uri in adapter.requests)
        if (uri.host.startsWith('geocoding')) uri.queryParameters['name'],
    ];
    expect(names, ['Lake Svitiaz', 'Svitiaz']);
  });

  test('old dates go to the archive API', () async {
    final (repo, adapter) = build(
      (r) => r.uri.host.startsWith('geocoding')
          ? place('Svitiaz')
          : {
              'hourly': {
                ...hourly,
                'time': [
                  '2025-06-01T07:00',
                  '2025-06-01T08:00',
                  '2025-06-01T09:00',
                ],
              },
            },
    );
    await repo.weatherAt('Svitiaz', DateTime(2025, 6, 1, 8));
    expect(adapter.requests.last.host, 'archive-api.open-meteo.com');
  });

  test('unknown place, no network and far future are explained', () async {
    final (notFound, _) = build((r) => <String, Object>{});
    await expectLater(
      notFound.weatherAt('Qwerty', now),
      throwsA(
        isA<WeatherFailure>().having(
          (e) => e.message,
          'message',
          contains("Couldn't find"),
        ),
      ),
    );

    final (offline, _) = build((r) => DioExceptionType.connectionError);
    await expectLater(
      offline.weatherAt('Svitiaz', now),
      throwsA(
        isA<WeatherFailure>().having(
          (e) => e.message,
          'message',
          contains('No internet'),
        ),
      ),
    );

    final (future, _) = build((r) => place('Svitiaz'));
    await expectLater(
      future.weatherAt('Svitiaz', now.add(const Duration(days: 30))),
      throwsA(isA<WeatherFailure>()),
    );
  });

  test('a bad request shows the reason Open-Meteo gives', () async {
    final (repo, _) = build(
      (r) => r.uri.host.startsWith('geocoding')
          ? place('Svitiaz')
          : (400, {'error': true, 'reason': 'Invalid date'}),
    );
    await expectLater(
      repo.weatherAt('Svitiaz', now),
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
}
