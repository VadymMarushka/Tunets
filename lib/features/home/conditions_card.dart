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
import '../../core/widgets/info_chips.dart';
import '../../core/widgets/progress.dart';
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
            Text(
              _status(state, conditions, now),
              style: AppTextStyles.caption(context).copyWith(
                color: state.isStale ? AppPalette.of(context).warning : null,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _Conditions(conditions: conditions, now: now),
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

class _Conditions extends StatelessWidget {
  const _Conditions({required this.conditions, required this.now});

  final FishingConditions conditions;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final current = conditions.current;
    final trend = conditions.pressureTrend;
    final last3h = trend.last3h;
    final day = conditions.dayOf(now);
    final palette = AppPalette.of(context);

    final pressureChanges = [
      if (last3h != null) AppStrings.pressureLast3h(Formatters.signed(last3h)),
      if (trend.next6h case final next?)
        AppStrings.pressureNext6h(Formatters.signed(next)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Now: sky, temperature.
        Row(
          children: [
            Icon(skyIcon(current.sky), size: 32, color: palette.primary),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '${current.temperatureC.round()}°C',
              style: AppTextStyles.title(context),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                skyLabel(current.sky),
                style: AppTextStyles.secondary(context),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s),
        // Pressure with its trend, wind.
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.xs,
          children: [
            InfoChip(
              icon: const Icon(AppIcons.pressure),
              label: '${current.pressureHpa.round()} hPa',
            ),
            if (last3h != null)
              InfoChip(
                icon: Icon(_trendIcon(last3h)),
                label: _trendLabel(last3h),
              ),
            InfoChip(
              icon: const Icon(AppIcons.wind),
              label:
                  '${HourlyWeather.compassPoint(current.windDirectionDeg)} '
                  '${current.windSpeed.round()} m/s',
            ),
          ],
        ),
        if (pressureChanges.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${AppStrings.pressure}: ${pressureChanges.join(' · ')}',
            style: AppTextStyles.caption(context),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        _BiteChip(hint: conditions.biteHint, reason: conditions.biteReason),
        const SizedBox(height: AppSpacing.m),
        // The next days.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, d) in conditions.daysFrom(now).indexed) ...[
              if (i > 0) const SizedBox(width: AppSpacing.s),
              Expanded(
                child: _Day(day: d, now: now),
              ),
            ],
          ],
        ),
        if (day != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.m,
            runSpacing: AppSpacing.xs,
            children: [
              _SunTime(
                icon: AppIcons.sunrise,
                label: AppStrings.sunrise,
                time: day.sunrise,
              ),
              _SunTime(
                icon: AppIcons.sunset,
                label: AppStrings.sunset,
                time: day.sunset,
              ),
            ],
          ),
        ],
      ],
    );
  }

  static IconData _trendIcon(double change) => change > 1
      ? AppIcons.trendUp
      : change < -1
      ? AppIcons.trendDown
      : AppIcons.trendFlat;

  static String _trendLabel(double change) => change > 1
      ? AppStrings.pressureRising
      : change < -1
      ? AppStrings.pressureFalling
      : AppStrings.pressureSteady;
}

/// "Good bite · Steady pressure, light wind" in green / amber / red.
class _BiteChip extends StatelessWidget {
  const _BiteChip({required this.hint, required this.reason});

  final BiteHint hint;
  final BiteReason reason;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final color = switch (hint) {
      BiteHint.good => palette.success,
      BiteHint.fair => palette.warning,
      BiteHint.poor => palette.error,
    };
    final label = switch (hint) {
      BiteHint.good => AppStrings.biteGood,
      BiteHint.fair => AppStrings.biteFair,
      BiteHint.poor => AppStrings.bitePoor,
    };
    final why = switch (reason) {
      BiteReason.stable => AppStrings.biteStable,
      BiteReason.pressureFalling => AppStrings.bitePressureFalling,
      BiteReason.strongWind => AppStrings.biteStrongWind,
      BiteReason.changing => AppStrings.biteChanging,
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.s,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(AppIcons.tackle, size: 16, color: color),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: ' · $why'),
                ],
              ),
              style: AppTextStyles.caption(context)
                  .copyWith(color: palette.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.now});

  final DailyForecast day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final today = DateTime(now.year, now.month, now.day);
    final offset = day.date.difference(today).inDays;
    final name = switch (offset) {
      0 => AppStrings.today,
      1 => AppStrings.tomorrow,
      _ => Formatters.weekday(day.date),
    };
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s),
      decoration: BoxDecoration(
        color: AppPalette.of(context).surface2,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Column(
        children: [
          Text(
            name,
            style: AppTextStyles.caption(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.xs),
          Tooltip(
            message: skyLabel(day.sky),
            child: Icon(
              skyIcon(day.sky),
              size: 22,
              color: AppPalette.of(context).primary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${day.maxC.round()}° / ${day.minC.round()}°',
            style: AppTextStyles.bodyStrong(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${day.windMax.round()} m/s',
            style: AppTextStyles.caption(context),
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}

class _SunTime extends StatelessWidget {
  const _SunTime({required this.icon, required this.label, required this.time});

  final IconData icon;
  final String label;
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppPalette.of(context).secondaryText),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '$label ${Formatters.time(time)}',
            style: AppTextStyles.caption(context),
          ),
        ],
      ),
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
