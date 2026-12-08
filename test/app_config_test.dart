import 'package:fishing_diary/app/bloc/log_bloc_observer.dart';
import 'package:fishing_diary/app/bloc/theme_bloc.dart';
import 'package:fishing_diary/core/config/app_config.dart';
import 'package:fishing_diary/data/models/user_profile.dart';
import 'package:fishing_diary/data/repositories/settings_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// LR7: dev / prod environments.
void main() {
  group('AppConfig.resolve', () {
    test('no configuration at all → production', () {
      final config = AppConfig.resolve();
      expect(config.env, AppEnv.prod);
      expect(config.appName, 'Tunets');
      expect(config.enableLogging, isFalse);
      expect(config.enableAnalytics, isTrue);
      expect(config.showDiagnostics, isFalse);
    });

    test('env/dev.json values', () {
      final config = AppConfig.resolve(
        appEnv: 'dev',
        appName: 'Tunets Dev',
        enableLogging: 'true',
        enableAnalytics: 'false',
        showDiagnostics: 'true',
      );
      expect(config.isDev, isTrue);
      expect(config.showDiagnostics, isTrue);
      expect(config.appName, 'Tunets Dev');
      expect(config.enableLogging, isTrue);
      expect(config.enableAnalytics, isFalse);
    });

    test('Android flavor alone picks the environment and its defaults', () {
      final config = AppConfig.resolve(flavor: 'dev');
      expect(config.isDev, isTrue);
      expect(config.appName, 'Tunets Dev');
      expect(config.enableAnalytics, isFalse);
    });

    test('APP_ENV wins over the flavor', () {
      expect(AppConfig.resolve(appEnv: 'prod', flavor: 'dev').isDev, isFalse);
    });

    test('values are parsed leniently, unknown ones fall back', () {
      final config = AppConfig.resolve(
        appEnv: ' Development ',
        enableLogging: 'no',
        enableAnalytics: 'maybe',
      );
      expect(config.isDev, isTrue);
      expect(config.enableLogging, isFalse);
      expect(config.enableAnalytics, isFalse); // dev default
      expect(AppEnv.parse('staging'), AppEnv.prod);
    });

    test('a test run without --dart-define is production', () {
      expect(AppConfig.fromEnvironment().env, AppEnv.prod);
    });
  });

  group('DEV ribbon', () {
    setUp(initTestPrefs);

    Future<void> pumpApp(WidgetTester tester, AppConfig config) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(testApp(config: config));
      await tester.pumpAndSettle();
    }

    for (final fluent in [false, true]) {
      final platform = fluent ? 'Windows' : 'Android';

      testWidgets('$platform: shown in development', (tester) async {
        debugDefaultTargetPlatformOverride = fluent
            ? TargetPlatform.windows
            : TargetPlatform.android;
        await pumpApp(tester, AppConfig.dev);
        expect(find.byType(Banner), findsOneWidget);
        expect(tester.widget<Banner>(find.byType(Banner)).message, 'DEV');
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('$platform: not shown in production', (tester) async {
        debugDefaultTargetPlatformOverride = fluent
            ? TargetPlatform.windows
            : TargetPlatform.android;
        await pumpApp(tester, AppConfig.prod);
        expect(find.byType(Banner), findsNothing);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });

  group('Profile → Diagnostics (crash test buttons)', () {
    setUp(initTestPrefs);

    Future<void> openProfile(WidgetTester tester, AppConfig config) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        testApp(
          config: config,
          auth: FakeAuthRepository(
            signedIn: const UserProfile(
              uid: 'u1',
              name: 'Vadym',
              email: 'vadym@example.com',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sign out'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
    }

    testWidgets('not in production', (tester) async {
      await openProfile(tester, AppConfig.prod);
      expect(find.text('Crash the app'), findsNothing);
      expect(find.text('Send test error'), findsNothing);
    });

    testWidgets('in development', (tester) async {
      await openProfile(tester, AppConfig.dev);
      expect(find.text('Crash the app'), findsOneWidget);
      expect(find.text('Environment: Development'), findsOneWidget);
    });
  });

  test('LogBlocObserver prints events and state changes', () async {
    await initTestPrefs();
    final lines = <String>[];
    final previous = Bloc.observer;
    Bloc.observer = LogBlocObserver(lines.add);
    addTearDown(() => Bloc.observer = previous);

    final bloc = ThemeBloc(SettingsRepository(testPrefs));
    bloc.add(const ThemeModeChanged(ThemeMode.dark));
    await Future<void>.delayed(Duration.zero);
    await bloc.close();

    expect(lines.first, contains('ThemeBloc ← '));
    expect(lines.any((l) => l.startsWith('[bloc] ThemeBloc: ')), isTrue);
  });
}
