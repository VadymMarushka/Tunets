import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fishing_diary/data/models/fishing_conditions.dart';
import 'package:fishing_diary/data/models/trip_location.dart';
import 'package:fishing_diary/data/remote/open_meteo_client.dart';
import 'package:fishing_diary/data/repositories/conditions_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'open_meteo_samples.dart';
import 'stub_adapter.dart';

/// Home "Fishing conditions": parsing the Open-Meteo forecast, the
/// pressure trend, the bite hint rule and the copy kept on the device.
void main() {
  final now = DateTime(2026, 12, 1, 14, 20);
  const here = TripLocation(latitude: 49.8397, longitude: 24.0297);

  FishingConditions parse(Map<String, dynamic> json) =>
      FishingConditions.fromApi(json, location: here, fetchedAt: now);

  group('parsing', () {
    test('current weather, days from today, sunrise and sunset', () {
      final c = parse(conditionsJson(now));
      expect(c.current.temperatureC, 13.6);
      expect(c.current.pressureHpa, 1012);
      expect(c.current.sky, SkyKind.partlyCloudy);
      // The response starts yesterday (past_days=1); the card starts today.
      expect(c.daily, hasLength(4));
      final days = c.daysFrom(now);
      expect(days.map((d) => d.date.day), [1, 2, 3]);
      expect(days.map((d) => d.maxC), [14.4, 12.1, 8.6]);
      expect(days.map((d) => d.sky), [
        SkyKind.partlyCloudy,
        SkyKind.rain,
        SkyKind.clear,
      ]);
      final today = c.dayOf(now)!;
      expect([today.sunrise.hour, today.sunrise.minute], [7, 41]);
      expect([today.sunset.hour, today.sunset.minute], [16, 12]);
    });

    test('a copy from yesterday starts with today', () {
      final c = parse(conditionsJson(now));
      final tomorrow = DateTime(2026, 12, 2, 9);
      expect(c.daysFrom(tomorrow).map((d) => d.date.day), [2, 3]);
    });

    test('pressure trend: last 3 h and next 6 h around now', () {
      // Falls 1 hPa an hour.
      final c = parse(conditionsJson(now, pressureAt: (h) => 1012.0 - h));
      expect(c.pressureTrend.last3h, -3);
      expect(c.pressureTrend.next6h, -6);
    });

    test('pressure trend is unknown where hours are missing', () {
      final trend = FishingConditions.pressureTrendOf(
        times: [DateTime(2026, 12, 1, 13), DateTime(2026, 12, 1, 14)],
        pressure: [1010, 1011],
        at: DateTime(2026, 12, 1, 14, 20),
      );
      expect(trend.last3h, isNull);
      expect(trend.next6h, isNull);
    });

    test('WMO weather codes', () {
      expect([0, 2, 3, 45, 53, 63, 81, 73, 95, 99].map(skyOf), [
        SkyKind.clear,
        SkyKind.partlyCloudy,
        SkyKind.cloudy,
        SkyKind.fog,
        SkyKind.drizzle,
        SkyKind.rain,
        SkyKind.rain,
        SkyKind.snow,
        SkyKind.storm,
        SkyKind.storm,
      ]);
    });
  });

  group('bite hint', () {
    (BiteHint, BiteReason) hint(double? dp, double wind) =>
        FishingConditions.biteHintFor(pressureChange6h: dp, windSpeed: wind);

    test('good: steady pressure (|Δp| ≤ 2 hPa / 6 h) and wind < 6 m/s', () {
      expect(hint(0, 3), (BiteHint.good, BiteReason.stable));
      expect(hint(2, 5.9), (BiteHint.good, BiteReason.stable));
      expect(hint(-2, 0), (BiteHint.good, BiteReason.stable));
    });

    test('poor: pressure falls > 4 hPa / 6 h, or wind ≥ 9 m/s', () {
      expect(hint(-4.1, 2), (BiteHint.poor, BiteReason.pressureFalling));
      expect(hint(0, 9), (BiteHint.poor, BiteReason.strongWind));
      expect(hint(-8, 12), (BiteHint.poor, BiteReason.strongWind));
    });

    test('fair: everything in between, or the trend unknown', () {
      expect(hint(-4, 3), (BiteHint.fair, BiteReason.changing));
      expect(hint(2.1, 3), (BiteHint.fair, BiteReason.changing));
      expect(hint(5, 3), (BiteHint.fair, BiteReason.changing));
      expect(hint(0, 6), (BiteHint.fair, BiteReason.changing));
      expect(hint(null, 3), (BiteHint.fair, BiteReason.changing));
    });

    test('from a forecast', () {
      final falling = parse(conditionsJson(now, pressureAt: (h) => 1012.0 - h));
      expect(falling.biteHint, BiteHint.poor);
      expect(falling.biteReason, BiteReason.pressureFalling);
      expect(parse(conditionsJson(now)).biteHint, BiteHint.good);
    });
  });

  group('CachedConditionsRepository', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tunets_conditions_');
    });
    tearDown(() => dir.delete(recursive: true));

    (CachedConditionsRepository, StubAdapter) build(
      Object? Function(RequestOptions) respond,
    ) {
      final adapter = StubAdapter(respond);
      return (
        CachedConditionsRepository(
          client: OpenMeteoClient(dio: Dio()..httpClientAdapter = adapter),
          directory: () async => dir,
          now: () => now,
        ),
        adapter,
      );
    }

    test('asks for current, hourly pressure and 3 days at ~1 km', () async {
      final (repo, adapter) = build((r) => conditionsJson(now));
      await repo.load(here);
      final query = adapter.requests.single.queryParameters;
      expect(adapter.requests.single.host, 'api.open-meteo.com');
      expect(query['latitude'], '49.84');
      expect(query['longitude'], '24.03');
      expect(query['hourly'], 'surface_pressure');
      expect(query['current'], contains('surface_pressure'));
      expect(query['daily'], contains('sunrise'));
      expect(query['past_days'], '1');
      expect(query['forecast_days'], '3');
    });

    test('online: the forecast is kept on the device', () async {
      final (repo, _) = build((r) => conditionsJson(now));
      expect(await repo.cached(), isNull);
      final loaded = await repo.load(here);
      final copy = await repo.cached();
      expect(copy, isNotNull);
      expect(copy!.fetchedAt, loaded.fetchedAt);
      expect(copy.location, here);
      expect(copy.current.pressureHpa, loaded.current.pressureHpa);
      expect(copy.daysFrom(now), hasLength(3));
    });

    test('offline: load fails, the copy stays', () async {
      var online = true;
      final (repo, _) = build(
        (r) => online ? conditionsJson(now) : DioExceptionType.connectionError,
      );
      await repo.load(here);
      online = false;
      await expectLater(
        repo.load(here),
        throwsA(
          isA<WeatherFailure>().having((e) => e.isOffline, 'offline', isTrue),
        ),
      );
      expect(await repo.cached(), isNotNull);
    });

    test('unexpected data is a failure, not a crash', () async {
      final (repo, _) = build((r) => {'current': <String, Object>{}});
      await expectLater(repo.load(here), throwsA(isA<WeatherFailure>()));
      expect(await repo.cached(), isNull);
    });

    test('a damaged copy is ignored', () async {
      await File('${dir.path}/conditions.json').writeAsString('{oops');
      final (repo, _) = build((r) => conditionsJson(now));
      expect(await repo.cached(), isNull);
    });
  });
}
