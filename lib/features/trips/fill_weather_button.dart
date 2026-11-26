import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/strings/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_button.dart';
import 'bloc/trips_bloc.dart';
import 'bloc/weather_bloc.dart';

/// "Fill weather" (Open-Meteo through [WeatherBloc]): in the Weather
/// section of the trip form and of the trip details.
///
/// The weather service needs the network, and at the water there often is
/// none: offline (Firestore serves the device copy) the button is disabled
/// and its hint says to enter the weather by hand or fill it in later at
/// home — the archive has the weather of past days too.
class FillWeatherButton extends StatelessWidget {
  const FillWeatherButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final loading = context.select(
      (WeatherBloc bloc) => bloc.state is WeatherLoading,
    );
    final offline = context.select((TripsBloc bloc) => bloc.state.isOffline);
    return Tooltip(
      message: offline
          ? AppStrings.fillWeatherOffline
          : AppStrings.fillWeatherHint,
      child: AppButton.text(
        label: AppStrings.fillWeather,
        icon: AppIcons.weatherFill,
        loading: loading,
        onPressed: offline ? null : onPressed,
      ),
    );
  }
}
