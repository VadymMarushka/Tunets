import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/platform/platform_style.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/progress.dart';
import '../../core/widgets/section_header.dart';
import '../../data/models/fishing_conditions.dart';
import '../../data/models/weather_api.dart';
import '../../data/remote/open_meteo_client.dart';
import '../../data/repositories/location_repository.dart';
import 'bloc/conditions_bloc.dart';

/// Home "Fishing conditions" (LR6, task 9): the weather where the user is
/// now and for the next days, with what matters for fishing — pressure
/// and its trend, wind, a bite hint, sunrise and sunset.
///
/// Shows the copy kept on the device when there's no network (at the
/// water), labelled with the time it was downloaded.
class ConditionsCard extends StatefulWidget {
  const ConditionsCard({super.key, this.now});

  /// The clock (tests).
  final DateTime Function()? now;

  @override
  State<ConditionsCard> createState() => _ConditionsCardState();
}

class _ConditionsCardState extends State<ConditionsCard> {
  @override
  void initState() {
    super.initState();
    // Downloads only when the copy is older than an hour (or missing).
    context.read<ConditionsBloc>().add(const ConditionsRequested());
  }

  void _refresh() => context.read<ConditionsBloc>().add(
    const ConditionsRequested(force: true),
  );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ConditionsBloc>().state;
    final now = (widget.now ?? DateTime.now)();
    final conditions = state.conditions;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.fishingConditions,
                  style: AppTextStyles.subtitle(context),
                ),
              ),
              if (state.isLoading)
                const SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(child: AppProgressIndicator(size: 16)),
                )
              else
                AppIconButton(
                  icon: AppIcons.retry,
                  tooltip: AppStrings.refresh,
                  onPressed: _refresh,
                ),
            ],
          ),
          if (conditions != null) ...[
            const SizedBox(height: AppSpacing.xs),
            _Conditions(
              conditions: conditions,
              now: now,
              status: _status(state, conditions, now),
              stale: state.isStale,
            ),
          ],
          if (state.failure case final failure?
              when conditions == null || failure is LocationFailure) ...[
            const SizedBox(height: AppSpacing.s),
            _Problem(failure: failure, onRetry: _refresh),
          ] else if (conditions == null) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              AppStrings.conditionsLoading,
              style: AppTextStyles.secondary(context),
            ),
          ],
        ],
      ),
    );
  }

  static String _status(
    ConditionsState state,
    FishingConditions conditions,
    DateTime now,
  ) {
    final when = Formatters.updatedWhen(conditions.fetchedAt, now);
    if (!state.isStale) return AppStrings.updatedAt(when);
    final offline = switch (state.failure) {
      WeatherFailure(:final isOffline) => isOffline,
      _ => false,
    };
    return offline
        ? AppStrings.offlineUpdatedAt(when)
        : AppStrings.notUpdatedAt(when);
  }
}

/// Two lines for now — weather, then the bite hint with the update time —
/// and a thin row with the next days. Details (the pressure change, why
/// the bite is so) are in tooltips (long-press on Android).
class _Conditions extends StatelessWidget {
  const _Conditions({
    required this.conditions,
    required this.now,
    required this.status,
    required this.stale,
  });

  final FishingConditions conditions;
  final DateTime now;

  /// "Updated at 20:05" / "Offline · updated …".
  final String status;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final current = conditions.current;
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Now: three small tiles — temperature, pressure (with its
        // trend), wind.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Reading(
                icon: skyIcon(current.sky),
                value: '${current.temperatureC.round()}°C',
                label: skyLabel(current.sky),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(child: _pressure(context)),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: _Reading(
                icon: AppIcons.wind,
                value: '${current.windSpeed.round()} m/s',
                label:
                    '${AppStrings.wind} '
                    '${HourlyWeather.compassPoint(current.windDirectionDeg)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        // The bite hint, and how fresh all this is.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _Bite(hint: conditions.biteHint, reason: conditions.biteReason),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                status,
                textAlign: TextAlign.end,
                maxLines: 2,
                style: AppTextStyles.caption(context)
                    .copyWith(color: stale ? palette.warning : null),
              ),
            ),
          ],
        ),
        const AppDivider(spacing: AppSpacing.l),
        // The next days.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final d in conditions.daysFrom(now))
              Expanded(
                child: _Day(day: d, now: now),
              ),
          ],
        ),
      ],
    );
  }

  /// "995 hPa" with a trend arrow; the change over the last 3 and next
  /// 6 hours in a tooltip.
  Widget _pressure(BuildContext context) {
    final trend = conditions.pressureTrend;
    final last3h = trend.last3h;
    final changes = [
      if (last3h != null) AppStrings.pressureLast3h(Formatters.signed(last3h)),
      if (trend.next6h case final next?)
        AppStrings.pressureNext6h(Formatters.signed(next)),
    ];
    final (arrow, label) = switch (last3h) {
      null => (null, AppStrings.pressure),
      > 1 => (AppIcons.trendUp, AppStrings.pressureRising),
      < -1 => (AppIcons.trendDown, AppStrings.pressureFalling),
      _ => (AppIcons.trendFlat, AppStrings.pressureSteady),
    };
    return Tooltip(
      message: [label, ...changes].join('\n'),
      child: _Reading(
        icon: AppIcons.pressure,
        value: '${conditions.current.pressureHpa.round()} hPa',
        label: AppStrings.pressure,
        arrow: arrow,
      ),
    );
  }
}

/// A small tile: icon, value, caption (like the weather tiles of a trip).
class _Reading extends StatelessWidget {
  const _Reading({
    required this.icon,
    required this.value,
    required this.label,
    this.arrow,
  });

  final IconData icon;
  final String value;
  final String label;

  /// Trend arrow after the value (pressure).
  final IconData? arrow;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s),
      decoration: BoxDecoration(
        color: palette.surface2,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: palette.primary),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value, style: AppTextStyles.bodyStrong(context)),
                if (arrow != null) ...[
                  const SizedBox(width: 2),
                  Icon(arrow, size: 14, color: palette.secondaryText),
                ],
              ],
            ),
          ),
          Text(
            label,
            style: AppTextStyles.caption(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// A coloured dot and "Good bite"; why — in the tooltip.
class _Bite extends StatelessWidget {
  const _Bite({required this.hint, required this.reason});

  final BiteHint hint;
  final BiteReason reason;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final (color, label) = switch (hint) {
      BiteHint.good => (palette.success, AppStrings.biteGood),
      BiteHint.fair => (palette.warning, AppStrings.biteFair),
      BiteHint.poor => (palette.error, AppStrings.bitePoor),
    };
    final why = switch (reason) {
      BiteReason.stable => AppStrings.biteStable,
      BiteReason.pressureFalling => AppStrings.bitePressureFalling,
      BiteReason.strongWind => AppStrings.biteStrongWind,
      BiteReason.changing => AppStrings.biteChanging,
    };
    return Tooltip(
      message: why,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.s),
          Text(label, style: AppTextStyles.bodyStrong(context)),
        ],
      ),
    );
  }
}

/// "Today / ☁ −3° / −10°", no box.
class _Day extends StatelessWidget {
  const _Day({required this.day, required this.now});

  final DailyForecast day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final today = DateTime(now.year, now.month, now.day);
    final name = switch (day.date.difference(today).inDays) {
      0 => AppStrings.today,
      1 => AppStrings.tomorrow,
      _ => Formatters.weekday(day.date),
    };
    return Column(
      children: [
        Text(
          name,
          style: AppTextStyles.caption(context),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: skyLabel(day.sky),
                child: Icon(
                  skyIcon(day.sky),
                  size: 18,
                  color: AppPalette.of(context).primary,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '${day.maxC.round()}° / ${day.minC.round()}°',
                style: AppTextStyles.body(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Why there's nothing (or nothing new) to show, and what to do about it.
class _Problem extends StatelessWidget {
  const _Problem({required this.failure, required this.onRetry});

  final Exception failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final location = context.read<LocationRepository>();
    final (message, action, onPressed) = switch (failure) {
      LocationFailure(problem: LocationProblem.serviceDisabled) => (
        PlatformStyle.isFluent
            ? AppStrings.locationOffWindows
            : AppStrings.locationOff,
        AppStrings.openSettings,
        location.openLocationSettings,
      ),
      LocationFailure(problem: LocationProblem.denied) => (
        AppStrings.conditionsAllowLocation,
        AppStrings.allowLocation,
        onRetry,
      ),
      LocationFailure(problem: LocationProblem.deniedForever) => (
        AppStrings.locationBlocked,
        AppStrings.openSettings,
        location.openAppSettings,
      ),
      LocationFailure() => (
        AppStrings.locationUnavailable,
        AppStrings.tryAgain,
        onRetry,
      ),
      WeatherFailure(isOffline: true) => (
        AppStrings.conditionsNeedNetwork,
        AppStrings.tryAgain,
        onRetry,
      ),
      WeatherFailure(:final message) => (message, AppStrings.tryAgain, onRetry),
      _ => (AppStrings.unexpectedError, AppStrings.tryAgain, onRetry),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              AppIcons.location,
              size: 16,
              color: AppPalette.of(context).secondaryText,
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(message, style: AppTextStyles.secondary(context)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton.text(label: action, onPressed: () => onPressed()),
      ],
    );
  }
}

/// Icon of a sky state (the same Material glyphs on both platforms, like
/// the other weather readings).
IconData skyIcon(SkyKind sky) => switch (sky) {
  SkyKind.clear => AppIcons.skyClear,
  SkyKind.partlyCloudy => AppIcons.skyPartlyCloudy,
  SkyKind.cloudy => AppIcons.skyCloudy,
  SkyKind.fog => AppIcons.skyFog,
  SkyKind.drizzle || SkyKind.rain => AppIcons.skyRain,
  SkyKind.snow => AppIcons.skySnow,
  SkyKind.storm => AppIcons.skyStorm,
};

String skyLabel(SkyKind sky) => AppStrings.sky[sky.name]!;
