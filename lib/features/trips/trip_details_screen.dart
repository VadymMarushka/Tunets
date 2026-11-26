// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/app_routes.dart';
import '../../app/bloc/auth_bloc.dart';
import '../../core/platform/platform_style.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/dialogs.dart';
import '../../core/widgets/info_chips.dart';
import '../../core/widgets/photo_viewer.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/stat_tile.dart';
import '../../data/models/catch_entry.dart';
import '../../data/models/trip.dart';
import 'bloc/trips_bloc.dart';
import 'bloc/update_trip_bloc.dart';
import 'bloc/weather_bloc.dart';
import 'fill_weather_button.dart';
import 'trip_form_screen.dart';
import 'trip_share.dart';

/// Asks for confirmation and deletes [trip] (FR-4) with its catch photos
/// through [TripsBloc]. Returns whether the user confirmed.
Future<bool> confirmDeleteTrip(BuildContext context, Trip trip) async {
  final confirmed = await showConfirmDialog(
    context,
    title: AppStrings.deleteTripTitle,
    message: AppStrings.deleteTripMessage,
    confirmLabel: AppStrings.delete,
  );
  if (confirmed && context.mounted) {
    context.read<TripsBloc>().add(TripDeleted(trip));
    showNotice(context, AppStrings.tripDeleted);
  }
  return confirmed;
}

/// S-7. Trip details as a separate page (narrow layout, or "Open" from the
/// Windows master–detail view).
///
/// Gets only the trip id and reads the trip itself from [TripsBloc], so it
/// shows the edited version right after "Save" in the form.
class TripDetailsScreen extends StatelessWidget {
  const TripDetailsScreen({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context) {
    final trip = context.select((TripsBloc bloc) => bloc.state.byId(tripId));
    // Deleted (here or elsewhere): nothing to show, the page is closing.
    if (trip == null) return const SizedBox.shrink();

    void edit() => context.pushFullScreen(TripFormScreen(trip: trip));
    Future<void> delete() async {
      if (await confirmDeleteTrip(context, trip) && context.mounted) {
        Navigator.of(context).maybePop();
      }
    }

    final page = AppPage(
      title: PlatformStyle.isFluent ? trip.waterBody : AppStrings.tripDetails,
      parentTitle: AppStrings.navTrips,
      actions: [
        // Android (Material 3) only: system share sheet (LR2 extra).
        if (!PlatformStyle.isFluent)
          PageAction(
            label: AppStrings.share,
            icon: AppIcons.share,
            onPressed: () => shareTrip(context, trip),
          ),
        PageAction(
          label: AppStrings.edit,
          icon: AppIcons.edit,
          onPressed: edit,
        ),
        PageAction(
          label: AppStrings.delete,
          icon: AppIcons.delete,
          destructive: true,
          onPressed: delete,
        ),
      ],
      body: SingleChildScrollView(
        padding: pagePadding(),
        child: ContentConstraint(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TripDetailsView(trip: trip, showTitle: !PlatformStyle.isFluent),
              if (!PlatformStyle.isFluent) ...[
                // Android (Material 3) only: Edit / Delete under the details
                // (mockup), in addition to the app bar icons.
                const SizedBox(height: AppSpacing.l),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.tonal(
                        label: AppStrings.edit,
                        icon: AppIcons.edit,
                        onPressed: edit,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: AppButton.danger(
                        label: AppStrings.delete,
                        icon: AppIcons.delete,
                        onPressed: delete,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!PlatformStyle.isFluent) return page;
    // Windows (Fluent): Del deletes the trip, Ctrl+E edits it (LR2
    // keyboard shortcuts).
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.delete): delete,
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): edit,
      },
      child: Focus(autofocus: true, child: page),
    );
  }
}

/// Content of a trip: photo, weather, tackle, catch and notes.
/// Reused by [TripDetailsScreen] and the details pane of the trips list.
class TripDetailsView extends StatelessWidget {
  const TripDetailsView({super.key, required this.trip, this.showTitle = true});

  final Trip trip;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= Breakpoints.twoColumns;
        final overview = _Overview(trip: trip, showTitle: showTitle);
        final left = [
          _WeatherSection(trip: trip),
          _TackleSection(tackle: trip.tackle),
          if (trip.notes.isNotEmpty) _NotesSection(notes: trip.notes),
        ];
        final catchSection = _CatchSection(trip: trip);

        if (!twoColumns) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              overview,
              ...left.take(2),
              catchSection,
              ...left.skip(2),
            ].separated(AppSpacing.l),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            overview,
            const SizedBox(height: AppSpacing.l),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: left.separated(AppSpacing.l),
                  ),
                ),
                const SizedBox(width: AppSpacing.l),
                Expanded(child: catchSection),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.trip, required this.showTitle});

  final Trip trip;
  final bool showTitle;

  /// The trip photo, otherwise the first catch photo.
  String? get _firstPhoto => trip.coverPhoto?.url;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final dateRow = Row(
      children: [
        Icon(AppIcons.calendar, size: 14, color: palette.secondaryText),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            Formatters.tripDateTime(trip.dateTime),
            style: AppTextStyles.secondary(context),
          ),
        ),
      ],
    );

    if (!PlatformStyle.isFluent) {
      return AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TripPhoto(height: 140, photoUrl: _firstPhoto),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showTitle)
                    Text(
                      trip.waterBody,
                      style: AppTextStyles.headline(context),
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  dateRow,
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Windows: compact header card — thumbnail, date, water body, fish badge.
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          TripPhoto(height: 56, width: 96, photoUrl: _firstPhoto),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showTitle)
                  Text(trip.waterBody, style: AppTextStyles.subtitle(context)),
                dateRow,
                if (!showTitle)
                  Row(
                    children: [
                      Icon(
                        AppIcons.waterBody,
                        size: 14,
                        color: palette.secondaryText,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        trip.waterBody,
                        style: AppTextStyles.secondary(context),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          InfoChip(
            icon: const FishIcon(),
            label: AppStrings.fishCount(trip.fishCount),
            highlighted: true,
          ),
        ],
      ),
    );
  }
}

/// Weather of the trip, with "Fill weather": the real weather at the
/// water body at the trip time from Open-Meteo (e.g. at home after a trip
/// without network). The values are shown for confirmation before they
/// replace the stored ones, then saved through [UpdateTripBloc].
class _WeatherSection extends StatelessWidget {
  const _WeatherSection({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => WeatherBloc(
        weather: context.read(),
        analytics: context.read(),
        crashes: context.read(),
      ),
      child: BlocListener<WeatherBloc, WeatherState>(
        listener: _onWeather,
        child: Builder(builder: (context) => _content(context, trip.weather)),
      ),
    );
  }

  Future<void> _onWeather(BuildContext context, WeatherState state) async {
    switch (state) {
      case WeatherLoaded(:final report):
        final w = report.weather;
        final confirmed = await showConfirmDialog(
          context,
          title: AppStrings.replaceWeatherTitle,
          message: AppStrings.replaceWeatherMessage(
            report.place.label,
            '${w.temperatureLabel}, ${w.pressureLabel}, ${w.windLabel}',
          ),
          confirmLabel: AppStrings.replace,
          destructive: false,
        );
        if (!confirmed || !context.mounted) return;
        await _save(context, trip.copyWith(weather: w));
      case WeatherError(:final message):
        showNotice(context, message, kind: NoticeKind.error);
      case WeatherInitial() || WeatherLoading():
        break;
    }
  }

  /// One update = one [UpdateTripBloc] (it accepts a single request), the
  /// same flow as "Save" in the form.
  Future<void> _save(BuildContext context, Trip updated) async {
    final bloc = UpdateTripBloc(
      userId: context.read<AuthBloc>().state.user?.uid ?? '',
      trips: context.read(),
      photos: context.read(),
      photoCache: context.read(),
      analytics: context.read(),
      crashes: context.read(),
    )..add(UpdateTripRequested(original: trip, updated: updated));
    final result = await bloc.stream.firstWhere(
      (s) => s is TripUpdateSuccessState || s is TripUpdateErrorState,
    );
    await bloc.close();
    if (!context.mounted) return;
    switch (result) {
      case TripUpdateErrorState(:final message):
        showNotice(context, message, kind: NoticeKind.error);
      default:
        showNotice(context, AppStrings.weatherUpdated);
    }
  }

  Widget _content(BuildContext context, Weather weather) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: AppStrings.weather,
          trailing: FillWeatherButton(
            onPressed: () => context.read<WeatherBloc>().add(
              WeatherRequested(place: trip.waterBody, dateTime: trip.dateTime),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: StatCard(
                icon: AppIcons.temperature,
                label: AppStrings.temperature,
                value: weather.temperatureLabel,
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: StatCard(
                icon: AppIcons.pressure,
                label: AppStrings.pressure,
                value: weather.pressureLabel,
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: StatCard(
                icon: AppIcons.wind,
                label: AppStrings.wind,
                value: weather.windLabel,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TackleSection extends StatelessWidget {
  const _TackleSection({required this.tackle});

  final List<String> tackle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: AppStrings.tackle),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final item in tackle)
              InfoChip(icon: const Icon(AppIcons.tackle), label: item),
          ],
        ),
      ],
    );
  }
}

class _CatchSection extends StatelessWidget {
  const _CatchSection({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: trip.hasCatch
              ? AppStrings.catchWithCount(trip.fishCount)
              : AppStrings.catchTitle,
        ),
        if (!trip.hasCatch)
          AppCard(
            child: Text(
              AppStrings.noCatchMessage,
              style: AppTextStyles.secondary(context),
            ),
          ),
        for (final entry in trip.catches) ...[
          _CatchTile(entry: entry),
          const SizedBox(height: AppSpacing.s),
        ],
      ],
    );
  }
}

class _CatchTile extends StatelessWidget {
  const _CatchTile({required this.entry});

  final CatchEntry entry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          if (entry.photo case final photo?)
            // Tap: the photo full screen (from the device cache).
            Semantics(
              button: true,
              label: AppStrings.openPhoto,
              child: GestureDetector(
                onTap: () => showPhotoViewer(context, photo.url),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: FishThumbnail(size: 48, photoUrl: photo.url),
                ),
              ),
            )
          else
            const FishThumbnail(size: 48),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.species, style: AppTextStyles.bodyStrong(context)),
                Text(
                  '${Formatters.kg(entry.weightKg)} × ${entry.count}',
                  style: AppTextStyles.caption(context),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(AppStrings.total, style: AppTextStyles.caption(context)),
              Text(
                Formatters.kg(entry.totalKg),
                style: AppTextStyles.bodyStrong(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NotesSection extends StatelessWidget {
  const _NotesSection({required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: AppStrings.notes),
        AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                AppIcons.notes,
                size: 16,
                color: AppPalette.of(context).secondaryText,
              ),
              const SizedBox(width: AppSpacing.s),
              Expanded(child: Text(notes, style: AppTextStyles.body(context))),
            ],
          ),
        ),
      ],
    );
  }
}

extension on List<Widget> {
  /// Inserts vertical gaps between widgets.
  List<Widget> separated(double gap) => [
    for (var i = 0; i < length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      this[i],
    ],
  ];
}
