import 'trip_location.dart';

/// How likely the fish are to bite, from the pressure trend and the wind.
enum BiteHint { good, fair, poor }

/// Why [BiteHint] came out as it did (shown next to it).
enum BiteReason {
  /// Pressure steady (|Δp| ≤ 2 hPa in 6 h) and light wind.
  stable,

  /// Pressure falls by more than 4 hPa in 6 h.
  pressureFalling,

  /// Wind 9 m/s or more.
  strongWind,

  /// Neither good nor poor: pressure changes or the wind is moderate.
  changing,
}

/// Rough sky state from the WMO weather code Open-Meteo returns.
enum SkyKind { clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, storm }

/// Weather now at the user's place (`current` of the forecast API).
class CurrentWeather {
  const CurrentWeather({
    required this.time,
    required this.temperatureC,
    required this.pressureHpa,
    required this.windSpeed,
    required this.windDirectionDeg,
    required this.weatherCode,
  });

  factory CurrentWeather.fromJson(Map<String, dynamic> json) => CurrentWeather(
    time: DateTime.parse(json['time'] as String),
    temperatureC: (json['temperature_2m'] as num).toDouble(),
    pressureHpa: (json['surface_pressure'] as num).toDouble(),
    windSpeed: (json['wind_speed_10m'] as num).toDouble(),
    windDirectionDeg: (json['wind_direction_10m'] as num).toDouble(),
    weatherCode: (json['weather_code'] as num).toInt(),
  );

  /// Local time of the place.
  final DateTime time;
  final double temperatureC;
  final double pressureHpa;

  /// m/s.
  final double windSpeed;
  final double windDirectionDeg;
  final int weatherCode;

  SkyKind get sky => skyOf(weatherCode);
}

/// One day of the forecast (`daily` of the forecast API).
class DailyForecast {
  const DailyForecast({
    required this.date,
    required this.maxC,
    required this.minC,
    required this.windMax,
    required this.weatherCode,
    required this.sunrise,
    required this.sunset,
  });

  final DateTime date;
  final double maxC;
  final double minC;

  /// Strongest wind of the day, m/s.
  final double windMax;
  final int weatherCode;
  final DateTime sunrise;
  final DateTime sunset;

  SkyKind get sky => skyOf(weatherCode);
}

/// How the pressure changes around the time of the forecast, in hPa
/// (from the hourly `surface_pressure`). `null` when the hours are missing.
class PressureTrend {
  const PressureTrend({this.last3h, this.next6h});

  /// Change over the last 3 hours (negative: falling).
  final double? last3h;

  /// Change expected over the next 6 hours.
  final double? next6h;
}

/// The Home "Fishing conditions" card: weather now and for the next days
/// where the user is, with what matters for fishing — the pressure and
/// its trend, the wind, sunrise and sunset, and a bite hint.
///
/// Built from one Open-Meteo forecast response; the same response is kept
/// on the device and parsed again when there is no network.
class FishingConditions {
  const FishingConditions({
    required this.location,
    required this.fetchedAt,
    required this.current,
    required this.daily,
    required this.pressureTrend,
  });

  /// The forecast API response with `current`, `hourly=surface_pressure`
  /// and `daily` (see `OpenMeteoConditionsRepository`).
  factory FishingConditions.fromApi(
    Map<String, dynamic> json, {
    required TripLocation location,
    required DateTime fetchedAt,
  }) {
    final current = CurrentWeather.fromJson(
      json['current'] as Map<String, dynamic>,
    );
    final hourly = json['hourly'] as Map<String, dynamic>;
    final daily = json['daily'] as Map<String, dynamic>;
    List<T> list<T>(
      Map<String, dynamic> from,
      String key,
      T Function(Object?) f,
    ) => [for (final v in from[key] as List) f(v)];
    double number(Object? v) => (v as num).toDouble();
    DateTime time(Object? v) => DateTime.parse(v as String);

    final days = list(daily, 'time', time);
    final maxC = list(daily, 'temperature_2m_max', number);
    final minC = list(daily, 'temperature_2m_min', number);
    final wind = list(daily, 'wind_speed_10m_max', number);
    final codes = list(daily, 'weather_code', (v) => (v as num).toInt());
    final sunrise = list(daily, 'sunrise', time);
    final sunset = list(daily, 'sunset', time);

    return FishingConditions(
      location: location,
      fetchedAt: fetchedAt,
      current: current,
      daily: [
        for (var i = 0; i < days.length; i++)
          DailyForecast(
            date: days[i],
            maxC: maxC[i],
            minC: minC[i],
            windMax: wind[i],
            weatherCode: codes[i],
            sunrise: sunrise[i],
            sunset: sunset[i],
          ),
      ],
      pressureTrend: pressureTrendOf(
        times: list(hourly, 'time', time),
        pressure: list(
          hourly,
          'surface_pressure',
          (v) => (v as num?)?.toDouble(),
        ),
        at: current.time,
      ),
    );
  }

  final TripLocation location;

  /// When the forecast was downloaded (device time).
  final DateTime fetchedAt;
  final CurrentWeather current;

  /// Yesterday, today and the next days (the request asks for one past
  /// day); [daysFrom] picks the ones to show.
  final List<DailyForecast> daily;
  final PressureTrend pressureTrend;

  /// Up to [count] days starting with [today] (a copy from yesterday
  /// starts with today, not with the day it was downloaded).
  List<DailyForecast> daysFrom(DateTime today, {int count = 3}) {
    final day = DateTime(today.year, today.month, today.day);
    return daily.where((d) => !d.date.isBefore(day)).take(count).toList();
  }

  /// Sunrise and sunset of [today] (or of the first day available).
  DailyForecast? dayOf(DateTime today) {
    final days = daysFrom(today, count: 1);
    return days.isEmpty ? null : days.first;
  }

  BiteHint get biteHint => biteHintFor(
    pressureChange6h: pressureTrend.next6h,
    windSpeed: current.windSpeed,
  ).$1;

  BiteReason get biteReason => biteHintFor(
    pressureChange6h: pressureTrend.next6h,
    windSpeed: current.windSpeed,
  ).$2;

  /// The bite hint: a simple rule of thumb anglers use, not a science.
  ///
  /// * **poor** — the wind is 9 m/s or stronger, or the pressure falls by
  ///   more than 4 hPa in the next 6 hours (fish usually stop feeding
  ///   before a front);
  /// * **good** — the pressure is steady (changes by 2 hPa or less in
  ///   6 hours) and the wind is under 6 m/s;
  /// * **fair** — everything else (pressure changing moderately or rising
  ///   fast, wind 6–9 m/s, or the trend unknown).
  static (BiteHint, BiteReason) biteHintFor({
    required double? pressureChange6h,
    required double windSpeed,
  }) {
    if (windSpeed >= 9) return (BiteHint.poor, BiteReason.strongWind);
    if (pressureChange6h != null && pressureChange6h < -4) {
      return (BiteHint.poor, BiteReason.pressureFalling);
    }
    if (windSpeed < 6 &&
        pressureChange6h != null &&
        pressureChange6h.abs() <= 2) {
      return (BiteHint.good, BiteReason.stable);
    }
    return (BiteHint.fair, BiteReason.changing);
  }

  /// Pressure change over the 3 hours before [at] and the 6 hours after
  /// it, from hourly values (the hour [at] falls in is "now").
  static PressureTrend pressureTrendOf({
    required List<DateTime> times,
    required List<double?> pressure,
    required DateTime at,
  }) {
    var now = -1;
    for (var i = 0; i < times.length; i++) {
      if (!times[i].isAfter(at)) now = i;
    }
    double? hour(int i) => i >= 0 && i < pressure.length ? pressure[i] : null;
    double? change(int from, int to) {
      final a = hour(from);
      final b = hour(to);
      return a == null || b == null ? null : b - a;
    }

    if (now < 0) return const PressureTrend();
    return PressureTrend(
      last3h: change(now - 3, now),
      next6h: change(now, now + 6),
    );
  }
}

/// WMO weather interpretation codes (Open-Meteo `weather_code`).
SkyKind skyOf(int code) => switch (code) {
  0 => SkyKind.clear,
  1 || 2 => SkyKind.partlyCloudy,
  3 => SkyKind.cloudy,
  45 || 48 => SkyKind.fog,
  >= 51 && <= 57 => SkyKind.drizzle,
  (>= 61 && <= 67) || (>= 80 && <= 82) => SkyKind.rain,
  (>= 71 && <= 77) || 85 || 86 => SkyKind.snow,
  >= 95 => SkyKind.storm,
  _ => SkyKind.cloudy,
};
