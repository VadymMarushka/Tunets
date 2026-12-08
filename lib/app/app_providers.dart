import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/config/app_config.dart';
import '../core/services/analytics_service.dart';
import '../core/services/crash_reporter.dart';
import '../core/services/photo_cache.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/conditions_repository.dart';
import '../data/repositories/location_repository.dart';
import '../data/repositories/offline_photo_storage.dart';
import '../data/repositories/photo_storage_repository.dart';
import '../data/repositories/profile_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/species_repository.dart';
import '../data/repositories/trips_repository.dart';
import '../data/repositories/weather_repository.dart';
import '../features/home/bloc/conditions_bloc.dart';
import '../features/photos/bloc/photo_sync_bloc.dart';
import '../features/trips/bloc/species_bloc.dart';
import '../features/trips/bloc/trips_bloc.dart';
import 'bloc/auth_bloc.dart';
import 'bloc/theme_bloc.dart';

/// Dependency injection for the whole app.
///
/// * `RepositoryProvider`s give every widget and bloc the data sources and
///   services: `context.read<AuthRepository>()`.
/// * `BlocProvider`s create the app-wide blocs. They sit **above**
///   `MaterialApp` / `FluentApp`, because the trip form and dialogs open on
///   the root navigator, next to (not under) the home page, and still need
///   them.
///
/// `main.dart` passes the real implementations (Firebase, Supabase,
/// Open-Meteo, geolocator),
/// and tests pass fakes.
class AppProviders extends StatelessWidget {
  const AppProviders({
    super.key,
    required this.auth,
    required this.trips,
    required this.profiles,
    required this.photos,
    required this.photoQueue,
    required this.photoCache,
    required this.species,
    required this.location,
    required this.weather,
    required this.conditions,
    required this.settings,
    required this.analytics,
    required this.crashes,
    this.config = AppConfig.prod,
    required this.child,
  });

  final AuthRepository auth;
  final TripsRepository trips;
  final ProfileRepository profiles;
  final PhotoStorageRepository photos;

  /// Photos taken offline, uploaded by [PhotoSyncBloc].
  final PendingPhotoQueue photoQueue;
  final PhotoCache photoCache;
  final SpeciesRepository species;

  /// Device location (new trips, the Home conditions card).
  final LocationRepository location;

  /// Open-Meteo: weather of a trip, conditions for the Home card.
  final WeatherRepository weather;
  final ConditionsRepository conditions;
  final SettingsRepository settings;
  final AnalyticsService analytics;
  final CrashReporter crashes;

  /// Development or production (LR7). Tests run as production unless they
  /// pass another one.
  final AppConfig config;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<TripsRepository>.value(value: trips),
        RepositoryProvider<ProfileRepository>.value(value: profiles),
        RepositoryProvider<PhotoStorageRepository>.value(value: photos),
        RepositoryProvider<PendingPhotoQueue>.value(value: photoQueue),
        RepositoryProvider<PhotoCache>.value(value: photoCache),
        RepositoryProvider<SpeciesRepository>.value(value: species),
        RepositoryProvider<LocationRepository>.value(value: location),
        RepositoryProvider<WeatherRepository>.value(value: weather),
        RepositoryProvider<ConditionsRepository>.value(value: conditions),
        RepositoryProvider<SettingsRepository>.value(value: settings),
        RepositoryProvider<AnalyticsService>.value(value: analytics),
        RepositoryProvider<CrashReporter>.value(value: crashes),
        RepositoryProvider<AppConfig>.value(value: config),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (context) => AuthBloc(
              auth: context.read<AuthRepository>(),
              analytics: context.read<AnalyticsService>(),
            )..add(const AuthSubscriptionRequested()),
          ),
          BlocProvider(
            create: (context) => ThemeBloc(context.read<SettingsRepository>()),
          ),
          BlocProvider(
            create: (context) => TripsBloc(
              trips: context.read(),
              photos: context.read(),
              photoCache: context.read(),
              crashes: context.read(),
            ),
          ),
          BlocProvider(
            create: (context) => SpeciesBloc(context.read<SpeciesRepository>()),
          ),
          BlocProvider(
            create: (context) => PhotoSyncBloc(
              queue: context.read(),
              storage: context.read(),
              trips: context.read(),
              profiles: context.read(),
              auth: context.read(),
              cache: context.read(),
              crashes: context.read(),
            ),
          ),
          BlocProvider(
            create: (context) => ConditionsBloc(
              location: context.read(),
              conditions: context.read(),
              analytics: context.read(),
              crashes: context.read(),
            ),
          ),
        ],
        child: _SessionSync(child: child),
      ),
    );
  }
}

/// Keeps the other blocs and services in step with the session: watches
/// the signed-in user's trips (clears them on sign out), loads the species
/// list, uploads photos taken offline and refreshes the Home forecast when
/// the network is back, and links crash reports to the user (uid only, no
/// email).
class _SessionSync extends StatelessWidget {
  const _SessionSync({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (previous, current) =>
              previous.user?.uid != current.user?.uid,
          listener: (context, state) {
            final uid = state.user?.uid;
            context.read<TripsBloc>().add(TripsUserChanged(uid));
            context.read<PhotoSyncBloc>().add(PhotoSyncUserChanged(uid));
            if (uid != null) {
              context.read<SpeciesBloc>().add(const SpeciesRequested());
            }
            context.read<CrashReporter>().setUser(uid);
          },
        ),
        // Firestore reaches the server again: the network is back, so
        // upload the photos taken offline and refresh the species list.
        BlocListener<TripsBloc, TripsState>(
          listenWhen: (previous, current) =>
              previous.isOffline &&
              !current.isOffline &&
              current.status == TripsStatus.success,
          listener: (context, state) {
            context.read<PhotoSyncBloc>().add(const PhotoSyncRequested());
            context.read<SpeciesBloc>().add(const SpeciesRequested());
            // The Home forecast couldn't be downloaded for lack of
            // network: try again now. (Not after a location problem —
            // that would ask for the permission out of the blue.)
            final conditions = context.read<ConditionsBloc>();
            if (conditions.state.failure is WeatherFailure) {
              conditions.add(const ConditionsRequested());
            }
          },
        ),
      ],
      child: child,
    );
  }
}
