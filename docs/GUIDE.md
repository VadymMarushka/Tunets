# Tunets — гайд по коду

Короткий путівник по проєкту: де лежить кожен екран і компонент, як одна кодова база
малює два різні інтерфейси (Android і Windows), і як додати щось нове.

---

## 1. Головна ідея: один код, два дизайни

| Платформа | Дизайн-система | Бібліотека | Навігація |
|---|---|---|---|
| Android (телефон) | Material 3 | `flutter/material.dart` | нижня панель `NavigationBar` |
| Android (планшет ≥ 840 dp) | Material 3 | `flutter/material.dart` | бічна `NavigationRail` |
| Windows | Fluent Design | пакет `fluent_ui` | бічна панель `NavigationView` |

Який дизайн показувати, вирішує **одна перевірка** —
[`PlatformStyle.isFluent`](../lib/core/platform/platform_style.dart):

```dart
static bool get isFluent => defaultTargetPlatform == TargetPlatform.windows;
```

* `true` → Windows → Fluent-віджети (`fl.TextBox`, `fl.Button`, `fl.ContentDialog`…)
* `false` → Android → Material-віджети (`TextField`, `FilledButton`, `AlertDialog`…)

Екрани **не** перевіряють платформу на кожному кроці. Вони збираються зі
**спільних віджетів** (`core/widgets`), а вже кожен спільний віджет сам малює
потрібну версію. Тому код екранів майже однаковий для обох платформ.

### Як знайти код конкретної платформи

У кожному файлі, де є обидві версії, зверху стоїть позначка
`PLATFORM-SPECIFIC CODE`, а всередині:

```dart
// ===== Android (Material 3) =====      ← метод _buildMaterial(...)
// ===== Windows (Fluent) =====          ← метод _buildFluent(...)
// ----- Windows (Fluent); the Android (Material 3) version follows -----
if (... // Windows (Fluent) only
if (... // Android (Material 3) only
```

У виразах `isFluent ? a : b` — **`a` завжди Windows, `b` завжди Android**.

Шукати по проєкту зручно через `Ctrl+Shift+F` у VS Code: `Windows (Fluent)` або
`Android (Material 3)`.

> Fluent-бібліотека імпортується з префіксом: `import 'package:fluent_ui/fluent_ui.dart' as fl;`
> Тому все, що починається з `fl.` — це Windows. Без префікса — Material/Flutter.
> Префікс потрібен, бо обидві бібліотеки мають класи з однаковими назвами
> (`Card`, `IconButton`, `FilledButton`, `showDialog`…).

---

## 2. Структура папок

```
lib/
├── main.dart                 точка входу: Firebase (+ офлайн-кеш Firestore), Supabase, сервіси, обробники помилок
├── firebase_options.dart     згенеровано `flutterfire configure` (не редагувати)
├── app/                      «каркас» застосунку
│   ├── tunets_app.dart       MaterialApp або FluentApp + теми (режим теми з ThemeBloc)
│   ├── app_providers.dart    DI: RepositoryProvider-и + глобальні BlocProvider-и (ЛР5)
│   ├── bloc/                 AuthBloc (сеанс), ThemeBloc (тема) — події, стани, блок
│   ├── auth_gate.dart        вхід / головний екран залежно від AuthBloc
│   ├── app_shell.dart        навігація після входу (нижня/бічна панель)
│   └── app_routes.dart       переходи між екранами (push / pop)
├── core/                     усе спільне, не прив'язане до конкретного екрана
│   ├── platform/             PlatformStyle (яка платформа) + Breakpoints (ширини)
│   ├── services/             аналітика, звіти про помилки, PhotoCache (фото на диску)
│   ├── strings/              усі тексти інтерфейсу (англійською)
│   ├── theme/                кольори, відступи, шрифти, іконки, теми
│   ├── utils/                форматування, валідація полів, PhotoProcessor (стиснення фото)
│   └── widgets/              спільні віджети (вимога методички, п. 5)
│       └── fluent/           виправлені копії пікерів дати й часу з fluent_ui (ЛР6)
├── data/                     дані
│   ├── models/               Trip, Weather, CatchEntry, StoredPhoto, UserProfile, TripLocation,
│   │                         FishingConditions, HourlyWeather
│   │                         (toJson/fromJson для файлу, toFirestore/fromFirestore, fromApi)
│   ├── remote/               OpenMeteoClient — Dio-клієнт REST API погоди з інтерсептором
│   └── repositories/         Auth (Firebase Auth), Trips / Profile / Species (Firestore),
│                             PhotoStorage (Supabase + офлайн-черга), Settings (SharedPreferences),
│                             Location (geolocator), Weather / Conditions (Open-Meteo)
└── features/                 екрани, згруповані за функціями; у кожного свій bloc/
    ├── auth/                 S-1, S-2, S-3 + bloc/AuthFormBloc
    ├── home/                 S-4 + картка ConditionsCard + bloc/ConditionsBloc
    ├── trips/                S-5, S-6, S-7 + bloc/: TripsBloc, CreateTripBloc,
    │                         UpdateTripBloc, SpeciesBloc, TripLocationBloc, WeatherBloc
    ├── photos/               bloc/: PhotoUploadBloc (одне фото), PhotoSyncBloc (офлайн-черга)
    └── profile/              S-8 + bloc/ProfileBloc
```

У `test/` лежать фейкові репозиторії ([fakes.dart](../test/fakes.dart)) і демо-дані
([mock_data.dart](../test/mock_data.dart)) — у самому застосунку захардкоджених даних
немає (з ЛР6).

---

## 3. Екрани (S-n з ЛР02)

| ID | Екран | Файл | Вимога |
|---|---|---|---|
| S-1 | Вхід | [features/auth/sign_in_screen.dart](../lib/features/auth/sign_in_screen.dart) | FR-1 |
| S-2 | Реєстрація | [features/auth/register_screen.dart](../lib/features/auth/register_screen.dart) | FR-1 |
| S-3 | Відновлення пароля | [features/auth/reset_password_screen.dart](../lib/features/auth/reset_password_screen.dart) | FR-1 |
| S-4 | Головний екран | [features/home/home_screen.dart](../lib/features/home/home_screen.dart) | FR-3 |
| S-5 | Список виїздів | [features/trips/trips_screen.dart](../lib/features/trips/trips_screen.dart) | FR-4 |
| S-6 | Форма виїзду | [features/trips/trip_form_screen.dart](../lib/features/trips/trip_form_screen.dart) | FR-4, FR-5 |
| S-7 | Деталі виїзду | [features/trips/trip_details_screen.dart](../lib/features/trips/trip_details_screen.dart) | FR-4, FR-5 |
| S-8 | Профіль | [features/profile/profile_screen.dart](../lib/features/profile/profile_screen.dart) | FR-2, FR-5 |

Що де всередині:

* **sign_in_screen / register_screen / reset_password_screen** — зовнішній
  `StatelessWidget` створює свій `AuthFormBloc` (`BlocProvider`), внутрішній
  `StatefulWidget` тримає `Form` і контролери. Кнопка викликає `validate()` і
  надсилає подію (`SignInSubmitted`, `RegisterSubmitted`, `PasswordResetRequested`).
  `context.select(...isLoading)` блокує поля і показує індикатор у кнопці,
  `BlocListener` показує помилку (`showNotice`) або після успіху робить
  `returnToRoot()`. Далі екран змінює `AuthGate` (див. розділ 5).
* **home_screen** — привітання, бейдж синхронізації `TripsSyncBadge` (Synced /
  Not synced yet / Offline), останні 3 виїзди з `TripsBloc`
  (`BlocBuilder`: індикатор / порожній стан / список). Картка **Fishing conditions**
  ([conditions_card.dart](../lib/features/home/conditions_card.dart), `ConditionsBloc`):
  погода там, де користувач зараз, компактно: рядок «зараз» (температура, тиск зі
  стрілкою тенденції, вітер), рядок «кльов» (кольорова точка + Good / Fair / Poor bite,
  «Updated at …» / «Offline · updated …») і тонкий рядок на 3 дні. Деталі — у підказках
  (tooltip; на Android — довге натискання): зміна тиску за 3 / 6 год і причина оцінки
  кльову. Останні виїзди на Home — компактні картки `_RecentTripTile` (мініатюра,
  водойма, дата, погода; улов — у деталях), що заповнюють ширину секції: на телефоні по одній у
  рядку, на широкому вікні — стільки колонок, скільки виїздів (до 3, кожна ≥ 300 px).
  `_SummaryCard` — статистика за поточний місяць (як у макеті ЛР2).
  **Порядок:** телефон — погода → останні виїзди → Summary; широке вікно — виїзди
  зліва, справа колонка на ⅓ сторінки (340–460 px) з погодою над Summary. На Windows
  Home займає всю ширину (без обмеження 1200 px), тож права колонка стоїть під
  кнопками заголовка й при згорнутій панелі. Список Trips і далі використовує
  `TripCard`. Ім'я і фото —
  `context.currentUser`; тап по аватару відкриває вкладку Profile.
* **trips_screen** — список з `TripsBloc` (`BlocBuilder`), помилка завантаження →
  `_LoadError` з кнопкою Retry. Пошук, фільтр і вибраний виїзд — ефемерний стан
  екрана (`setState`). На вузькому екрані — просто список (тап відкриває деталі
  окремою сторінкою). На широкому — **master–detail**: список зліва, деталі справа.
* **trip_details_screen** — `TripDetailsScreen(tripId)` бере сам виїзд із `TripsBloc`
  (`context.select`), тому після редагування одразу показує нову версію.
  `TripDetailsView` — сам вміст (його ж показує права панель у master–detail):
  угорі фото виїзду (`Trip.coverPhoto`: власне фото, інакше перше фото улову),
  мініатюри улову відкриваються на весь екран (`showPhotoViewer`).
  Якщо у виїзду є координати — рядок «📍 49.8397, 24.0297 · Open on map»
  (`url_launcher`, OpenStreetMap у браузері або застосунку карт).
  `confirmDeleteTrip(context, trip)` — діалог і подія `TripDeleted(trip)` (видаляє й фото).
  Android: кнопка Share ([trip_share.dart](../lib/features/trips/trip_share.dart),
  `share_plus`, текст + перше фото). Windows: Del — видалити, Ctrl+E — редагувати.
* **trip_form_screen** — створення/редагування. `TripFormScreen` створює
  `CreateTripBloc` (новий виїзд) або `UpdateTripBloc` (редагування); значення полів
  живуть у `_TripFormState` (контролери, `_CatchDraft`). У кожного фото — фото
  виїзду і фото кожного рядка улову — свій `PhotoUploadBloc` і віджет `PhotoSlot`.
  «Save» валідує поля, чекає, поки завантажаться фото, збирає `Trip` і надсилає
  `CreateTripRequested` / `UpdateTripRequested`; форма закривається лише після
  стану успіху. Вийшли без збереження — завантажені тут фото видаляються.
  Види риби — з `SpeciesBloc`, підказки водойм — водойми власних виїздів.
  Порожній рядок улову ігнорується. Windows: Ctrl+S — зберегти.
  **Місце й погода:** окремої секції місця у формі немає. Новий виїзд тихо бере
  координати пристрою (`TripLocationRequested(quiet: true)`: лише якщо геолокацію вже
  дозволено, без запиту дозволу); редагування саме місце не бере — вдома записався б дім.
  Якщо координат ще немає, «Fill weather» спершу запитує їх (тут з'являється системний
  запит дозволу), а щойно місце знайдено — одразу бере погоду; відмова → повідомлення з
  причиною.
  «Fill weather» ([fill_weather_button.dart](../lib/features/trips/fill_weather_button.dart),
  `WeatherBloc`) бере погоду Open-Meteo для цих координат і часу виїзду і **лише
  вписує значення в поля** — вони лишаються редагованими, без діалогів; зберігається
  те, що в полях. Кнопка вимкнена лише без мережі.
* **profile_screen** — свій `ProfileBloc` (`ProfileStarted` поєднує акаунт Firebase
  Auth з документом `users/{uid}` у Firestore і стежить за ним). Секції:
  `_PersonalInfoSection` (ім'я, телефон, фото: `showProfilePhotoPicker` →
  `PhotoUploadBloc` → `ProfilePhotoChanged`; на Windows фото можна перетягнути на
  аватар), `_ChangePasswordSection`,
  `_AppearanceSection` (System / Light / Dark → `ThemeBloc`) і `_DiagnosticsSection`
  (тестова помилка / збій для Crashlytics / Sentry). Результат кожного запиту —
  `ProfileResult`, його показує один `BlocListener`. Кнопка виходу — в заголовку.

---

## 4. Спільні віджети (`lib/core/widgets`)

| Віджет | Файл | Android | Windows | Де використовується |
|---|---|---|---|---|
| `AppPage`, `PageAction` | [app_page.dart](../lib/core/widgets/app_page.dart) | `Scaffold` + `AppBar` + FAB | `ScaffoldPage` + `PageHeader` з кнопками | усі екрани після входу |
| `ContentConstraint`, `pagePadding()` | [app_page.dart](../lib/core/widgets/app_page.dart) | — | — | обмеження ширини і відступи сторінки |
| `AuthLayout`, `AuthSwitchLine` | [auth_layout.dart](../lib/core/widgets/auth_layout.dart) | форма на весь екран | картка по центру на «mica»-фоні | S-1, S-2, S-3 |
| `AppTextField`, `FieldLabel` | [app_text_field.dart](../lib/core/widgets/app_text_field.dart) | `TextField` | `fl.TextBox` | усі форми; обгорнуто в `FormField`, тож `validator` працює в `Form` на обох платформах |
| `PasswordField` | [password_field.dart](../lib/core/widgets/password_field.dart) | `TextField` + кнопка «око» | `fl.PasswordBox` | вхід, реєстрація, профіль (теж `FormField`) |
| `AppButton` (`primary/secondary/text/danger`), `AppIconButton` | [app_button.dart](../lib/core/widgets/app_button.dart) | `FilledButton` / `OutlinedButton` / `TextButton` | `fl.FilledButton` / `fl.Button` / `fl.HyperlinkButton` | всюди; `loading: true` — індикатор і неактивна кнопка |
| `AppProgressIndicator` | [progress.dart](../lib/core/widgets/progress.dart) | `CircularProgressIndicator` | `fl.ProgressRing` | кнопки, заставка |
| `showProfilePhotoPicker` | [avatar_picker.dart](../lib/core/widgets/avatar_picker.dart) | нижня шторка Camera / Gallery / Remove photo | `fl.ContentDialog` із зоною «Drag an image here» і попереднім переглядом | «Change photo» у профілі; повертає `NewProfilePhoto(bytes)` або `RemoveProfilePhoto` |
| `AppCard` | [app_card.dart](../lib/core/widgets/app_card.dart) | Material `Card` з ripple | шар з рамкою, hover і фокус | картки, секції |
| `AppSelectField` | [app_pickers.dart](../lib/core/widgets/app_pickers.dart) | `DropdownButtonFormField` | `fl.ComboBox` | водойма, вид риби, вітер |
| `AppDateField`, `AppTimeField` | [app_pickers.dart](../lib/core/widgets/app_pickers.dart) | системні `showDatePicker` / `showTimePicker` | `DatePicker` / `TimePicker` з [fluent/](../lib/core/widgets/fluent) — копії з `fluent_ui` 4.17.0 з однаковими ✓/✕ і поп-апом по центру поля | форма виїзду |
| `FilterBar`, `AppSearchField` | [filter_bar.dart](../lib/core/widgets/filter_bar.dart) | `FilterChip`, `SearchBar` | `fl.ToggleButton`, `fl.TextBox` | список виїздів |
| `showConfirmDialog`, `showNotice` | [dialogs.dart](../lib/core/widgets/dialogs.dart) | `AlertDialog`, `SnackBar` | `fl.ContentDialog`, `fl.InfoBar` | видалення, «збережено» |
| `choosePhoto`, `pickPhoto`, `PhotoDropTarget` | [photo_pickers.dart](../lib/core/widgets/photo_pickers.dart) | шторка «камера / галерея» → `image_picker` | системний діалог файлу; перетягування з Провідника (`desktop_drop`) | усі місця для фото |
| `FluentNoticeStack` | [notice_stack.dart](../lib/core/widgets/notice_stack.dart) | — (на Android один `SnackBar`) | стовпчик до 3 `fl.InfoBar` знизу справа | викликається з `showNotice` |
| `PhotoSlot` | [photo_slot.dart](../lib/core/widgets/photo_slot.dart) | кнопка «Add photo» | зона «Drag a photo here» | фото виїзду й улову у формі; стани з `PhotoUploadBloc`: порожньо / прогрес / мініатюра з Replace і Remove / помилка з Retry / «Saved on this device» |
| `CachedPhoto`, `showPhotoViewer` | [cached_photo.dart](../lib/core/widgets/cached_photo.dart), [photo_viewer.dart](../lib/core/widgets/photo_viewer.dart) | спільні | спільні | будь-яке фото з хмари: з диска через `PhotoCache` (працює офлайн); перегляд на весь екран |
| `TripCard` | [trip_card.dart](../lib/core/widgets/trip_card.dart) | спільний | спільний | головний, список |
| `InfoChip`, `WeatherChips`, `SyncBadge` | [info_chips.dart](../lib/core/widgets/info_chips.dart) | спільні | спільні | картки, деталі; `SyncBadge(status)` — Synced / Not synced yet / Offline |
| `StatRow`, `StatCard` | [stat_tile.dart](../lib/core/widgets/stat_tile.dart) | спільні | спільні | Summary, погода |
| `SectionHeader`, `EmptyState`, `AppDivider` | [section_header.dart](../lib/core/widgets/section_header.dart) | спільні | спільні | заголовки, порожні списки |
| `AppLogo`, `FishMark`, `FishIcon`, `UserAvatar`, `FishThumbnail`, `TripPhoto` | [brand.dart](../lib/core/widgets/brand.dart) | спільні | спільні | лого (рибка на гачку), іконка рибки для уловів, аватар, мініатюри |

«Спільні» віджети не мають окремих версій — вони зібрані з базових Flutter-віджетів
(`Container`, `Row`, `Text`…) і однаково виглядають на обох платформах.

---

## 5. Навігація

Кореневий екран — [`AuthGate`](../lib/app/auth_gate.dart). Це `BlocBuilder` над
`AuthBloc` (який слухає `AuthRepository.userChanges()`):

* `AuthStatus.unknown` (Firebase ще відновлює сеанс) → заставка (лого + індикатор);
* `unauthenticated` → `SignInScreen`;
* `authenticated` → `AppShell` (з ключем uid: інший акаунт — чистий стан оболонки).

**До входу:** з `SignInScreen` — `pushPage(...)` на реєстрацію чи відновлення
пароля, `Navigator.pop` — назад. Після успішного входу/реєстрації екран викликає
`context.returnToRoot()` (закриває реєстрацію, якщо вона була відкрита), а
`AuthGate` вже показує [`AppShell`](../lib/app/app_shell.dart).

**Вихід:** `returnToRoot()` + `AuthSignOutRequested` → `AuthGate` показує екран входу.
Кнопка «назад» ніколи не повертає між станами «увійшов / не увійшов».

`AppShell` має три розділи (`AppTab.home / trips / profile`). У **кожного розділу
свій вкладений `Navigator`**, тому коли відкриваєш деталі виїзду, нижня/бічна
панель лишається на екрані.

Хелпери з [app_routes.dart](../lib/app/app_routes.dart):

| Метод | Що робить |
|---|---|
| `context.pushPage(screen)` | відкрити сторінку всередині поточного розділу |
| `context.pushFullScreen(screen)` | на Android — поверх усього (без нижньої панелі; так відкривається форма), на Windows — як `pushPage` |
| `context.returnToRoot()` | закрити все до кореня (`AuthGate`) — після входу і перед виходом |
| `appRoute(builder)` | `MaterialPageRoute` на Android, `FluentPageRoute` на Windows |

Перемкнути розділ з екрана (наприклад, «See all» на Home → Trips):
`AppShellScope.maybeOf(context)?.selectTab(AppTab.trips)`.

**Windows-панель:** режим `compact` — завжди видно щонайменше колонку іконок.
На широкому вікні (≥ 840 px) панель стартує розгорнутою.
Користувач унизу панелі — `_UserPaneFooter` (власний елемент замість `PaneItem`,
бо Fluent обмежує іконки згорнутої панелі до 14 px).

**Windows-вікно (макет):** системний заголовок схований (`window_manager`, у `main.dart`),
замість нього свій — `WindowFrame` / `WindowTitleBar` ([window_frame.dart](../lib/app/window_frame.dart)):
лого, «Tunets», кнопки згорнути/розгорнути/закрити, тло «mica». Обгортає весь застосунок
через `FluentApp.builder`, тому є на всіх екранах. Лого в заголовку розгортає/згортає
підписи панелі: `AppShell` кладе свою дію в `WindowTitleBar.paneToggle`.
Сторінки лежать на світлішому шарі (`AppPalette.layer` = `scaffoldBackgroundColor`).
Сповіщення (`showNotice`) на Windows з'являються знизу справа стовпчиком до 3 штук
([notice_stack.dart](../lib/core/widgets/notice_stack.dart)): нове — знизу, найстаріше зникає,
кожне закривається саме через 4 с.

---

## 6. Тема, кольори, тексти

| Що | Файл | Примітка |
|---|---|---|
| Кольори (світла + темна) | [theme/app_colors.dart](../lib/core/theme/app_colors.dart) | `AppPalette.of(context)` — палітра **активної** теми (системна або вибрана в Profile → Appearance). Значення 1:1 з макета |
| Material-тема | [theme/material_theme.dart](../lib/core/theme/material_theme.dart) | кнопки, поля, навігація для Android |
| Fluent-тема | [theme/fluent_theme.dart](../lib/core/theme/fluent_theme.dart) | акцентний колір і колір панелі для Windows |
| Відступи, радіуси, розміри | [theme/app_spacing.dart](../lib/core/theme/app_spacing.dart) | крок 8 (4, 8, 12, 16, 24…) |
| Стилі тексту | [theme/app_text_styles.dart](../lib/core/theme/app_text_styles.dart) | `headline`, `title`, `subtitle`, `body`, `caption`… |
| Іконки | [theme/app_icons.dart](../lib/core/theme/app_icons.dart) | Material Symbols на Android, Fluent-іконки на Windows |
| Ширини екранів | [platform/platform_style.dart](../lib/core/platform/platform_style.dart) | `Breakpoints.compact = 600`, `expanded = 840` |
| Тексти | [strings/app_strings.dart](../lib/core/strings/app_strings.dart) | **усі** рядки UI тут, англійською |

Правило: у віджетах **не пишемо** кольори (`Color(0xFF...)`) і тексти напряму —
тільки `AppPalette.of(context).primary`, `AppStrings.signIn` тощо.

---

## 7. Стан застосунку (BLoC, ЛР5)

Керування станом — **лише `Bloc` з подіями й станами** (`flutter_bloc`, без Cubit).
Кожен блок — три файли: `xxx_bloc.dart` + `part` `xxx_event.dart`, `xxx_state.dart`.

| Блок | Де створюється | Події → стани | Хто читає |
|---|---|---|---|
| [`AuthBloc`](../lib/app/bloc/auth_bloc.dart) | над застосунком | `AuthSubscriptionRequested` (стежить за `userChanges()` через `emit.forEach`), `AuthSignOutRequested` → `AuthState{unknown/authenticated/unauthenticated, user}` | `AuthGate`, `context.currentUser` (Home, панель, профіль) |
| [`ThemeBloc`](../lib/app/bloc/theme_bloc.dart) | над застосунком | `ThemeModeChanged(mode)` → `ThemeState{mode}`; стартове значення і збереження — `SettingsRepository` | `TunetsApp` (`themeMode`), Profile → Appearance |
| [`TripsBloc`](../lib/features/trips/bloc/trips_bloc.dart) | над застосунком | `TripsUserChanged(uid)` / `TripsRequested` (підписка на `watchTrips` через `emit.forEach`, `restartable`), `TripDeleted(trip)` → `TripsState{initial/loading/success/failure, trips (новіші першими), error, isOffline, hasPendingWrites}` | Home, Trips, деталі, форма, бейдж |
| [`SpeciesBloc`](../lib/features/trips/bloc/species_bloc.dart) | над застосунком | `SpeciesRequested` → `SpeciesState{species, isLoading}` | рядки улову у формі |
| [`PhotoSyncBloc`](../lib/features/photos/bloc/photo_sync_bloc.dart) | над застосунком | `PhotoSyncUserChanged(uid)`, `PhotoSyncRequested` (мережа повернулась / таймер раз на хвилину) → `PhotoSyncState{waiting, isSyncing}` | бейдж синхронізації |
| [`CreateTripBloc`](../lib/features/trips/bloc/create_trip_bloc.dart) | у формі нового виїзду | `CreateTripRequested(trip)` → `TripCreateInitialState` / `TripCreatingState` / `TripCreateSuccessState(trip)` / `TripCreateErrorState(message)` | форма |
| [`UpdateTripBloc`](../lib/features/trips/bloc/update_trip_bloc.dart) | у формі редагування | `UpdateTripRequested(original, updated)` → `TripUpdatingState` / `TripUpdateSuccessState` / `TripUpdateErrorState`; після успіху видаляє прибрані фото | форма |
| [`PhotoUploadBloc`](../lib/features/photos/bloc/photo_upload_bloc.dart) | на кожне фото (форма, профіль) | `PhotoPicked(bytes)`, `PhotoUploadRetried`, `PhotoRemoved` → `PhotoEmpty` / `PhotoProcessing` / `PhotoUploading` / `PhotoUploaded(photo)` / `PhotoUploadFailure(message, canRetry)`; `close(discardDraft: true)` прибирає незбережені фото | `PhotoSlot`, профіль |
| [`ConditionsBloc`](../lib/features/home/bloc/conditions_bloc.dart) | над застосунком | `ConditionsRequested({force})` (`droppable`): координати → прогноз; копія молодша за годину не завантажується вдруге → `ConditionsState{initial/loading/ready/failure, conditions, isStale, failure}`; без мережі чи місця — копія з пристрою (`isStale`) | картка Fishing conditions |
| [`TripLocationBloc`](../lib/features/trips/bloc/trip_location_bloc.dart) | у формі виїзду | `TripLocationRequested({quiet})` (`quiet`: без запиту дозволу й без помилки — під час відкриття форми), `TripLocationCleared` → `TripLocationState{none/loading/found/error, location, failure}` (при помилці збережене раніше місце лишається) | «Fill weather», «Save» |
| [`WeatherBloc`](../lib/features/trips/bloc/weather_bloc.dart) | у формі виїзду | `WeatherRequested(location, dateTime)` (`restartable`) → `WeatherInitial` / `WeatherLoading` / `WeatherLoaded(weather)` / `WeatherError(message)` | «Fill weather», поля погоди |
| [`AuthFormBloc`](../lib/features/auth/bloc/auth_form_bloc.dart) | у кожному з S-1/S-2/S-3 | `SignInSubmitted`, `RegisterSubmitted`, `PasswordResetRequested` → `AuthFormState{initial/loading/success/failure, message}` | ці екрани |
| [`ProfileBloc`](../lib/features/profile/bloc/profile_bloc.dart) | у `ProfileScreen` | `ProfileStarted` (акаунт + `users/{uid}` наживо), `ProfileSaved(name, phone)`, `ProfilePhotoChanged(photo?)`, `ProfilePasswordChangeRequested` → `ProfileState{user, action, result}` | секції профілю |

**Де що лежить** — [app_providers.dart](../lib/app/app_providers.dart):
`MultiRepositoryProvider` (репозиторії й сервіси, `context.read<AuthRepository>()`) →
`MultiBlocProvider` (глобальні блоки: Auth, Theme, Trips, Species, PhotoSync, Conditions) → `_SessionSync` → `TunetsApp`.
Глобальні блоки стоять **над** `MaterialApp`/`FluentApp`, бо форма виїзду
(`pushFullScreen` на Android) і діалоги відкриваються в кореневому `Navigator`,
який є **сусідом** `AuthGate`, а не нащадком — блок нижче вони б не побачили.

`_SessionSync` — два слухачі. `AuthBloc`: при зміні uid — `TripsUserChanged(uid)`,
`PhotoSyncUserChanged(uid)`, `SpeciesRequested` і uid у звіти про помилки.
`TripsBloc`: коли `isOffline` змінюється з true на false (Firestore знову бачить
сервер — мережа повернулась), запускає `PhotoSyncRequested`, оновлює види риби і,
якщо прогноз на Home не завантажився через мережу, — `ConditionsRequested`.

**Ефемерний стан** лишається в `setState`: пошук і фільтр списку, вибраний виїзд,
значення відкритої форми, «посилання надіслано на …».

Як користуватися у віджетах:

```dart
context.read<CreateTripBloc>().add(CreateTripRequested(trip)); // надіслати подію
BlocBuilder<TripsBloc, TripsState>(builder: ...)          // перебудова за станом
context.select((TripsBloc b) => b.state.byId(id))         // лише потрібна частина
BlocListener<ProfileBloc, ProfileState>(listener: ...)    // одноразова дія (повідомлення)
```

---

## 8. Дані: Cloud Firestore, фото й офлайн (ЛР6)

**Firestore** (проєкт `tunets-ca0c8`, база `(default)`, Європа):

```
users/{uid}                  name, email, phone, photoUrl, photoPath, createdAt, updatedAt
users/{uid}/trips/{tripId}   dateTime (Timestamp), waterBody, weather{temperatureC,
                             pressureHpa, windDirection, windSpeed}, tackle[],
                             catches[{species, weightKg, count, photoUrl?, photoPath?}],
                             notes, photoUrl?, photoPath?, location? (GeoPoint),
                             createdAt, updatedAt
species/{id}                 name, order       (довідник, лише читання; заповнюється в консолі)
```

Правила — [firestore.rules](../firestore.rules) (вставити в Firebase Console →
Firestore → Rules → Publish): свої `users/{uid}` і `trips` бачить і змінює лише
власник, поля перевіряються (типи, довжини); `species` — читання для всіх, хто увійшов.

* [data/models](../lib/data/models) — `Trip` (`toFirestore` / `fromFirestore`, а також
  `toJson` / `fromJson` для файлу), `CatchEntry`, `Weather` (`compassPoints` для поля
  вітру), `StoredPhoto{url, path}` (фото в хмарі; `StoredPhoto.pending(path)` — фото,
  що чекає на пристрої), `UserProfile`.
* [trips_repository.dart](../lib/data/repositories/trips_repository.dart) —
  `TripsRepository`: `watchTrips(uid)` → `Stream<TripsSnapshot>` (список +
  `isFromCache`, `hasPendingWrites`), `addTrip`, `updateTrip`, `deleteTrip`,
  `replacePhoto`. `FirestoreTripsRepository` — основна реалізація;
  `LocalTripsRepository` (JSON-файл з ЛР5) лишилась як офлайн-варіант і для тестів.
  **Важливо:** Future запису Firestore завершується лише після відповіді сервера, а
  без мережі — ніколи, тому репозиторій запис не чекає (`_write`): зміна одразу є в
  локальній копії, помилку сервера отримує `onSyncError` → звіт про помилки.
* [profile_repository.dart](../lib/data/repositories/profile_repository.dart) —
  документ `users/{uid}`: телефон і фото (ім'я та email дублюються з Firebase Auth).
* [species_repository.dart](../lib/data/repositories/species_repository.dart) —
  `CachedSpeciesRepository`: колекція `species` + копія `species.json` на пристрої;
  офлайн без копії — порожній список і підказка у формі.
* **Фото** — Supabase Storage, публічний bucket `photos`, шляхи
  `users/<uid>/(catches|profile|trips)/<мс>.jpg`. Bucket і політики —
  [supabase/storage_policies.sql](../supabase/storage_policies.sql) (SQL Editor; можна
  запускати повторно). Ключ — публічний *publishable key*, доступ обмежують політики.
  * [photo_storage_repository.dart](../lib/data/repositories/photo_storage_repository.dart) —
    `SupabasePhotoStorageRepository.put(path, bytes)`: повторне завантаження того ж
    шляху не помилка; тайм-аут 25 с; `StorageFailure.isOffline` — немає мережі.
  * [offline_photo_storage.dart](../lib/data/repositories/offline_photo_storage.dart) —
    `OfflineFirstPhotoStorage`: без мережі фото пишеться в
    `<app support>/pending_photos/<той самий шлях>`, а запис отримує
    `pending:<шлях>`. `PhotoSyncBloc` потім вивантажує чергу й підміняє посилання
    (`replacePhoto` у виїздах і профілі). Чернетки, які нікуди не потрапили, видаляє
    через добу.
  * [photo_processor.dart](../lib/core/utils/photo_processor.dart) — перевірка
    (JPEG/PNG, до 5 МБ) і стиснення до 1600 px, JPEG 85 % (в ізоляті).
  * [photo_cache.dart](../lib/core/services/photo_cache.dart) — фото з хмари на диску
    (`photo_cache/<sha1 URL>.jpg`, завантаження через `dio`); `pending:`-фото — з черги.
* **Офлайн-режим Firestore** вмикається в [main.dart](../lib/main.dart)
  (`persistenceEnabled`, кеш без обмеження) до першого запиту: списки відкриваються
  з копії на пристрої, зміни офлайн стають у чергу й надсилаються самі.
* [settings_repository.dart](../lib/data/repositories/settings_repository.dart) —
  тема в `SharedPreferences` (ключ `theme_mode`).
* [auth_repository.dart](../lib/data/repositories/auth_repository.dart),
  [auth_failure.dart](../lib/data/repositories/auth_failure.dart) — як у ЛР4.

Блоки знають лише інтерфейси; у тестах — фейки з [test/fakes.dart](../test/fakes.dart)
і `fake_cloud_firestore`.

### Погода: Open-Meteo + геолокація (ЛР6, завдання 9)

Погоду беремо за **координатами пристрою**, а не за назвою водойми: геокодер не знає
сільських ставків, а GPS працює і без мережі. REST API — безкоштовний
[Open-Meteo](https://open-meteo.com) без ключа, запити через `dio`.

* [open_meteo_client.dart](../lib/data/remote/open_meteo_client.dart) — `OpenMeteoClient`:
  один `Dio` (тайм-аути 10 с, JSON) з `InterceptorsWrapper`: лог запитів і відповідей у
  debug, `DioException` → `WeatherFailure` з текстом для користувача
  (`isOffline` — немає мережі; для 400 — причина з `{"reason": …}`).
* [location_repository.dart](../lib/data/repositories/location_repository.dart) —
  `GeolocatorLocationRepository.currentLocation()`: служба увімкнена → дозвіл (запит) →
  `getCurrentPosition(accuracy: low, timeLimit: 15 с)`, інакше остання відома позиція.
  `LocationFailure(serviceDisabled / denied / deniedForever / unavailable)`;
  `openAppSettings()`, `openLocationSettings()`.
* [trip_location.dart](../lib/data/models/trip_location.dart) — `TripLocation`:
  зберігається 4 знаки (~10 м), у запит погоди йде `forWeather` — 2 знаки (~1 км,
  приватність); `mapUrl` — OpenStreetMap.
* [weather_repository.dart](../lib/data/repositories/weather_repository.dart) —
  `OpenMeteoWeatherRepository.weatherAt(location, dateTime)`: `/v1/forecast` (90 днів
  назад … 15 уперед) або `archive-api …/v1/archive` (старіші дати),
  `hourly=temperature_2m,surface_pressure,wind_speed_10m,wind_direction_10m`,
  `wind_speed_unit=ms`, `timezone=auto`; найближча година → `Weather`
  ([weather_api.dart](../lib/data/models/weather_api.dart), `HourlyWeather`).
* [conditions_repository.dart](../lib/data/repositories/conditions_repository.dart) —
  `CachedConditionsRepository`: `/v1/forecast` з `current=…`, `hourly=surface_pressure`,
  `daily=…sunrise,sunset…`, `past_days=1`, `forecast_days=3`. Сиру відповідь разом із
  місцем і часом пише в `<app support>/conditions.json`; `cached()` читає її назад.
* [fishing_conditions.dart](../lib/data/models/fishing_conditions.dart) —
  `FishingConditions.fromApi`: поточна погода, дні, `pressureTrend` (зміна тиску за
  останні 3 год і наступні 6 год з погодинних значень), `biteHint`:
  **poor** — вітер ≥ 9 м/с або тиск падає більше ніж на 4 гПа за 6 год;
  **good** — |Δp| ≤ 2 гПа за 6 год і вітер < 6 м/с; інакше **fair**.
  Коди WMO → `SkyKind` (ясно, хмарно, дощ…).

---

## 9. Firebase і сервіси (ЛР4)

| Функція | Android | Windows | Код |
|---|---|---|---|
| Вхід / реєстрація | Firebase Auth | Firebase Auth | [auth_repository.dart](../lib/data/repositories/auth_repository.dart) |
| Дані (ЛР6) | Cloud Firestore | Cloud Firestore | [trips_repository.dart](../lib/data/repositories/trips_repository.dart), [profile_repository.dart](../lib/data/repositories/profile_repository.dart) |
| Фото (ЛР6) | Supabase Storage | Supabase Storage | [photo_storage_repository.dart](../lib/data/repositories/photo_storage_repository.dart) |
| Погода (ЛР6) | Open-Meteo (REST, dio) | Open-Meteo (REST, dio) | [open_meteo_client.dart](../lib/data/remote/open_meteo_client.dart) |
| Місцезнаходження (ЛР6) | geolocator (наближене) | geolocator (служби розташування Windows) | [location_repository.dart](../lib/data/repositories/location_repository.dart) |
| Аналітика | Firebase Analytics | Aptabase | [analytics_service.dart](../lib/core/services/analytics_service.dart) |
| Звіти про помилки | Firebase Crashlytics | Sentry | [crash_reporter.dart](../lib/core/services/crash_reporter.dart) |

Firebase Analytics і Crashlytics не мають реалізації для Windows, тому там
використані аналоги. Реалізацію для платформи обирає [main.dart](../lib/main.dart),
а блоки й екрани отримують сервіси через `RepositoryProvider` (з ЛР5; раніше —
`AppServices`). Запити до Firebase і аналітику входу/реєстрації тепер робить
`AuthFormBloc`, екрани лише надсилають події:

```dart
context.read<AnalyticsService>().logScreen('sign_in');
context.read<CrashReporter>().recordError(error, stack, reason: 'sign_in');
```

* **Проєкт Firebase:** `tunets-ca0c8`, увімкнено лише Email/Password.
  Android app ID — `ua.lpnu.tunets`; Windows використовує конфігурацію вебзастосунку.
* **Переналаштування** (новий сервіс Firebase чи платформа):
  `flutterfire configure --platforms=android,windows` — оновить
  `lib/firebase_options.dart`, `android/app/google-services.json`, `firebase.json`.
* **Ключі** (Sentry DSN, Aptabase App Key, `SUPABASE_URL`, `SUPABASE_ANON_KEY`) лежать
  у `env.json` у корені проєкту. Файл **не в git**; шаблон —
  [env.example.json](../env.example.json). Без Sentry/Aptabase застосунок працює без
  аналітики на Windows, без Supabase — без завантаження фото («Photo storage isn't
  configured»). `SUPABASE_URL` — адреса проєкту `https://<id>.supabase.co`; якщо
  вставити адресу з `/rest/v1/`, застосунок сам відкине шлях.
* **Події аналітики:** `login`, `sign_up`, `screen_view` + власні з `AnalyticsEvents`
  (`password_reset_requested`, `profile_updated`, `profile_photo_changed`,
  `password_changed`, `sign_out`, `trip_created`, `trip_updated`,
  `trip_location_saved`, `weather_filled`, `conditions_loaded`). Email, паролі й
  координати в події не передаються.
* **Перевірка звітів** (лише в dev-збірці, ЛР7): Profile → Diagnostics → «Send test error» (нефатальна) або
  «Crash the app» (збій). Crashlytics надсилає звіт про збій **під час наступного
  запуску**, тож застосунок треба відкрити ще раз.
* **API-ключі у `firebase_options.dart`** — публічні клієнтські ключі Firebase, їх
  можна тримати в git (GitHub може показати попередження — це false positive).

---

## 10. Рецепти

**Додати новий екран:**
1. Створити файл у `features/<розділ>/`, клас `XxxScreen extends StatelessWidget`.
2. Обгорнути вміст в `AppPage(title: ..., body: ...)` — отримаєш правильний
   заголовок на обох платформах.
3. Будувати з віджетів `core/widgets` (`AppTextField`, `AppButton`, `AppCard`…).
4. Тексти — в `AppStrings`.
5. Відкрити: `context.pushPage(const XxxScreen())`.

**Додати новий спільний віджет з різним виглядом:**
1. Файл у `core/widgets/`.
2. У `build`: `return PlatformStyle.isFluent ? _buildFluent(context) : _buildMaterial(context);`
3. Два методи з позначками `// ===== Android (Material 3) =====` та
   `// ===== Windows (Fluent) =====`.

**Подивитися Windows-вигляд у тесті:** див. [test/widget_test.dart](../test/widget_test.dart) —
там `debugDefaultTargetPlatformOverride = TargetPlatform.windows`.

**Додати форму з валідацією:**
1. `StatefulWidget`, у стані `final _formKey = GlobalKey<FormState>();` (не в `build`).
2. `Form(key: _formKey, autovalidateMode: AutovalidateMode.onUserInteractionIfError, ...)`.
3. Поля `AppTextField` / `PasswordField` з `validator:` — правила з
   [validators.dart](../lib/core/utils/validators.dart).
4. На кнопці: `if (_loading || !_formKey.currentState!.validate()) return;`, далі
   `setState(() => _loading = true)` і виклик репозиторію в `try / on AuthFailure / finally`.

---

## 11. Запуск

Перший раз: скопіювати `env.example.json` → `env.json` і вписати ключі Sentry,
Aptabase і Supabase. Для Windows-збірки з плагінами потрібен **режим розробника** Windows
(Settings → System → For developers → Developer Mode).

**Місцезнаходження** (картка Fishing conditions, місце виїзду):
* Windows — Settings → Privacy & security → **Location**: увімкнути «Location services»
  і «Let desktop apps access your location». Без цього картка пише, де це ввімкнути.
* Android — при першому відкритті Home система питає дозвіл (*приблизне*
  місцезнаходження, `ACCESS_COARSE_LOCATION`). Відхилили назавжди — кнопка
  «Open settings» відкриває налаштування застосунку.
* Після зміни [firestore.rules](../firestore.rules) (поле `location`) їх треба знову
  опублікувати в Firebase Console, інакше сервер відхилить виїзд з координатами.

Кожна команда отримує **два** файли: середовище (`env/dev.json` або `env/prod.json`,
див. розділ 12) і ключі (`env.json`). На Android ще й `--flavor`.

```bash
# Windows
flutter run -d windows --dart-define-from-file=env/dev.json  --dart-define-from-file=env.json
flutter run -d windows --dart-define-from-file=env/prod.json --dart-define-from-file=env.json
# Android
flutter run --flavor dev --dart-define-from-file=env/dev.json --dart-define-from-file=env.json
flutter build apk --release --flavor prod --dart-define-from-file=env/prod.json --dart-define-from-file=env.json
# Перевірки (те саме робить CI)
flutter analyze
flutter test                       # тести (Firebase не потрібен)
```

У VS Code ті самі варіанти є в Run and Debug ([.vscode/launch.json](../.vscode/launch.json)).

**Телефон через Wi-Fi** (USB-налагодження на цьому ПК не працює — Windows ставить
на телефон MTP-драйвер):

1. На телефоні: Параметри розробника → **Налагодження через Wi-Fi** → увімкнути.
   На Samsung спершу вимкнути **Автоблокування** (Auto Blocker), інакше телефон
   відхиляє з'єднання.
2. Перший раз — спарувати: «Підключати пристрій за допомогою коду підключення»,
   **не виходячи з цього вікна** надрукувати на ПК:
   `adb pair <IP:порт з вікна> <6-значний код>`.
   (Якщо перемкнутися в інший застосунок, вікно закривається і пара не створюється.)
3. Підключитися: `adb mdns services` покаже актуальний порт, далі
   `adb connect <IP:порт>`. Порт змінюється після кожного перемикання.
4. Встановити: `adb install -r build/app/outputs/flutter-apk/app-prod-release.apk`
   (або `flutter run -d <IP:порт>` з hot reload).

Режим налагодження Firebase Analytics (події одразу в DebugView):
`adb shell setprop debug.firebase.analytics.app ua.lpnu.tunets`.

Мінімальна версія Android — 10 (minSdk 29). У `android/gradle.properties` вимкнено
інкрементальну компіляцію Kotlin (`kotlin.incremental=false`): проєкт на диску D:,
а кеш пакетів на C:, і кеш Kotlin через це ламається.

**Збірка Windows:** перша збірка завантажує Firebase C++ SDK (~1 ГБ архів у
`build/windows/x64`), тому без потреби не робіть `flutter clean`. Не запускайте
`flutter test` паралельно зі збіркою — тести перегенеровують
`windows/flutter/ephemeral`, і збірка падає з «Cannot open source file …
cpp_client_wrapper» (просто запустити збірку ще раз).

---

## 12. Середовища dev / prod і CI/CD (ЛР7)

Покрокове налаштування Firebase і GitHub — у [LR7-SETUP.md](LR7-SETUP.md).

### Середовища

Один код, дві конфігурації. Обирається командою запуску, код не редагується.

| | dev | prod |
|---|---|---|
| Файл (обидві платформи) | [env/dev.json](../env/dev.json) | [env/prod.json](../env/prod.json) |
| Android flavor | `dev`: `ua.lpnu.tunets.dev`, «Tunets Dev», помаранчева іконка, `1.0.0-dev` | `prod`: `ua.lpnu.tunets`, «Tunets» |
| Стрічка «DEV» | є | немає |
| Логи BLoC у консолі | так | ні |
| Аналітика | вимкнена | увімкнена |
| Profile → Diagnostics (тестова помилка, «Crash the app») | є | немає |

* **Dart:** [app_config.dart](../lib/core/config/app_config.dart) читає `APP_ENV`, `APP_NAME`,
  `ENABLE_LOGGING`, `ENABLE_ANALYTICS`, `SHOW_DIAGNOSTICS` через `String.fromEnvironment` (їх задає
  `--dart-define-from-file`). Якщо `APP_ENV` не задано, середовище береться з Android flavor
  (`appFlavor`), а без нього це prod. `main.dart` створює `AppConfig` і передає його в
  `AppProviders`. Звідти його бачать віджети: `context.read<AppConfig>()`.
* **Що читає конфіг:** назва в `MaterialApp`/`FluentApp` і в заголовку вікна,
  `EnvBanner` у [tunets_app.dart](../lib/app/tunets_app.dart),
  [LogBlocObserver](../lib/app/bloc/log_bloc_observer.dart), вибір
  `NoopAnalyticsService` у `main.dart`, розділ Profile → Diagnostics (лише dev).
* **Android:** `productFlavors` у [build.gradle.kts](../android/app/build.gradle.kts).
  Назву під іконкою задає `resValue("string", "app_name", …)`, маніфест бере
  `@string/app_name`. Іконка dev лежить у `android/app/src/dev/res`
  (генерація: [tool/make_dev_icon.dart](../tool/make_dev_icon.dart), потім
  `dart run flutter_launcher_icons -f flutter_launcher_icons-dev.yaml`).
* **Firebase:** один проєкт для обох. У `google-services.json` два клієнти (по одному на
  applicationId), тому на Android `Firebase.initializeApp()` викликається без `options`:
  кожен flavor бере свій запис. Windows, як і раніше, використовує `firebase_options.dart`.
* **`default-flavor: prod`** у `pubspec.yaml`: без `--flavor` Android збирає prod.
  Flutter 3.47 підтримує flavors і на Windows, тому exe лежить у
  `build/windows/x64/<flavor>/runner/Release` (без `--flavor` це `prod`; середовище все одно
  визначає `APP_ENV` з env-файлу). CI передає `--flavor` і для Windows.
* **Підпис:** release-збірки підписуються ключем з `android/key.properties` (не в git).
  Якщо файлу немає, використовується debug-ключ.
* **Секрети** (`env.json`, keystore, сервісний акаунт) у репозиторії не лежать. Файли
  `env/*.json` містять лише несекретні прапорці. Ключ Supabase anon і ключі
  `firebase_options.dart` теж потрапляють у збірку, тож захищеними вони не є. Доступ
  обмежують правила Firestore і Storage Policies, а не схованість ключа.

### CI/CD — [.github/workflows/ci.yml](../.github/workflows/ci.yml)

```
push у main ─┐                    ┌─ Android APK (dev) ─→ Artifacts + Firebase App Distribution
tag v*.*.* ──┼─ Analyze and test ─┤
manual run ──┘   (pub get,        └─ Windows app (dev) ─→ Artifacts
PR → main ───── analyze, test)       (на тег: prod) ──────→ GitHub Release (zip + APK)
```

* Середовище: тег `v*.*.*` дає prod, ручний запуск — вибране, інакше dev (змінна `APP_ENV`).
* `android` і `windows` мають `needs: check`: якщо `flutter analyze` або тести
  впали, нічого не збирається. PR тільки перевіряється.
* `--build-number=${{ github.run_number }}`: кожна збірка має новий versionCode, тож
  App Tester ставить її як оновлення.
* Flutter закріплений на версії 3.47.9 (`FLUTTER_VERSION`), як на ПК.
* Секрети (`ENV_JSON`, `FIREBASE_SERVICE_ACCOUNT`, `ANDROID_KEYSTORE_*`) записуються у файли
  на runner-і і в лог не потрапляють. Змінні (`FIREBASE_APP_ID_*`, `TESTER_GROUPS`)
  відкриті. Якщо чогось бракує, крок пропускається з попередженням, а не падає.
