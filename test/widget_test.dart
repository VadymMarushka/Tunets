import 'package:fishing_diary/core/widgets/trip_card.dart';
import 'package:fishing_diary/data/models/user_profile.dart';
import 'package:fishing_diary/data/repositories/location_repository.dart';
import 'package:fishing_diary/data/repositories/settings_repository.dart';
import 'package:fishing_diary/data/repositories/trips_repository.dart';
import 'package:fluent_ui/fluent_ui.dart' as fl;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// Widget tests with a fake auth repository: every screen builds without
/// layout overflow in the phone (Material) and desktop (Fluent) variants,
/// forms validate input, and auth results switch screens.
void main() {
  setUp(initTestPrefs);

  Future<void> setWindow(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  /// Types into the [index]-th text input on screen (works for Material
  /// TextField and Fluent TextBox / PasswordBox alike).
  Future<void> enter(WidgetTester tester, int index, String text) async {
    await tester.enterText(find.byType(EditableText).at(index), text);
    await tester.pump();
  }

  /// Lets snackbars / info bars time out so no timers are left pending.
  Future<void> flushNotices(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  group('Android (Material 3)', () {
    Finder signInButton() => find.widgetWithText(FilledButton, 'Sign in');

    Future<void> signIn(WidgetTester tester) async {
      await enter(tester, 0, 'vadym@example.com');
      await enter(tester, 1, FakeAuthRepository.password);
      await tester.tap(signInButton());
      await tester.pumpAndSettle();
    }

    testWidgets('sign-in validation, wrong password, then the app', (
      tester,
    ) async {
      await setWindow(tester, const Size(412, 915));
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();
      expect(find.text('Every catch, remembered.'), findsOneWidget);

      // Empty form: local validation, no request.
      await tester.tap(signInButton());
      await tester.pumpAndSettle();
      expect(find.text('Enter your email'), findsOneWidget);
      expect(find.text('Enter a password'), findsOneWidget);

      // Invalid email format.
      await enter(tester, 0, 'vadym@');
      expect(
        find.text('Enter a valid email, e.g. name@example.com'),
        findsOneWidget,
      );

      // Valid form, wrong password: message from the repository.
      await enter(tester, 0, 'vadym@example.com');
      await enter(tester, 1, FakeAuthRepository.wrongPassword);
      await tester.tap(signInButton());
      await tester.pumpAndSettle();
      expect(
        find.text('Incorrect email or password. Try again.'),
        findsOneWidget,
      );
      await flushNotices(tester);

      await signIn(tester);

      // S-4 Home with the signed-in user's name
      expect(find.text('Recent trips'), findsOneWidget);
      expect(find.textContaining('Vadym'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // S-7 Trip details from a home card
      await tapText(tester, 'Lake Svitiaz');
      expect(find.text('Trip details'), findsOneWidget);
      expect(find.text('Catch · 6 fish'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // S-5 Trips
      await tapText(tester, 'Trips');
      expect(find.text('Search by water body'), findsOneWidget);
      await tapText(tester, 'This month');
      expect(find.text('Shatsk Pond'), findsNothing);

      // S-6 Trip form: saving without a water body shows the error
      await tester.tap(find.byType(FloatingActionButton).last);
      await tester.pumpAndSettle();
      expect(find.text('Add trip'), findsWidgets);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Water body is required'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();

      // S-8 Profile shows the account's email
      await tapText(tester, 'Profile');
      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('vadym@example.com'), findsOneWidget);
      await flushNotices(tester);
    });

    testWidgets('register validates fields and opens home', (tester) async {
      await setWindow(tester, const Size(412, 915));
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();

      await tapText(tester, 'Register');
      expect(find.text('Create account'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Register'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your name'), findsOneWidget);
      expect(find.text('Enter your email'), findsOneWidget);
      expect(find.text('Repeat the password'), findsOneWidget);

      await enter(tester, 0, 'Olena');
      await enter(tester, 1, 'olena@example.com');
      await enter(tester, 2, 'short');
      expect(
        find.text('Password must be at least 8 characters'),
        findsOneWidget,
      );
      await enter(tester, 2, 'fishing2026');
      await enter(tester, 3, 'fishing2027');
      expect(find.text('Passwords do not match'), findsOneWidget);
      await enter(tester, 3, 'fishing2026');

      await tester.tap(find.widgetWithText(FilledButton, 'Register'));
      await tester.pumpAndSettle();
      expect(find.text('Recent trips'), findsOneWidget);
      expect(find.textContaining('Olena'), findsOneWidget);
    });

    testWidgets('reset password, change password and sign out', (tester) async {
      await setWindow(tester, const Size(412, 915));
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();

      await enter(tester, 0, 'vadym@example.com');
      await tapText(tester, 'Forgot password?');
      expect(find.text('Reset password'), findsOneWidget);
      // The email typed on the sign-in screen is carried over.
      await tapText(tester, 'Send reset link');
      expect(find.text('Check your inbox.'), findsOneWidget);
      await tapText(tester, 'Back to sign in');

      await signIn(tester);
      await tapText(tester, 'Profile');

      // Change password with a wrong current password.
      final fields = find.byType(EditableText);
      final current = fields.evaluate().length - 3;
      await enter(tester, current, 'not-my-password');
      await enter(tester, current + 1, 'brand-new-pass');
      await enter(tester, current + 2, 'brand-new-pass');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Update password'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Update password'));
      await tester.pumpAndSettle();
      expect(find.text('The current password is incorrect.'), findsOneWidget);
      await flushNotices(tester);

      // Sign out (button at the bottom, as in the mockup) returns to the
      // sign-in screen.
      final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
      await tester.ensureVisible(signOut);
      await tester.tap(signOut);
      await tester.pumpAndSettle();
      expect(find.text('Every catch, remembered.'), findsOneWidget);
    });

    testWidgets('session restore: signed-in user goes straight home', (
      tester,
    ) async {
      await setWindow(tester, const Size(412, 915));
      await tester.pumpWidget(
        testApp(auth: FakeAuthRepository(signedIn: _vadym)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recent trips'), findsOneWidget);
    });

    testWidgets('create a trip, edit it, then delete it (LR5)', (tester) async {
      await setWindow(tester, const Size(412, 915));
      await tester.pumpWidget(
        testApp(auth: FakeAuthRepository(signedIn: _vadym)),
      );
      await tester.pumpAndSettle();

      // Only this trip is dated today: "This month" shows nothing yet.
      await tapText(tester, 'Trips');
      await tapText(tester, 'This month');
      expect(find.byType(TripCard), findsNothing);

      // S-6: fill in the form and save.
      await tester.tap(find.byType(FloatingActionButton).last);
      await tester.pumpAndSettle();
      // Water body is a required text field.
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Water body is required'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'e.g. Lake Svitiaz'),
        'Sh',
      );
      await tester.pumpAndSettle();
      // Like an address bar: names that start with the typed text.
      expect(find.text('Shatsk Pond'), findsOneWidget);
      expect(find.text('Dnister River'), findsNothing);
      // "sv" is inside "Lake Svitiaz", not at the start: no suggestions.
      await tester.enterText(find.widgetWithText(TextField, 'Sh'), 'sv');
      await tester.pumpAndSettle();
      expect(find.text('Lake Svitiaz'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'sv'), 'dn');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dnister River'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Dnister River'), findsOneWidget);
      // A bad number keeps the form open.
      await tester.enterText(find.widgetWithText(TextField, '1016'), 'high');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a whole number'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'high'), '1020');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      await flushNotices(tester);

      // Back on the list: the new trip is there (TripsBloc → repository).
      expect(find.byType(TripCard), findsOneWidget);
      expect(find.text('Dnister River'), findsOneWidget);

      // S-7 → Edit: change the water body; details update right away.
      await tapText(tester, 'Dnister River');
      expect(find.text('1020 hPa'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Dnister River'),
        'Shatsk Pond',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      await flushNotices(tester);
      expect(find.text('Shatsk Pond'), findsOneWidget);

      // Delete with confirmation: back to the list, the trip is gone.
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      await flushNotices(tester);
      expect(find.byType(TripCard), findsNothing);
    });

    testWidgets('weather from the trip location fills editable fields; '
        'offline the button is off', (tester) async {
      await setWindow(tester, const Size(412, 915));
      final trips = FakeTripsRepository();
      final weather = FakeWeatherRepository();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuthRepository(signedIn: _vadym),
          trips: trips,
          weather: weather,
        ),
      );
      await tester.pumpAndSettle();

      // Home: the fishing conditions where the user is.
      expect(find.text('Fishing conditions'), findsOneWidget);
      expect(find.text('Good bite'), findsOneWidget);
      // The reason is in a tooltip, not on the card.
      expect(find.byTooltip('Steady pressure, light wind'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      // The month summary is on the phone too, under the recent trips.
      expect(find.text('Summary'), findsOneWidget);
      // Recent trips: compact tiles.
      expect(find.text('Dnister River'), findsOneWidget);
      expect(find.text('No catch'), findsNothing);
      expect(find.byType(TripCard), findsNothing);

      // A new trip takes the device location quietly: no location
      // section in the form.
      await tester.tap(find.byType(FloatingActionButton).last);
      await tester.pumpAndSettle();
      expect(find.text('Location'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'e.g. Lake Svitiaz'),
        'Village pond',
      );

      // "Fill weather" only writes into the fields…
      final fill = find.widgetWithText(TextButton, 'Fill weather');
      await tester.ensureVisible(fill);
      await tester.tap(fill);
      await tester.pumpAndSettle();
      expect(weather.requests.single.$1, FakeLocationRepository.here);
      expect(find.widgetWithText(TextField, '998'), findsOneWidget);
      expect(find.text('Weather filled in — you can edit it'), findsOneWidget);
      await flushNotices(tester);

      // …which stay editable: the user's value is what gets saved.
      await tester.enterText(find.widgetWithText(TextField, '9'), '12');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      await flushNotices(tester);
      final saved = trips
          .trips('u1')
          .firstWhere((t) => t.waterBody == 'Village pond');
      expect(saved.weather.temperatureC, 12);
      expect(saved.weather.pressureHpa, 998);
      expect(saved.weather.windLabel, 'SW 4 m/s');
      expect(saved.location, FakeLocationRepository.here);

      // At the water, without network: the button can't be pressed.
      trips.goOffline();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton).last);
      await tester.pumpAndSettle();
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Fill weather'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('location not allowed: the card says why, the form too', (
      tester,
    ) async {
      await setWindow(tester, const Size(412, 915));
      final location = FakeLocationRepository(failWith: LocationProblem.denied);
      await tester.pumpWidget(
        testApp(
          auth: FakeAuthRepository(signedIn: _vadym),
          location: location,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Allow location to see the conditions where you fish.'),
        findsOneWidget,
      );

      // Allowed now: "Allow location" asks again and the forecast shows.
      location.failWith = null;
      await tapText(tester, 'Allow location');
      expect(find.text('Today'), findsOneWidget);

      // The form opens without asking for the location.
      location.failWith = LocationProblem.denied;
      final promptsBefore = location.prompts;
      await tester.tap(find.byType(FloatingActionButton).last);
      await tester.pumpAndSettle();
      expect(location.prompts, promptsBefore);
      expect(find.text('Location access was not allowed.'), findsNothing);

      // "Fill weather" asks; refused — it says why, nothing is filled.
      final fill = find.widgetWithText(TextButton, 'Fill weather');
      await tester.ensureVisible(fill);
      await tester.tap(fill);
      await tester.pumpAndSettle();
      expect(location.prompts, promptsBefore + 1);
      expect(find.text('Location access was not allowed.'), findsOneWidget);
      expect(find.widgetWithText(TextField, '998'), findsNothing);
      await flushNotices(tester);

      // Allowed on the second try: the weather is filled in right away.
      location.failWith = null;
      await tester.tap(fill);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '998'), findsOneWidget);
      await flushNotices(tester);
    });

    testWidgets('trips that fail to load show Retry', (tester) async {
      await setWindow(tester, const Size(412, 915));
      final trips = FakeTripsRepository()
        ..failWith = const TripsFailure('Disk is not available.');
      await tester.pumpWidget(
        testApp(
          auth: FakeAuthRepository(signedIn: _vadym),
          trips: trips,
        ),
      );
      await tester.pumpAndSettle();

      await tapText(tester, 'Trips');
      expect(find.text("Couldn't load your trips"), findsOneWidget);
      expect(find.text('Disk is not available.'), findsOneWidget);

      trips.failWith = null;
      await tapText(tester, 'Retry');
      expect(find.byType(TripCard), findsWidgets);
      expect(find.text("Couldn't load your trips"), findsNothing);
    });

    testWidgets('theme picked in Profile is applied and saved', (tester) async {
      await setWindow(tester, const Size(412, 915));
      await tester.pumpWidget(
        testApp(auth: FakeAuthRepository(signedIn: _vadym)),
      );
      await tester.pumpAndSettle();
      ThemeMode appMode() =>
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;
      expect(appMode(), ThemeMode.system);

      await tapText(tester, 'Profile');
      await tester.ensureVisible(find.widgetWithText(FilterChip, 'Dark'));
      await tester.tap(find.widgetWithText(FilterChip, 'Dark'));
      await tester.pumpAndSettle();

      expect(appMode(), ThemeMode.dark);
      expect(testPrefs.getString(SettingsRepository.themeModeKey), 'dark');
    });

    testWidgets('saved theme is used from the first frame', (tester) async {
      await initTestPrefs({SettingsRepository.themeModeKey: 'light'});
      await tester.pumpWidget(testApp());
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      await tester.pumpAndSettle();
    });
  });

  testWidgets('Android tablet: side navigation rail, dark theme', (
    tester,
  ) async {
    await setWindow(tester, const Size(1280, 800));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      testApp(auth: FakeAuthRepository(signedIn: _vadym)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Summary'), findsOneWidget);
    await tapText(tester, 'Trips');
    expect(find.text('Open'), findsOneWidget);
  });

  group('Windows (Fluent)', () {
    Future<void> runAsWindows(
      WidgetTester tester,
      Future<void> Function() body,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    Future<void> signIn(WidgetTester tester) async {
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();
      expect(find.byType(fl.FluentApp), findsOneWidget);
      await enter(tester, 0, 'vadym@example.com');
      await enter(tester, 1, FakeAuthRepository.password);
      await tester.tap(find.widgetWithText(fl.FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
    }

    testWidgets('wide window: pane navigation and master–detail', (
      tester,
    ) async {
      await runAsWindows(tester, () async {
        await setWindow(tester, const Size(1366, 768));
        await signIn(tester);

        // S-4 Home with the conditions and the summary column
        expect(find.byType(fl.NavigationView), findsOneWidget);
        expect(find.text('Summary'), findsOneWidget);
        expect(find.text('Fishing conditions'), findsOneWidget);
        expect(find.text('Tomorrow'), findsOneWidget);

        // S-5 + S-7 master–detail
        await tapText(tester, 'Trips');
        expect(find.text('4 trips'), findsOneWidget);
        expect(find.text('Open'), findsOneWidget);
        await tapText(tester, 'Dnister River');
        expect(find.text('Catch · 10 fish'), findsOneWidget);

        // S-6 form
        await tapText(tester, 'Add trip');
        // Drop zones: the trip photo and the first catch.
        expect(find.text('Trip photo'), findsOneWidget);
        expect(find.text('Drag a photo here'), findsNWidgets(2));
        // Water body suggestions work in the Fluent text box too.
        final waterBox = find.ancestor(
          of: find.text('e.g. Lake Svitiaz'),
          matching: find.byType(fl.TextBox),
        );
        await tester.enterText(
          find.descendant(of: waterBox, matching: find.byType(EditableText)),
          'sh',
        );
        await tester.pumpAndSettle();
        expect(find.text('Shatsk Pond'), findsOneWidget);
        await tester.tap(find.widgetWithText(fl.Button, 'Cancel').first);
        await tester.pumpAndSettle();

        // S-8 Profile
        await tapText(tester, 'Profile');
        expect(find.text('Update password'), findsOneWidget);

        // Notifications stack up to 3 in the corner and close by themselves
        // (the name is unchanged, so each tap shows an info notice).
        for (var i = 0; i < 4; i++) {
          await tester.tap(
            find.widgetWithText(fl.FilledButton, 'Save changes'),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(find.byType(fl.InfoBar), findsNWidgets(3));
        await flushNotices(tester);
        expect(find.byType(fl.InfoBar), findsNothing);
      });
    });

    testWidgets('narrow window and auth screens', (tester) async {
      await runAsWindows(tester, () async {
        await setWindow(tester, const Size(560, 800));
        await tester.pumpWidget(testApp());
        await tester.pumpAndSettle();

        await tapText(tester, 'Register');
        expect(find.text('Create account'), findsOneWidget);
        await tapText(tester, '← Back to sign in');

        await tapText(tester, 'Forgot password?');
        expect(find.text('Send reset link'), findsOneWidget);
        await tapText(tester, '← Back to sign in');

        // Validation messages are shown under Fluent fields too.
        await tester.tap(find.widgetWithText(fl.FilledButton, 'Sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Enter your email'), findsOneWidget);

        await enter(tester, 0, 'vadym@example.com');
        await enter(tester, 1, FakeAuthRepository.password);
        await tester.tap(find.widgetWithText(fl.FilledButton, 'Sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Recent trips'), findsOneWidget);
        // Narrow: the summary goes under the recent trips.
        expect(find.text('Summary'), findsOneWidget);
      });
    });

    testWidgets('short window: register form scrolls inside the card', (
      tester,
    ) async {
      await runAsWindows(tester, () async {
        await setWindow(tester, const Size(800, 480));
        await tester.pumpWidget(testApp());
        await tester.pumpAndSettle();
        await tapText(tester, 'Register');

        // The logo stays put while the fields scroll under it.
        final logo = tester.getTopLeft(find.text('Tunets'));
        await tester.drag(find.text('Create account'), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('Tunets')), logo);
        expect(
          find.widgetWithText(fl.FilledButton, 'Register'),
          findsOneWidget,
        );
      });
    });
  });
}

const _vadym = UserProfile(
  uid: 'u1',
  name: 'Vadym',
  email: 'vadym@example.com',
);
