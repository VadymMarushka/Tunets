import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/platform/platform_style.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/progress.dart';
import '../../data/repositories/location_repository.dart';
import 'bloc/trip_location_bloc.dart';

/// The trip location in the form: "Location saved (49.84, 24.03) · Remove
/// · Update", "Getting location…", or "No location · Use current
/// location" with the reason when it couldn't be had.
class TripLocationRow extends StatelessWidget {
  const TripLocationRow({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<TripLocationBloc>().state;
    final bloc = context.read<TripLocationBloc>();
    final palette = AppPalette.of(context);
    final location = state.location;
    void request() => bloc.add(const TripLocationRequested());

    final text = switch (state.status) {
      TripLocationStatus.loading => AppStrings.gettingLocation,
      _ when location != null => AppStrings.locationSaved(location.shortLabel),
      _ => AppStrings.noLocation,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(AppStrings.location, style: AppTextStyles.label(context)),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            if (state.status == TripLocationStatus.loading)
              const AppProgressIndicator(size: 16)
            else
              Icon(
                AppIcons.location,
                size: 18,
                color: location != null
                    ? palette.primary
                    : palette.secondaryText,
              ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                text,
                style: AppTextStyles.body(context),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (state.failure case final failure?
            when state.status == TripLocationStatus.error) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            locationProblemText(failure.problem),
            style: AppTextStyles.caption(context)
                .copyWith(color: palette.warning),
          ),
        ],
        Wrap(
          spacing: AppSpacing.s,
          children: [
            if (location != null) ...[
              AppButton.text(
                label: AppStrings.remove,
                onPressed: state.status == TripLocationStatus.loading
                    ? null
                    : () => bloc.add(const TripLocationCleared()),
              ),
              AppButton.text(
                label: AppStrings.update,
                onPressed: state.status == TripLocationStatus.loading
                    ? null
                    : request,
              ),
            ] else
              AppButton.text(
                label: AppStrings.useCurrentLocation,
                icon: AppIcons.location,
                onPressed: state.status == TripLocationStatus.loading
                    ? null
                    : request,
              ),
            if (state.failure?.problem
                case LocationProblem.deniedForever ||
                    LocationProblem.serviceDisabled
                when state.status == TripLocationStatus.error)
              AppButton.text(
                label: AppStrings.openSettings,
                onPressed: () {
                  final repo = context.read<LocationRepository>();
                  state.failure!.problem == LocationProblem.deniedForever
                      ? repo.openAppSettings()
                      : repo.openLocationSettings();
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// What went wrong with the location, for the user.
String locationProblemText(LocationProblem problem) => switch (problem) {
  LocationProblem.serviceDisabled =>
    PlatformStyle.isFluent
        ? AppStrings.locationOffWindows
        : AppStrings.locationOff,
  LocationProblem.denied => AppStrings.locationDenied,
  LocationProblem.deniedForever => AppStrings.locationBlocked,
  LocationProblem.unavailable => AppStrings.locationUnavailable,
};
