# Plan: Home glow-up (after weather from geolocation)

## Context
The Windows Home (1920 px) looks cluttered and empty at the same time:
- the **Fishing conditions** card shows the pressure three times (a chip, a
  trend chip and a caption line), plus a bite banner, boxed day tiles and
  sunrise/sunset. That's 7 blocks where 2–3 would do;
- a **trip card** stretches to about 1000 px for one trip with one catch, in
  three rows of mostly empty space.

User decisions (2026-12-01):
- Weather card: **compact + days**: two lines for now, then one thin row with
  the next 3 days and no boxed tiles.
- Summary card: **keep as is** (it's in the LR2 mockup, which the teacher
  compares against).
- Trips on Home: **compact rows**.
- Scope: **Home only**. The Trips screen keeps `TripCard`; the form and
  details screen stay unchanged.

## 1. Fishing conditions card (`lib/features/home/conditions_card.dart`)
Target:
```
┌ Fishing conditions ──────────── ⟳ ┐
│ ☀ −8°C  995 hPa →  SW 2 m/s        │
│ ● Good bite          Updated 20:05 │
│ ────────────────────────────────── │
│  Today      Tomorrow     Thu       │
│ ☁ −3°/−10°  ☁ 1°/−8°   💧 1°/−7°   │
└────────────────────────────────────┘
```
- **Line 1:** sky icon (24 px), temperature (subtitle weight), pressure with
  a small trend arrow and wind, all as plain text (`secondary` style). No
  chips. Tooltip on the pressure: "−1 hPa in 3 h · −1 hPa next 6 h". On
  Android a long-press shows the same tooltip.
- **Line 2:** a coloured dot (success / warning / error) with "Good bite" /
  "Fair bite" / "Poor bite"; the reason goes in a tooltip. "Updated 20:05" /
  "Offline · updated …" is right-aligned as a caption, amber when stale.
- **Days:** a thin divider, then 3 equal columns (`Expanded`) with no
  background, each with the day name (caption) and the sky icon plus
  max/min. The daily wind is dropped.
- **Removed:** the sunrise/sunset row, the "Pressure: … in 3 h" caption, the
  pressure/trend/wind chips and the boxed bite banner.
- Problem states (location off / denied / offline without a copy) stay as
  they are.
- The model (`FishingConditions`) and the blocs don't change. The sunrise
  and sunset data stay in the model, they're just not shown.

## 2. Recent trips on Home: compact rows
New widget `_RecentTripRow` in `home_screen.dart`. It's Home-only, so
`TripCard` stays as it is for the Trips screen.
```
┌──────────────────────────────────────────────────────────┐
│ [img] Lake Svitiaz                        Carp 1.5 kg  › │
│       Thu, 26 Nov · 16:51          14°C · 1016 hPa       │
├──────────────────────────────────────────────────────────┤
│ [img] Shatsk Pond                     3 fish · 2.1 kg  › │
│       Mon, 21 Sep · 06:30           9°C · 998 hPa        │
└──────────────────────────────────────────────────────────┘
```
- One `AppCard` (padding 0) holding all 3 rows, separated by
  `AppDivider`s, so it reads as a list group rather than 3 separate tiles.
- Each row:
  - a 40 px thumbnail (`FishThumbnail` with the cover photo);
  - the water body (`bodyStrong`) over the date (`caption`);
  - on the right, the catch summary: a single catch shows
    "<species> <kg>", several show "N fish · X kg", none shows "No catch";
  - under it, the weather as one caption: "14°C · 1016 hPa".
- The whole row is tappable: Fluent hover/pressed highlight on Windows, ink
  on Android. It opens the trip details as before.
- The row height comes to about 56–60 px, against about 150 px now.
- The empty state ("No trips yet") is unchanged.

## 3. Layout
- Wide Windows: no change in structure. Left is "Recent trips" (now
  compact), right is a 300 px column with the conditions card over the
  Summary.
- Narrow (Android / narrow window): greeting → sync badge → conditions card
  → recent trips.

## 4. Tests
- `widget_test.dart`:
  - "Good bite · Steady pressure, light wind" becomes "Good bite" (the
    reason moves to a tooltip);
  - "Today" and "Tomorrow" are still on screen;
  - recent trips on Home are found by water body name, not by `TripCard`;
  - no overflow at 412×915, 560×800 and 1366×768.
- Run `flutter analyze` and `flutter test` before the Windows build, never
  at the same time.

## 5. Docs and report
- `docs/GUIDE.md` (home_screen bullet): the compact conditions card with no
  sunrise/sunset, and compact recent-trip rows.
- The report section 9 paragraph that lists the card contents: remove
  "схід і захід сонця" from the card description (the forecast still
  requests it). Do this with the same generator approach as before: back up
  first and edit only `document.xml`.
- Fig. 7 (the Home card) should be screenshotted **after** this redesign.

## Verification
1. Windows at 1920×1080 and in a narrow window: compare screenshots with the
   ones from 2026-12-01.
2. Phone (APK): Home with the conditions card and compact rows; the bite and
   pressure tooltips on long-press.
3. Commit on the same branch `weather-geolocation`. Merge and push only after
   the user confirms.
