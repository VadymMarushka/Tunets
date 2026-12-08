# ЛР7 — налаштування середовищ і CI/CD: покрокова інструкція

Що вже зроблено в коді:

| Що | Де |
|---|---|
| Конфігурації dev / prod (Dart) | `env/dev.json`, `env/prod.json`, `lib/core/config/app_config.dart` |
| Android flavors `dev` / `prod` | `android/app/build.gradle.kts` (`productFlavors`) |
| Іконка dev (помаранчева) | `android/app/src/dev/res`, `flutter_launcher_icons-dev.yaml` |
| Ключ підпису з `key.properties` | `android/app/build.gradle.kts` (`signingConfigs`) |
| Workflow GitHub Actions | `.github/workflows/ci.yml` |

Нижче — що треба зробити **руками** в Firebase і на GitHub (≈ 30 хв), а також команди запуску.

---

## 0. Запуск локально (перевірка завдання 1)

`env.json` (ключі Sentry/Aptabase/Supabase) — як і раніше, лежить тільки у тебе.
Другим файлом передається середовище:

```powershell
# Windows
flutter run -d windows --dart-define-from-file=env/dev.json  --dart-define-from-file=env.json
flutter run -d windows --dart-define-from-file=env/prod.json --dart-define-from-file=env.json

# Android (телефон через Wi‑Fi adb)
flutter run --flavor dev  --dart-define-from-file=env/dev.json  --dart-define-from-file=env.json
flutter run --flavor prod --dart-define-from-file=env/prod.json --dart-define-from-file=env.json

# APK
flutter build apk --release --flavor dev  --dart-define-from-file=env/dev.json  --dart-define-from-file=env.json
```

У VS Code те саме є в меню Run and Debug: «Tunets dev (Windows)», «Tunets prod (Android)» тощо.

Чим відрізняються:

| Параметр | dev | prod |
|---|---|---|
| `APP_ENV` | `dev` | `prod` |
| `APP_NAME` (заголовок вікна, назва в перемикачі задач) | Tunets Dev | Tunets |
| `ENABLE_LOGGING` (переходи BLoC у консолі) | `true` | `false` |
| `ENABLE_ANALYTICS` (Firebase Analytics / Aptabase) | `false` | `true` |
| Стрічка «DEV» у куті екрана | є | немає |
| `SHOW_DIAGNOSTICS`: Profile → Diagnostics (Environment, «Send test error», «Crash the app») | `true` | `false` (розділу немає) |
| Android: applicationId | `ua.lpnu.tunets.dev` | `ua.lpnu.tunets` |
| Android: назва під іконкою / іконка | Tunets Dev / помаранчева | Tunets / бірюзова |
| Android: versionName | `1.0.0-dev` | `1.0.0` |

> Якщо не передати жодного файлу й flavor, застосунок працює як prod.
> Якщо передати тільки `--flavor dev` (без env-файлу), Android усе одно буде dev: середовище береться з flavor.
> Без `--flavor` Android збирає prod (`default-flavor: prod` у `pubspec.yaml`), тож простий `flutter run` працює як раніше.

---

## 1. Firebase: друга Android-програма для dev

Dev має інший applicationId (`ua.lpnu.tunets.dev`), тому Firebase має про нього знати.
**Поки цього не зроблено, `--flavor dev` не збереться** (помилка `No matching client found for package name 'ua.lpnu.tunets.dev'`).

1. <https://console.firebase.google.com> → проєкт **tunets** → ⚙ **Project settings** → вкладка **General**.
2. Внизу, у **Your apps** → **Add app** → значок **Android**.
3. Android package name: `ua.lpnu.tunets.dev`; App nickname: `Tunets Dev`. SHA-1 не потрібен (вхід — email + пароль). **Register app**.
4. **Download google-services.json** → заміни ним `D:\source\Tunets\android\app\google-services.json`.
   У новому файлі тепер два записи `client` — для `ua.lpnu.tunets` і `ua.lpnu.tunets.dev`. Далі (Add SDK) просто **Next → Continue to console**.
5. Там же в **Your apps** запиши **App ID** обох Android-програм (вигляд `1:48257102305:android:…`). Вони знадобляться в кроці 5:
   - Tunets (prod): `1:48257102305:android:30fd38aac6cfb7dfaaa2a0`
   - Tunets Dev: *(новий, скопіюй з консолі)*

Скажи мені, коли файл замінено: я закомічу його й перевірю збірку dev.

## 2. Firebase App Distribution: тестери

1. Firebase console → ліве меню **Run** (або **Release & Monitor**) → **App Distribution**.
2. Угорі у випадаючому списку вибери **Tunets Dev (android)** → **Get started**. Те саме для **Tunets (android)**.
3. Вкладка **Testers & Groups** → **Add group** → назва `testers` (ID групи має бути саме `testers`).
4. У групу додай свій email (той, що на телефоні), за бажанням — одногрупників.

Після першого релізу тестерам прийде лист «You've been invited to test Tunets Dev». На телефоні: відкрити лист → **Get started** → увійти тим самим Google-акаунтом → встановити застосунок **App Tester**. Через нього потім ставляться всі нові збірки.

## 3. Сервісний акаунт для GitHub (доступ до App Distribution)

GitHub потрібен «робот-користувач» Firebase, який може тільки завантажувати збірки.

1. Firebase console → ⚙ **Project settings** → вкладка **Service accounts** → посилання **Manage service account permissions** (відкриє Google Cloud Console, проєкт `tunets-ca0c8`).
2. **+ Create service account**:
   - Name: `github-ci` → **Create and continue**;
   - Role: введи в пошуку **Firebase App Distribution Admin** → **Continue** → **Done**.
3. Відкрий створений `github-ci@tunets-ca0c8.iam.gserviceaccount.com` → вкладка **Keys** → **Add key → Create new key → JSON → Create**. Завантажиться файл `tunets-ca0c8-xxxx.json`.
4. Цей файл — **секрет**: не клади його в репозиторій, після кроку 5 можна видалити з диска.

> Якщо Google пише «Service account key creation is disabled», значить для акаунта діє політика організації `iam.disableServiceAccountKeyCreation`. На особистому Gmail такого зазвичай немає. Якщо таки з'явилось — напиши мені.

## 4. Ключ підпису Android (keystore)

Щоб кожна збірка з CI мала **той самий** підпис (інакше нову версію не поставиш поверх старої).

```powershell
mkdir D:\keys
& "D:\software\Android Studio\jbr\bin\keytool.exe" -genkey -v `
  -keystore D:\keys\tunets-upload.jks -storetype JKS `
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Пароль сховища придумай і запиши (той самий підійде як пароль ключа). На питання про ім'я/організацію можна відповідати будь-що, в кінці `yes`.

Щоб локальні release-збірки теж підписувались цим ключем, створи `D:\source\Tunets\android\key.properties` (він у `.gitignore`):

```properties
storeFile=D:/keys/tunets-upload.jks
storePassword=<пароль>
keyAlias=upload
keyPassword=<пароль>
```

> ⚠ Prod-застосунок на телефоні зараз підписаний debug-ключем. Перший prod-APK з новим ключем не встановиться поверх: старий треба видалити. Дані не пропадуть, вони у Firestore; втратяться лише фото, зроблені офлайн і ще не вивантажені.

Не губи `.jks` і пароль: без них не випустиш оновлення з тим самим підписом. Зроби копію файлу, наприклад на Google Drive.

## 5. GitHub: Secrets і Variables

<https://github.com/VadymMarushka/Tunets> → **Settings** → **Secrets and variables** → **Actions**.

**Secrets** — приховані значення, в логах замінюються на `***` (вкладка *Secrets* → **New repository secret**):

| Name | Значення | Як скопіювати (PowerShell) |
|---|---|---|
| `ENV_JSON` | увесь вміст `env.json` | команда 1 нижче |
| `FIREBASE_SERVICE_ACCOUNT` | увесь JSON із кроку 3 | команда 2 нижче |
| `ANDROID_KEYSTORE_BASE64` | keystore у base64 | команда 3 нижче |
| `ANDROID_KEYSTORE_PASSWORD` | пароль сховища | |
| `ANDROID_KEY_ALIAS` | `upload` | |
| `ANDROID_KEY_PASSWORD` | пароль ключа | |

Команди копіюють значення в буфер обміну, далі Ctrl+V у полі Secret:

```powershell
# 1. ENV_JSON
Get-Content "D:\source\Tunets\env.json" -Raw | Set-Clipboard
# 2. FIREBASE_SERVICE_ACCOUNT (файл ключа з кроку 3, у Downloads)
Get-Content "C:\Users\Hp\Downloads\tunets-ca0c8-140f04fdd3c7.json" -Raw | Set-Clipboard
# 3. ANDROID_KEYSTORE_BASE64
[Convert]::ToBase64String([IO.File]::ReadAllBytes("D:\keys\tunets-upload.jks")) | Set-Clipboard
```

**Variables** — не секретні налаштування, видно в логах (вкладка *Variables* → **New repository variable**):

| Name | Значення |
|---|---|
| `FIREBASE_APP_ID_DEV` | `1:48257102305:android:9c5020163764251aaaa2a0` |
| `FIREBASE_APP_ID_PROD` | `1:48257102305:android:30fd38aac6cfb7dfaaa2a0` |
| `TESTER_GROUPS` | `testers` |

> Workflow не впаде, якщо чогось бракує: без `ENV_JSON` збере застосунок без ключів сервісів, без keystore підпише debug-ключем, без сервісного акаунта пропустить App Distribution. Кожен такий випадок позначається жовтим попередженням (warning) на сторінці запуску.

## 6. Перший запуск (dev)

Коли гілку `lr7-ci-cd` буде злито в `main` і запушено:

1. GitHub → вкладка **Actions** → запуск **CI/CD** для твого коміту.
2. Граф: `Analyze and test` → паралельно `Android APK` і `Windows app`. Чекаємо, поки все стане зеленим (≈ 10–15 хв, наступні запуски швидші завдяки кешу).
3. Унизу сторінки запуску, в **Artifacts**: `tunets-android-dev` (APK) і `tunets-windows-dev` (папка з exe).
4. На телефон приходить лист / сповіщення App Tester → встановити **Tunets Dev**. Вона стане поруч зі звичайною Tunets.
5. Firebase console → App Distribution → **Releases**: реліз `1.0.0-dev (N)` з нотаткою «dev build #N (…): <повідомлення коміту>».

Ручний запуск з вибором середовища: **Actions → CI/CD → Run workflow** → environment `dev` / `prod`.

## 7. Prod-реліз (тег)

```powershell
git tag v1.0.0
git push origin v1.0.0
```

Запуск збирає **prod**: APK іде в App Distribution (програма «Tunets»), а job **GitHub Release** створює сторінку **Releases → v1.0.0** з `Tunets-windows-v1.0.0.zip` і `tunets-prod-N.apk`. Це постійне посилання для завантаження (артефакти Actions видаляються через 90 днів).

## 8. Скріншоти для звіту

1. `build.gradle.kts`: блок `productFlavors`; `env/dev.json` і `env/prod.json`.
2. Телефон: дві іконки поруч (бірюзова Tunets і помаранчева Tunets Dev).
3. Android dev зі стрічкою DEV і prod без неї; Profile: у dev є розділ Diagnostics, у prod його немає.
4. Windows dev («Tunets Dev» у заголовку + стрічка) і prod.
5. Консоль `flutter run` dev: рядки `[bloc] …`.
6. GitHub → Settings → Secrets (тільки назви, значень там не видно) і Variables.
7. Actions: граф запуску з зеленими jobs; розгорнуті кроки `flutter analyze` / `flutter test`.
8. Artifacts унизу сторінки запуску.
9. Firebase App Distribution → Releases; лист тестеру / App Tester на телефоні.
10. GitHub Releases → v1.0.0.
11. (Додатково) PR з навмисно зламаним тестом: `Analyze and test` червоний, збирання не запускалось.

## Якщо щось впало

| Повідомлення | Причина / що робити |
|---|---|
| `No matching client found for package name 'ua.lpnu.tunets.dev'` | Не зроблено крок 1 (або не закомічено новий `google-services.json`). |
| `flutter analyze` / `flutter test` червоні | Знайти помилку в лозі кроку і виправити код. Збирання навмисно не почнеться. |
| App Distribution: `403` / `permission denied` | Сервісному акаунту не дано роль *Firebase App Distribution Admin* (крок 3.2). |
| App Distribution: `failed to fetch app information` | Неправильний `FIREBASE_APP_ID_*` або не натиснуто **Get started** для цієї програми (крок 2.2). |
| `Keystore was tampered with, or password was incorrect` | Неправильний `ANDROID_KEYSTORE_PASSWORD`, або base64 скопійовано не повністю. |
| Тестеру не приходить лист | Email не в групі `testers`, або група має інший ID (див. Testers & Groups). |
