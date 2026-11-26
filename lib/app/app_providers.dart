import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/services/analytics_service.dart';
import '../core/services/crash_reporter.dart';
import '../core/services/photo_cache.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/photo_storage_repository.dart';
import '../data/repositories/profile_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/species_repository.dart';
import '../data/repositories/trips_repository.dart';
import '../data/repositories/weather_repository.dart';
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
/// Open-Meteo), tests pass fakes.
class AppProviders extends StatelessWidget {
  const AppProviders({
    super.key,
    required this.auth,
    required this.trips,
    required this.profiles,
    required this.photos,
    required this.photoCache,
    required this.species,
    required this.weather,
    required this.settings,
    required this.analytics,
    required this.crashes,
    required this.child,
  });

  final AuthRepository auth;
  final TripsRepository trips;
  final ProfileRepository profiles;
  final PhotoStorageRepository photos;
  final PhotoCache photoCache;
  final SpeciesRepository species;
  final WeatherRepository weather;
  final SettingsRepository settings;
  final AnalyticsService analytics;
  final CrashReporter crashes;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: auth),
        RepositoryProvider<TripsRepository>.value(value: trips),
        RepositoryProvider<ProfileRepository>.value(value: profiles),
        RepositoryProvider<PhotoStorageRepository>.value(value: photos),
        RepositoryProvider<PhotoCache>.value(value: photoCache),
        RepositoryProvider<SpeciesRepository>.value(value: species),
        RepositoryProvider<WeatherRepository>.value(value: weather),
        RepositoryProvider<SettingsRepository>.value(value: settings),
        RepositoryProvider<AnalyticsService>.value(value: analytics),
        RepositoryProvider<CrashReporter>.value(value: crashes),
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
        ],
        child: _SessionSync(child: child),
      ),
    );
  }
}

/// Keeps the other blocs and services in step with the session: watches
/// the signed-in user's trips (clears them on sign out), loads the species
/// list and links crash reports to the user (uid only, no email).
class _SessionSync extends StatelessWidget {
  const _SessionSync({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous.user?.uid != current.user?.uid,
      listener: (context, state) {
        final uid = state.user?.uid;
        context.read<TripsBloc>().add(TripsUserChanged(uid));
        if (uid != null) {
          context.read<SpeciesBloc>().add(const SpeciesRequested());
        }
        context.read<CrashReporter>().setUser(uid);
      },
      child: child,
    );
  }
}
