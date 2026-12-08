// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:fluent_ui/fluent_ui.dart' as fl;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/config/app_config.dart';
import '../core/platform/platform_style.dart';
import '../core/theme/fluent_theme.dart';
import '../core/theme/material_theme.dart';
import 'auth_gate.dart';
import 'bloc/theme_bloc.dart';
import 'window_frame.dart';

/// Root widget. One code base, two design languages:
/// [MaterialApp] (Material 3) on Android, [fl.FluentApp] on Windows.
/// The theme mode (system / light / dark) comes from [ThemeBloc].
class TunetsApp extends StatelessWidget {
  const TunetsApp({super.key, this.windowFrame = false});

  /// Windows: draw the app's own title bar ([WindowFrame]). Set by
  /// `main.dart`, which hides the system one; off in widget tests (no real
  /// window there).
  final bool windowFrame;

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select((ThemeBloc bloc) => bloc.state.mode);
    final config = context.read<AppConfig>();

    // ----- Windows (Fluent); the Android (Material 3) version follows -----
    if (PlatformStyle.isFluent) {
      return fl.FluentApp(
        title: config.appName,
        debugShowCheckedModeBanner: false,
        theme: buildFluentTheme(Brightness.light),
        darkTheme: buildFluentTheme(Brightness.dark),
        // fluent_ui has its own ThemeMode enum with the same values.
        themeMode: fl.ThemeMode.values.byName(themeMode.name),
        // Material localizations let Material-only helpers (e.g. tooltips
        // inside shared widgets) work under FluentApp as well.
        localizationsDelegates: const [
          DefaultMaterialLocalizations.delegate,
          fl.FluentLocalizations.delegate,
        ],
        // The interface is English only (LR2); without this FluentApp
        // advertises every Fluent locale, e.g. uk, which the Material
        // delegate can't serve (a framework error on Ukrainian Windows).
        supportedLocales: const [Locale('en')],
        // Title bar above every page and dialog (mockup).
        builder: (context, child) => EnvBanner(
          config: config,
          // Bottom-left: the top-right corner holds the window buttons.
          location: BannerLocation.bottomStart,
          child: windowFrame ? WindowFrame(child: child!) : child!,
        ),
        navigatorObservers: [if (windowFrame) WindowTitleBar.modalObserver],
        home: const AuthGate(),
      );
    }
    return MaterialApp(
      title: config.appName,
      debugShowCheckedModeBanner: false,
      theme: buildMaterialTheme(Brightness.light),
      darkTheme: buildMaterialTheme(Brightness.dark),
      themeMode: themeMode,
      builder: (context, child) => EnvBanner(
        config: config,
        location: BannerLocation.topEnd,
        child: child!,
      ),
      home: const AuthGate(),
    );
  }
}

/// Development builds (LR7): an orange "DEV" ribbon in a corner of every
/// screen, so a dev build is never mistaken for the real app. Production:
/// just [child]. Paint only: taps go through to what's under it.
class EnvBanner extends StatelessWidget {
  const EnvBanner({
    super.key,
    required this.config,
    required this.location,
    required this.child,
  });

  final AppConfig config;
  final BannerLocation location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!config.isDev) return child;
    return Banner(
      message: config.env.name.toUpperCase(),
      location: location,
      color: const Color(0xFFE8710A),
      child: child,
    );
  }
}
