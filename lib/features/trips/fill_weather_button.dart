import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_button.dart';
import 'bloc/trip_location_bloc.dart';
import 'bloc/trips_bloc.dart';
import 'bloc/weather_bloc.dart';

/// "Fill weather" in the Weather section of the trip form: Open-Meteo
/// weather at the trip location and time ([WeatherBloc]). It only writes
/// the values into the fields; they stay editable.
///
/// Needs the trip location and the network. At the water there often is
/// no network: offline (Firestore serves the device copy) the button is
/// disabled and its hint says to fill the weather in later at home — the
/// archive has past days too, and the location was saved with the trip.
class FillWeatherButton extends StatelessWidget {
  const FillWeatherButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final loading = context.select(
      (WeatherBloc bloc) => bloc.state is WeatherLoading,
    );
    final offline = context.select((TripsBloc bloc) => bloc.state.isOffline);
    final hasLocation = context.select(
      (TripLocationBloc bloc) => bloc.state.location != null,
    );
    final enabled = hasLocation && !offline;
    return Tooltip(
      message: !hasLocation
          ? AppStrings.fillWeatherNoLocation
          : offline
          ? AppStrings.fillWeatherOffline
          : AppStrings.fillWeatherHint,
      child: AppButton.text(
        label: AppStrings.fillWeather,
        icon: AppIcons.weatherFill,
        loading: loading,
        onPressed: enabled ? onPressed : null,
      ),
    );
  }
}
