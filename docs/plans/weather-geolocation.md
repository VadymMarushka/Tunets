# Plan: weather from geolocation (Home card + trip weather) — LR6 task 9

## Context
LR6 is done and merged (main `8bddae5`, pushed 2026-11-26). The first attempt at task 9 (REST API) looked up the weather by **water body name** through the Open-Meteo geocoder. It was removed in `f91239d`: the geocoder doesn't know small village ponds (most real fishing spots), and at the water there's usually no network.

New approach, chosen by the user (options 1 + 2): use **device coordinates** instead of names.
1. **Home card "Fishing conditions"**: current weather plus 3 days ahead for where the user is now. The emphasis is on **pressure and its trend**, which is what anglers care about, plus a simple bite hint and sunrise/sunset. The forecast is cached on the device, so at the pond (offline) it still shows, labelled "Updated at HH:mm".
2. **Trip location + Fill weather**: a new trip saves its GPS coordinates (GPS works offline). Later, at home, "Fill weather" in the form takes the forecast or archive weather **for that point and time**.

**User requirement:** "Fill weather" only **writes its values into the fields**. Fields stay editable before and after; no confirmation dialogs, nothing blocked.

Outcome: task 9 of the report gets real content (Dio + interceptor, models, repository, blocs), and the app stays offline-first.

## Reuse from git history (don't rewrite)
`git show f91239d^:<path>`:
- `lib/data/repositories/weather_repository.dart`: OpenMeteoWeatherRepository with Dio, an InterceptorsWrapper (logging), DioException → WeatherFailure mapping, the forecast/archive switch (90 days back / 15 forward) and the stub of `_find`. **Drop the geocoding (`_find`, `_genericWords`)**; take `lat/lon` directly.
- `lib/data/models/weather_api.dart`: `HourlyWeather` (nearest hour, `compassPoint`), `GeoLocation` (keep the name for coordinates, or replace it with `GeoPoint`/`TripLocation`).
- `lib/features/trips/bloc/weather_bloc.dart`: WeatherBloc (restartable).
- `lib/features/trips/fill_weather_button.dart`: disabled offline via `TripsBloc.isOffline`.
- `test/weather_repository_test.dart`: `StubAdapter` for Dio; adapt the tests to coordinates.
- `4a2b961` has the old form integration (`_fillWeather`, `_onWeather` setting the controllers). The form part is the one to take: it already only fills the fields. The details-screen confirmation dialog is **not** to be restored.

## 1. Dependencies and platforms
- `flutter pub add geolocator url_launcher` (dio is already there).
- Android `AndroidManifest.xml`: `ACCESS_COARSE_LOCATION` only (±1 km is enough for weather; a gentler permission). In `<queries>`, add an `android.intent.action.VIEW` intent with `<data android:scheme="https"/>` for "Open on map".
- Windows: geolocator_windows uses Windows location services; the user has to turn on Settings → Privacy → Location → "Let desktop apps access your location". Without it, show a clear message (see LocationFailure).
- After `pub add`, run `flutter test` first, **then** the Windows build, never both at once (ephemeral gotcha, see memory).

## 2. Data model and Firestore
- New `TripLocation {latitude, longitude}` in `lib/data/models/` (or add `location` next to `StoredPhoto`).
- `Trip.location` (nullable): Firestore field `location` of type **GeoPoint**; `toJson`/`fromJson` for LocalTripsRepository as `{lat, lon}`; `copyWith(location:, clearLocation:)`. Always written in `toFirestore()` (null clears it), like `photoUrl`.
- Store 4 decimal places (~10 m) for "Open on map". **Round to 2 decimals (~1 km) when sending to Open-Meteo** (privacy).
- `firestore.rules` → `validTrip`: `&& (!('location' in trip) || trip.location == null || trip.location is latlng)`. The user re-publishes the rules in the console.
- Tests: mapping round-trip in `test/firestore_repository_test.dart` (fake_cloud_firestore supports GeoPoint).

## 3. Repositories (lib/data/repositories/)
- **LocationRepository** (new, `location_repository.dart`):
  - `Future<TripLocation> currentLocation()` through geolocator: check the service, then the permission (request it), then `getCurrentPosition(LocationSettings(accuracy: LocationAccuracy.low, timeLimit: 15s))`. On timeout, fall back to `getLastKnownPosition()` (Android).
  - `LocationFailure` with a kind: `serviceDisabled`, `denied`, `deniedForever` (offer `Geolocator.openAppSettings()` / `openLocationSettings()`), `unavailable`.
  - Interface + `GeolocatorLocationRepository`; a fake in tests.
- **Shared Dio client** `lib/data/remote/open_meteo_client.dart`:
  - `Dio(BaseOptions(baseUrl…, timeouts 10s))` + `InterceptorsWrapper` (debug log of request/response, `DioException` → `WeatherFailure`).
  - Use it for both repositories below. This is the main listing for task 9.
- **WeatherRepository** (restored): `Future<Weather> weatherAt(TripLocation at, DateTime time)`: forecast API (last 90 days … +15) or archive API (older), `hourly=temperature_2m,surface_pressure,wind_speed_10m,wind_direction_10m`, `wind_speed_unit=ms`, `timezone=auto`, nearest hour → `Weather`.
- **ConditionsRepository** (new) for the Home card:
  - `Future<FishingConditions> load(TripLocation at)`: forecast `current=temperature_2m,surface_pressure,wind_speed_10m,wind_direction_10m,weather_code`, `hourly=surface_pressure` (past_days=1, forecast_days=3) and `daily=temperature_2m_max,temperature_2m_min,sunrise,sunset,weather_code,wind_speed_10m_max`.
  - Model `FishingConditions`:
    - `current`, `daily[3]`, `sunrise/sunset` for today, `fetchedAt`, `location`;
    - `pressureTrend` (hPa over the last 3 h and the next 6 h, from the hourly data);
    - `biteHint`, a simple deterministic heuristic as a pure function to test: |Δp| ≤ 2 hPa/6h and wind < 6 m/s → **good**; drop > 4 hPa/6h or wind ≥ 9 m/s → **poor**; otherwise **fair**. Spell the rule out in a code comment and in the report.
  - **Offline cache:** `CachedConditionsRepository` writes `conditions.json` (`<app support>`, the path_provider pattern from `CachedSpeciesRepository`). With no network or location it returns the last cache with `isStale = true`. Refresh if the cache is older than 1 hour or the user asked.
- Wiring: `main.dart` → `AppProviders` (new parameters `location`, `weather`, `conditions`), `test/fakes.dart` → `testApp`.

## 4. Blocs (BLoC only, events + states)
- **ConditionsBloc** (app-wide, in `AppProviders`):
  - `ConditionsRequested({force})` → `ConditionsState{status: initial/loading/ready/failure, conditions?, isStale, failure (LocationFailure / WeatherFailure)}`.
  - Triggers: Home opening (if the cache is older than 1 h); `_SessionSync` when `TripsBloc.isOffline` goes true → false (alongside `PhotoSyncRequested`); the refresh button.
  - `droppable()`.
- **TripLocationBloc** (in the trip form):
  - `TripLocationRequested` → `LocationLoading` / `LocationFound(TripLocation)` / `LocationError(failure)`, plus `TripLocationCleared`.
  - **Auto-start only for a new trip** (`trip == null`). Editing an existing trip never takes the current location automatically (at home it would record the home address); there is only a manual "Use current location" button.
- **WeatherBloc** (restored, in the form): `WeatherRequested(location, dateTime)`.

## 5. UI
- **Home** (`lib/features/home/home_screen.dart`): new widget `ConditionsCard` (`lib/features/home/conditions_card.dart`).
  - Placement: Android goes under the greeting, before "Recent trips". Windows wide layout goes in the right column above `_SummaryCard` (`SizedBox(width: AppSizes.summaryPane)` → `Column`). Windows narrow follows the Android order.
  - Content: now `14°C · 1012 hPa ↘ −3 · SW 4 m/s`; the bite hint as a coloured chip (Good / Fair / Poor + short reason); 3 days of `max/min`, wind and a weather icon; sunrise/sunset; "Updated at 07:40" (or "Offline · updated yesterday 19:10"); refresh button.
  - States: no permission → "Allow location to see conditions where you fish" + button; service off → hint how to turn it on (Windows: Privacy → Location); never loaded and offline → "Connect to the internet to load the forecast".
  - Reuse: `AppCard`, `StatCard`/`StatRow` (`stat_tile.dart`), `InfoChip` (`info_chips.dart`), `SectionHeader`, `AppProgressIndicator`, `AppIcons` (add `location`, `sunrise`, `sunset`, `trendUp/Down`), `Formatters.time`.
- **Trip form** (`trip_form_screen.dart`):
  - In the Trip section, a location row: "📍 Location saved (49.84, 24.03) · Remove · Update", or "Getting location…", or "No location · Use current location" + the reason on error. Platform style: Fluent `HyperlinkButton` / Material `TextButton` through `AppButton.text`.
  - Weather section → `trailing: FillWeatherButton`. Enabled if there is a location (saved or found) and the app is online. Hint when there's no location: "Save the trip location to fill the weather".
  - **On `WeatherLoaded`, only `setState` the 4 controllers/fields** (as in `4a2b961`). The fields **stay editable**, with no dialog; a notice "Weather filled in — you can edit it" (`AppStrings`).
  - `Save` puts `location` into the `Trip`.
- **Trip details**: if `trip.location != null`, a line "📍 49.8400, 24.0300 · Open on map" → `launchUrl('https://www.openstreetmap.org/?mlat=..&mlon=..#map=15/../..')`. No weather button in details (the edit form fills it).
- Strings in `app_strings.dart`; analytics events `trip_location_saved`, `weather_filled`, `conditions_loaded` in `AnalyticsEvents`.

## 6. Tests (test/)
- `weather_repository_test.dart` (restored and adapted to coordinates; `StubAdapter`): forecast vs archive, nearest hour, compass, errors (no network, bad response with reason), coordinates rounded in the query.
- `conditions_test.dart`: parsing `current/hourly/daily`; `pressureTrend`; `biteHint` (good/fair/poor boundaries); cache: online → written, offline → stale cache, no cache and offline → failure.
- `blocs_test.dart`: ConditionsBloc (ready, stale, location denied), TripLocationBloc (found / denied / cleared), WeatherBloc.
- `firestore_repository_test.dart`: `location` GeoPoint round-trip and clearing.
- `widget_test.dart`:
  - Home shows the card from a fake (Android + Windows layouts, no overflow).
  - Form: a new trip gets a location from the fake; "Fill weather" fills the fields, **then they can be edited and saved** (check that the saved Trip has the user's value, not the API's).
  - Offline the button is disabled.
- Fakes: `FakeLocationRepository`, `FakeWeatherRepository`, `FakeConditionsRepository` in `test/fakes.dart`.

## 7. Report and docs
- Report `D:\Політехніка\5-ий сем\КПП\Марушка_КПП_ЛР6_звіт.docx` (the user may have already inserted screenshots, so **back up first** and edit only `word/document.xml`; the `media/` folder stays):
  - rewrite section 9 (between the "9. Інтеграція зовнішніх сервісів через REST API" heading and "ВИСНОВКИ"): why geolocation, the Open-Meteo endpoints, listings of the Dio client with the interceptor, the models (`FishingConditions`/`HourlyWeather`), `CachedConditionsRepository`, `ConditionsBloc`, and the form's Fill weather (fields stay editable), plus 1 screenshot placeholder (Home card);
  - in section 2, remove the paragraph "автоматичне заповнення погоди … прибране";
  - in Table 1 add a row "Погода за геолокацією (Home) та автозаповнення погоди трипу — Виконано в лаб №6";
  - in the conclusions, mention the REST API and the test count.
  - Style: the same paragraphs as the existing ones (Times New Roman 14, line 360, code in Consolas 9 on F5F5F5, caption "Лістинг N – …"; listing numbers continue from 13, figures from 6).
  - The generator from the last session lived in the scratchpad and is gone; write a new small Node script on the same principle (unzip → string replacements in document.xml → PowerShell `ZipArchive` + `CreateEntryFromFile` with `/` names; Word COM hangs on this PC).
- `docs/GUIDE.md`: section 8 → "Погода: Open-Meteo + геолокація"; the block table in section 7; the permissions in section 11 (Windows Location).
- Memory: update `lr6-status.md`.

## Verification
1. `flutter analyze` clean, `flutter test` all green (count goes up from 75).
2. Windows: `flutter run -d windows --dart-define-from-file=env.json`.
   - Home: the card shows the weather where you are (Location enabled in Windows).
   - Turn Location off → the hint.
   - New trip → location saved → "Fill weather" fills the fields → change the temperature by hand → Save → the trip has the hand-entered value.
   - Wi-Fi off → the card shows the cache labelled Offline; Fill weather is disabled.
3. Firestore Console: the trip document has a `location` GeoPoint; the rules are re-published and the save isn't rejected.
4. Phone (Galaxy A26, Wi-Fi adb; `adb mdns services` → `adb connect`): `flutter build apk --release --dart-define-from-file=env.json`, install.
   - The permission prompt (approximate location).
   - Airplane mode → new trip: the location is still captured (GPS), the Home card shows the cache.
   - Back online → Edit → Fill weather → Save.
   - "Open on map" opens a browser or map app.
5. Commit on a new branch `weather-geolocation`; merge into main and push only after the user says so.

---

## Prompt for the next session
```
We're continuing Tunets (d:\source\Tunets, Flutter, BLoC only, no Cubit). LR6 is done and merged into main.
Now we add task 9 (REST API): weather from geolocation, per the plan in
docs/plans/weather-geolocation.md (also C:\Users\Hp\.claude\plans\6-fuzzy-kitten-of-23c891a9-fac3-4a9a-a708-c536adb1ddea.md).
Short version:
1) A "Fishing conditions" card on Home: current weather + 3 days, pressure and its trend, a bite hint,
   sunrise/sunset; cached on the device, shown offline with "Updated at…".
2) A new trip saves its coordinates (geolocator, even offline); the Fill weather button in the trip form
   takes the Open-Meteo weather for those coordinates and time and ONLY writes the values into the fields:
   the fields stay editable, no confirmation dialogs.
The old weather code (Dio repository with an interceptor, models, WeatherBloc, FillWeatherButton, Dio tests) is in
git history: `git show f91239d^:lib/data/repositories/weather_repository.dart` etc. Reuse it, minus the geocoder.
Work on a branch weather-geolocation, add tests, run flutter test before the Windows build (not at the same time),
then check on Windows and on the phone (Wi-Fi adb), update docs/GUIDE.md and section 9 of the report
D:\Політехніка\5-ий сем\КПП\Марушка_КПП_ЛР6_звіт.docx (back it up first: it may already have my screenshots).
Merge and push only after I confirm. Start by reading the plan and the memory notes.
```
