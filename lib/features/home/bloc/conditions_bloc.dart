import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/analytics_service.dart';
import '../../../core/services/crash_reporter.dart';
import '../../../data/models/fishing_conditions.dart';
import '../../../data/repositories/conditions_repository.dart';
import '../../../data/repositories/location_repository.dart';
import '../../../data/remote/open_meteo_client.dart';

/// The Home "Fishing conditions" card (LR6, task 9): the device location
/// ([LocationRepository]) → the Open-Meteo forecast for it
/// ([ConditionsRepository], REST API via Dio).
///
/// Offline first: when the location or the forecast can't be had, the
/// last forecast kept on the device is shown, marked stale. A forecast
/// younger than [maxAge] isn't downloaded again unless the user asks.
///
/// Asked by the card when Home opens, by the refresh button (`force`) and
/// when the network comes back (`_SessionSync`).
class ConditionsBloc extends Bloc<ConditionsEvent, ConditionsState> {
  ConditionsBloc({
    required this._location,
    required this._conditions,
    required this._analytics,
    required this._crashes,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(const ConditionsState()) {
    // One request at a time; taps while it runs are ignored.
    on<ConditionsRequested>(_onRequested, transformer: droppable());
  }

  static const maxAge = Duration(hours: 1);

  final LocationRepository _location;
  final ConditionsRepository _conditions;
  final AnalyticsService _analytics;
  final CrashReporter _crashes;
  final DateTime Function() _now;

  Future<void> _onRequested(
    ConditionsRequested event,
    Emitter<ConditionsState> emit,
  ) async {
    final kept = state.conditions ?? await _conditions.cached();
    final fresh = kept != null && _now().difference(kept.fetchedAt) < maxAge;
    if (!event.force && fresh && !state.isStale) {
      emit(ConditionsState(status: ConditionsStatus.ready, conditions: kept));
      return;
    }

    emit(
      ConditionsState(
        status: ConditionsStatus.loading,
        conditions: kept,
        isStale: state.isStale,
      ),
    );
    try {
      final at = await _location.currentLocation();
      final conditions = await _conditions.load(at);
      _analytics.logEvent(AnalyticsEvents.conditionsLoaded);
      emit(
        ConditionsState(status: ConditionsStatus.ready, conditions: conditions),
      );
    } on LocationFailure catch (e) {
      emit(_fallback(kept, e));
    } on WeatherFailure catch (e) {
      emit(_fallback(kept, e));
    } catch (e, stack) {
      _crashes.recordError(e, stack, reason: 'load_conditions');
      emit(
        _fallback(
          kept,
          const WeatherFailure("Couldn't load the weather. Try again."),
        ),
      );
    }
  }

  /// The copy on the device (stale) if there is one, otherwise the error.
  static ConditionsState _fallback(
    FishingConditions? kept,
    Exception failure,
  ) => kept != null
      ? ConditionsState(
          status: ConditionsStatus.ready,
          conditions: kept,
          isStale: true,
          failure: failure,
        )
      : ConditionsState(status: ConditionsStatus.failure, failure: failure);
}

sealed class ConditionsEvent {
  const ConditionsEvent();
}

/// Load the conditions; [force] downloads even a fresh forecast again.
final class ConditionsRequested extends ConditionsEvent {
  const ConditionsRequested({this.force = false});

  final bool force;
}

enum ConditionsStatus { initial, loading, ready, failure }

final class ConditionsState {
  const ConditionsState({
    this.status = ConditionsStatus.initial,
    this.conditions,
    this.isStale = false,
    this.failure,
  });

  final ConditionsStatus status;
  final FishingConditions? conditions;

  /// [conditions] is the device copy: the last update failed.
  final bool isStale;

  /// Why the last update failed: a [LocationFailure] or a
  /// [WeatherFailure].
  final Exception? failure;

  bool get isLoading => status == ConditionsStatus.loading;
}
