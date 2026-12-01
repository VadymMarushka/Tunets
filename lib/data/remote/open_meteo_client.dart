import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// The weather service couldn't answer (no network, timeout, bad request,
/// no data for that date).
class WeatherFailure implements Exception {
  const WeatherFailure(this.message, {this.isOffline = false});

  final String message;

  /// No connection: the device copy of the forecast is shown instead.
  final bool isOffline;

  @override
  String toString() => 'WeatherFailure: $message';
}

/// HTTP client of the free Open-Meteo REST API (no key needed), shared by
/// the trip weather ([OpenMeteoWeatherRepository]) and the Home "Fishing
/// conditions" card ([OpenMeteoConditionsRepository]).
///
/// One [Dio] instance with common options (timeouts, JSON) and an
/// interceptor that
/// * logs every request and response in debug builds;
/// * turns a [DioException] into a [WeatherFailure] with a message for the
///   user (stored as the exception's `error`), so the repositories only
///   deal with [WeatherFailure].
class OpenMeteoClient {
  OpenMeteoClient({Dio? dio}) : _dio = dio ?? Dio() {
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
          handler.next(error.copyWith(error: failureOf(error)));
        },
      ),
    );
  }

  static const forecastUrl = 'https://api.open-meteo.com/v1/forecast';
  static const archiveUrl = 'https://archive-api.open-meteo.com/v1/archive';

  final Dio _dio;

  /// `GET url?query` → the JSON object of the response.
  ///
  /// Throws [WeatherFailure].
  Future<Map<String, dynamic>> get(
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
      throw e.error is WeatherFailure ? e.error! : failureOf(e);
    }
  }

  /// The message the user sees for a failed request.
  @visibleForTesting
  static WeatherFailure failureOf(DioException e) => switch (e.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => const WeatherFailure(
      'The weather service is not responding. Try again later.',
    ),
    DioExceptionType.connectionError => const WeatherFailure(
      'No internet connection.',
      isOffline: true,
    ),
    // Open-Meteo explains bad requests in {"error": true, "reason": …}.
    DioExceptionType.badResponse => WeatherFailure(
      'The weather service refused the request'
      '${_reason(e.response?.data)}.',
    ),
    _ => const WeatherFailure("Couldn't load the weather. Try again."),
  };

  static String _reason(Object? data) =>
      data is Map && data['reason'] is String ? ': ${data['reason']}' : '';
}
