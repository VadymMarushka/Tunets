import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/analytics_service.dart';
import '../../../core/services/crash_reporter.dart';
import '../../../core/strings/app_strings.dart';
import '../../../data/models/trip.dart';
import '../../../data/models/trip_location.dart';
import '../../../data/repositories/weather_repository.dart';

/// "Fill weather" in the trip form (LR6, task 9): asks the weather
/// service ([WeatherRepository], REST API via Dio) for the weather at the
/// trip's place and time. The form only copies the result into its
/// fields; the user can change them before saving.
class WeatherBloc extends Bloc<WeatherEvent, WeatherState> {
  WeatherBloc({
    required this._weather,
    required this._analytics,
    required this._crashes,
  }) : super(const WeatherInitial()) {
    // A new request (other place / date) replaces the running one.
    on<WeatherRequested>(_onRequested, transformer: restartable());
  }

  final WeatherRepository _weather;
  final AnalyticsService _analytics;
  final CrashReporter _crashes;

  Future<void> _onRequested(
    WeatherRequested event,
    Emitter<WeatherState> emit,
  ) async {
    emit(const WeatherLoading());
    try {
      final weather = await _weather.weatherAt(event.location, event.dateTime);
      _analytics.logEvent(AnalyticsEvents.weatherFilled);
      emit(WeatherLoaded(weather));
    } on WeatherFailure catch (e) {
      emit(WeatherError(e.message));
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'load_weather');
      emit(const WeatherError(AppStrings.unexpectedError));
    }
  }
}

sealed class WeatherEvent {
  const WeatherEvent();
}

final class WeatherRequested extends WeatherEvent {
  const WeatherRequested({required this.location, required this.dateTime});

  final TripLocation location;
  final DateTime dateTime;
}

sealed class WeatherState {
  const WeatherState();
}

final class WeatherInitial extends WeatherState {
  const WeatherInitial();
}

final class WeatherLoading extends WeatherState {
  const WeatherLoading();
}

/// The form copies the values into its weather fields.
final class WeatherLoaded extends WeatherState {
  const WeatherLoaded(this.weather);

  final Weather weather;
}

final class WeatherError extends WeatherState {
  const WeatherError(this.message);

  final String message;
}
