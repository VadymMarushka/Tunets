/// Open-Meteo forecast responses for tests, shaped like the real ones
/// (`current`, `hourly=surface_pressure`, `daily`, `past_days=1`,
/// `forecast_days=3`), built around [now].
library;

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}'
    'T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _date(DateTime d) => _iso(d).substring(0, 10);

/// [pressureAt] gives the hourly pressure by hours from now (negative:
/// the past); steady 1012 hPa by default.
Map<String, dynamic> conditionsJson(
  DateTime now, {
  double windSpeed = 3.2,
  double windDirection = 225,
  double Function(int hoursFromNow)? pressureAt,
  int weatherCode = 2,
}) {
  final pressure = pressureAt ?? (_) => 1012.0;
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final hour = DateTime(now.year, now.month, now.day, now.hour);
  final hours = [
    for (var i = 0; i < 96; i++)
      DateTime(yesterday.year, yesterday.month, yesterday.day, i),
  ];
  final days = [
    for (var i = 0; i < 4; i++)
      DateTime(yesterday.year, yesterday.month, yesterday.day + i),
  ];
  return {
    'latitude': 49.84,
    'longitude': 24.03,
    'timezone': 'Europe/Kyiv',
    'current': {
      'time': _iso(DateTime(now.year, now.month, now.day, now.hour, 15)),
      'temperature_2m': 13.6,
      'surface_pressure': pressure(0),
      'wind_speed_10m': windSpeed,
      'wind_direction_10m': windDirection,
      'weather_code': weatherCode,
    },
    'hourly': {
      'time': [for (final h in hours) _iso(h)],
      'surface_pressure': [
        for (final h in hours) pressure(h.difference(hour).inHours),
      ],
    },
    'daily': {
      'time': [for (final d in days) _date(d)],
      'temperature_2m_max': [9.0, 14.4, 12.1, 8.6],
      'temperature_2m_min': [1.0, 4.2, 3.9, 0.4],
      'sunrise': [
        for (final d in days) _iso(DateTime(d.year, d.month, d.day, 7, 41)),
      ],
      'sunset': [
        for (final d in days) _iso(DateTime(d.year, d.month, d.day, 16, 12)),
      ],
      'weather_code': [3, 2, 61, 0],
      'wind_speed_10m_max': [5.0, 6.3, 9.4, 4.1],
    },
  };
}
