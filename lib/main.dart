import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app_providers.dart';
import 'app/tunets_app.dart';
import 'core/platform/platform_style.dart';
import 'core/services/analytics_service.dart';
import 'core/services/crash_reporter.dart';
import 'core/services/photo_cache.dart';
import 'data/remote/open_meteo_client.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/conditions_repository.dart';
import 'data/repositories/location_repository.dart';
import 'data/repositories/offline_photo_storage.dart';
import 'data/repositories/photo_storage_repository.dart';
import 'data/repositories/profile_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/species_repository.dart';
import 'data/repositories/trips_repository.dart';
import 'data/repositories/weather_repository.dart';
import 'firebase_options.dart';

/// Keys passed at build time:
/// `flutter run --dart-define-from-file=env.json` (see env.example.json).
const _sentryDsn = String.fromEnvironment('SENTRY_DSN');
const _aptabaseAppKey = String.fromEnvironment('APTABASE_APP_KEY');

/// Supabase project (photo storage). The anon key is public by design:
/// what it may do is limited by the bucket's Storage Policies.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase (Auth and Firestore on both platforms; Analytics and
  // Crashlytics on Android).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Cloud Firestore keeps a copy of the user's data on the device: the
  // lists open without network, and changes made offline are queued and
  // sent when the connection is back. Must be set before the first query.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  final AnalyticsService analytics;
  final CrashReporter crashes;
  if (PlatformStyle.isFluent) {
    // Windows: Firebase Analytics and Crashlytics are not available there.
    analytics =
        await AptabaseAnalyticsService.init(_aptabaseAppKey) ??
        const NoopAnalyticsService();
    crashes =
        await SentryReporter.init(_sentryDsn) ?? const NoopCrashReporter();
  } else {
    analytics = FirebaseAnalyticsService();
    crashes = CrashlyticsReporter();
  }

  // Errors caught by the Flutter framework (build, layout, callbacks).
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    crashes.recordFlutterError(details);
  };
  // Uncaught asynchronous errors outside the framework.
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) debugPrint('Uncaught error: $error\n$stack');
    crashes.recordError(error, stack, fatal: true);
    return true;
  };

  if (PlatformStyle.isFluent) {
    // Windows: hide the system title bar; the app draws its own
    // (WindowFrame, as in the LR2 mockup). The window keeps its borders,
    // so it can still be resized.
    await windowManager.ensureInitialized();
    await windowManager.setTitleBarStyle(
      TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.setMinimumSize(const Size(480, 560));
  }

  // Read the saved settings before the first frame, so the chosen theme
  // is there from the start (no flash of the system theme).
  final prefs = await SharedPreferences.getInstance();

  // A change the server rejected after the device applied it (Firestore
  // then rolls it back in the lists itself): only reported.
  void onSyncError(Object error, StackTrace stack) =>
      crashes.recordError(error, stack, reason: 'firestore_sync');

  // Photos: Supabase Storage online; a queue on the device offline.
  final photos = OfflineFirstPhotoStorage(
    SupabasePhotoStorageRepository(
      url: _supabaseUrl,
      anonKey: _supabaseAnonKey,
    ),
  );

  // Open-Meteo REST API (weather), one Dio client for both repositories.
  final openMeteo = OpenMeteoClient();

  runApp(
    AppProviders(
      auth: FirebaseAuthRepository(),
      trips: FirestoreTripsRepository(onSyncError: onSyncError),
      profiles: FirestoreProfileRepository(onSyncError: onSyncError),
      photos: photos,
      photoQueue: photos,
      photoCache: PhotoCache(),
      species: CachedSpeciesRepository(),
      location: GeolocatorLocationRepository(),
      weather: OpenMeteoWeatherRepository(client: openMeteo),
      conditions: CachedConditionsRepository(client: openMeteo),
      settings: SettingsRepository(prefs),
      analytics: analytics,
      crashes: crashes,
      child: TunetsApp(windowFrame: PlatformStyle.isFluent),
    ),
  );
}
