// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/bloc/auth_bloc.dart';

import '../../core/platform/platform_style.dart';
import '../../core/strings/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_pickers.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/dialogs.dart';
import '../../core/widgets/info_chips.dart';
import '../../core/widgets/photo_slot.dart';
import '../../core/widgets/section_header.dart';
import '../../data/models/catch_entry.dart';
import '../../data/models/stored_photo.dart';
import '../../data/models/trip.dart';
import '../photos/bloc/photo_sync_bloc.dart';
import '../photos/bloc/photo_upload_bloc.dart';
import 'bloc/create_trip_bloc.dart';
import 'bloc/species_bloc.dart';
import 'bloc/trips_bloc.dart';
import 'bloc/trip_location_bloc.dart';
import 'bloc/update_trip_bloc.dart';
import 'bloc/weather_bloc.dart';
import 'fill_weather_button.dart';
import '../../data/repositories/location_repository.dart';

/// S-6. Create / edit a trip (FR-4, FR-5).
///
/// While the form is open its values are ephemeral state of this screen.
/// "Save" validates them, builds a [Trip] and sends it to
/// [CreateTripBloc] (new trip) or [UpdateTripBloc] (editing), which store
/// it in Cloud Firestore; the form closes when that succeeds. Each catch
/// row (and the trip itself) uploads its photo right away through its own
/// [PhotoUploadBloc].
///
/// A new trip takes the device location quietly ([TripLocationBloc]; no
/// location section in the form). "Fill weather" asks for the location
/// if there is none yet (permission prompt now), then [WeatherBloc]
/// (Open-Meteo REST API) for the weather at that place and time, and only
/// writes it into the weather fields.
class TripFormScreen extends StatelessWidget {
  const TripFormScreen({super.key, this.trip});

  /// Trip to edit; `null` creates a new one.
  final Trip? trip;

  @override
  Widget build(BuildContext context) {
    final userId = context.read<AuthBloc>().state.user?.uid ?? '';
    final trip = this.trip;
    return MultiBlocProvider(
      providers: [
        if (trip == null)
          BlocProvider(
            create: (context) => CreateTripBloc(
              userId: userId,
              trips: context.read(),
              analytics: context.read(),
              crashes: context.read(),
            ),
          )
        else
          BlocProvider(
            create: (context) => UpdateTripBloc(
              userId: userId,
              trips: context.read(),
              photos: context.read(),
              photoCache: context.read(),
              analytics: context.read(),
              crashes: context.read(),
            ),
          ),
        BlocProvider(
          create: (context) {
            final bloc = TripLocationBloc(
              location: context.read(),
              analytics: context.read(),
              initial: trip?.location,
            );
            // Only a new trip: editing at home would record the home.
            // Quietly: only if location is already allowed (no prompt).
            if (trip == null) {
              bloc.add(const TripLocationRequested(quiet: true));
            }
            return bloc;
          },
        ),
        BlocProvider(
          create: (context) => WeatherBloc(
            weather: context.read(),
            analytics: context.read(),
            crashes: context.read(),
          ),
        ),
      ],
      child: _TripForm(trip: trip, userId: userId),
    );
  }
}

class _CatchDraft {
  _CatchDraft({
    required this.photos,
    this.species,
    this.weight = '',
    this.count = '1',
  });

  final key = UniqueKey();
  String? species;
  String weight;
  String count;

  /// This row's photo slot: pick → check → upload (FR-5).
  final PhotoUploadBloc photos;

  /// Untouched row (no species, no weight, no photo): ignored on save, so a
  /// trip without fish doesn't need its empty row removed first.
  bool get isBlank =>
      species == null && weight.trim().isEmpty && photos.state.photo == null;

  CatchEntry toEntry() => CatchEntry(
    species: species!,
    weightKg: Validators.parseDecimal(weight)!,
    count: int.parse(count.trim()),
    photo: photos.state.photo,
  );
}

class _TripForm extends StatefulWidget {
  const _TripForm({required this.trip, required this.userId});

  final Trip? trip;
  final String userId;

  @override
  State<_TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<_TripForm> {
  final _formKey = GlobalKey<FormState>();
  late DateTime _dateTime;
  late final TextEditingController _waterBody;
  String? _windDirection;
  late final List<String> _tackle;
  late final List<_CatchDraft> _catches;
  final _tackleController = TextEditingController();
  late final TextEditingController _temperature;
  late final TextEditingController _pressure;
  late final TextEditingController _windSpeed;
  late final TextEditingController _notes;
  bool _showErrors = false;

  /// The last "Save" found errors (Windows shows an error bar).
  bool _invalid = false;

  bool get _isEditing => widget.trip != null;

  @override
  void initState() {
    super.initState();
    final trip = widget.trip;
    final weather = trip?.weather;
    final now = DateTime.now();
    _dateTime =
        trip?.dateTime ??
        DateTime(now.year, now.month, now.day, now.hour, now.minute);
    _waterBody = TextEditingController(text: trip?.waterBody ?? '');
    final wind = weather?.windDirection ?? '';
    _windDirection = wind.isEmpty ? null : wind;
    _temperature = TextEditingController(
      text: '${weather?.temperatureC ?? 14}',
    );
    _pressure = TextEditingController(text: '${weather?.pressureHpa ?? 1016}');
    _windSpeed = TextEditingController(text: '${weather?.windSpeed ?? 3}');
    _notes = TextEditingController(text: trip?.notes ?? '');
    _tackle = [...?trip?.tackle];
    _catches = trip == null
        ? [_newDraft()]
        : [
            for (final c in trip.catches)
              _CatchDraft(
                photos: _photoSlot(c.photo),
                species: c.species,
                weight: c.weightKg.toString(),
                count: c.count.toString(),
              ),
          ];
    // The species list is loaded after sign-in; ask again if it is still
    // empty (e.g. the app started offline and there was no copy yet).
    final species = context.read<SpeciesBloc>();
    if (species.state.species.isEmpty) species.add(const SpeciesRequested());
  }

  PhotoUploadBloc _photoSlot(
    StoredPhoto? initial, {
    String folder = 'catches',
  }) => PhotoUploadBloc(
    userId: widget.userId,
    folder: folder,
    storage: context.read(),
    cache: context.read(),
    crashes: context.read(),
    initial: initial,
  );

  _CatchDraft _newDraft() => _CatchDraft(photos: _photoSlot(null));

  /// The trip was stored: photos uploaded in this form are in use.
  bool _saved = false;

  /// The trip's own photo (shown at the top of the trip).
  late final PhotoUploadBloc _tripPhoto = _photoSlot(
    widget.trip?.photo,
    folder: 'trips',
  );

  @override
  void dispose() {
    // Leaving without saving: delete the photos this form uploaded.
    for (final draft in _catches) {
      draft.photos.close(discardDraft: !_saved);
    }
    _tripPhoto.close(discardDraft: !_saved);
    _tackleController.dispose();
    _waterBody.dispose();
    _temperature.dispose();
    _pressure.dispose();
    _windSpeed.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _addTackle() {
    final name = _tackleController.text.trim();
    if (name.isEmpty) return;
    setState(() => _tackle.add(name));
    _tackleController.clear();
  }

  bool get _isSaving => switch (_isEditing) {
    true => context.read<UpdateTripBloc>().state is TripUpdatingState,
    false => context.read<CreateTripBloc>().state is TripCreatingState,
  };

  void _save() {
    if (_isSaving) return;
    if (_tripPhoto.state.isBusy || _catches.any((c) => c.photos.state.isBusy)) {
      showNotice(context, AppStrings.waitForPhotos, kind: NoticeKind.info);
      return;
    }
    setState(() => _showErrors = true);
    final fieldsValid = _formKey.currentState!.validate();
    final catchesValid = _catches.every((c) => c.isBlank || c.species != null);
    setState(() => _invalid = !fieldsValid || !catchesValid);
    if (_invalid) {
      // Windows shows an error bar at the top of the form instead.
      if (!PlatformStyle.isFluent) {
        showNotice(context, AppStrings.fixFormErrors, kind: NoticeKind.error);
      }
      return;
    }

    final trip = Trip(
      // Editing keeps the id; a new trip gets its id from Firestore.
      id: widget.trip?.id ?? '',
      dateTime: _dateTime,
      waterBody: _waterBody.text.trim(),
      weather: Weather(
        temperatureC: int.parse(_temperature.text.trim()),
        pressureHpa: int.parse(_pressure.text.trim()),
        windDirection: _windDirection ?? '',
        windSpeed: int.parse(_windSpeed.text.trim()),
      ),
      tackle: List.of(_tackle),
      catches: [
        for (final draft in _catches)
          if (!draft.isBlank) draft.toEntry(),
      ],
      notes: _notes.text.trim(),
      photo: _tripPhoto.state.photo,
      location: context.read<TripLocationBloc>().state.location,
    );
    final original = widget.trip;
    if (original == null) {
      context.read<CreateTripBloc>().add(CreateTripRequested(trip));
    } else {
      context.read<UpdateTripBloc>().add(
        UpdateTripRequested(original: original, updated: trip),
      );
    }
  }

  void _cancel() => Navigator.of(context).maybePop();

  /// "Fill weather" was pressed before the trip had a location: fill it
  /// once the location comes.
  bool _fillWhenLocated = false;

  /// Weather for the trip location; no location yet — ask for it first
  /// (the permission prompt shows now, not when the form opens).
  void _fillWeather() {
    final location = context.read<TripLocationBloc>().state.location;
    if (location == null) {
      _fillWhenLocated = true;
      context.read<TripLocationBloc>().add(const TripLocationRequested());
      return;
    }
    context.read<WeatherBloc>().add(
      WeatherRequested(location: location, dateTime: _dateTime),
    );
  }

  void _onLocation(BuildContext context, TripLocationState state) {
    if (!_fillWhenLocated) return;
    switch (state.status) {
      case TripLocationStatus.found:
        _fillWhenLocated = false;
        _fillWeather();
      case TripLocationStatus.error:
        _fillWhenLocated = false;
        showNotice(
          context,
          _locationProblemText(state.failure!.problem),
          kind: NoticeKind.error,
        );
      case TripLocationStatus.none || TripLocationStatus.loading:
        break;
    }
  }

  static String _locationProblemText(LocationProblem problem) =>
      switch (problem) {
        LocationProblem.serviceDisabled =>
          PlatformStyle.isFluent
              ? AppStrings.locationOffWindows
              : AppStrings.locationOff,
        LocationProblem.denied => AppStrings.locationDenied,
        LocationProblem.deniedForever => AppStrings.locationBlocked,
        LocationProblem.unavailable => AppStrings.locationUnavailable,
      };

  /// Writes the service's values into the fields — nothing else: no
  /// dialog, the fields stay editable and "Save" stores what they show.
  void _onWeather(BuildContext context, WeatherState state) {
    switch (state) {
      case WeatherLoaded(:final weather):
        setState(() {
          _temperature.text = '${weather.temperatureC}';
          _pressure.text = '${weather.pressureHpa}';
          _windSpeed.text = '${weather.windSpeed}';
          _windDirection = weather.windDirection;
        });
        showNotice(context, AppStrings.weatherFilled);
      case WeatherError(:final message):
        showNotice(context, message, kind: NoticeKind.error);
      case WeatherInitial() || WeatherLoading():
        break;
    }
  }

  /// Stored: close the form. Not stored: say why and keep the input.
  void _onSaveResult({required bool success, String? error}) {
    if (success) {
      _saved = true;
      showNotice(
        context,
        _isEditing ? AppStrings.tripUpdated : AppStrings.tripSaved,
      );
      Navigator.of(context).pop();
    } else if (error != null) {
      showNotice(context, error, kind: NoticeKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saving = _isEditing
        ? context.watch<UpdateTripBloc>().state is TripUpdatingState
        : context.watch<CreateTripBloc>().state is TripCreatingState;

    Widget page = _buildPage(context, saving: saving);
    // Windows (Fluent): Ctrl+S saves (LR2 keyboard shortcuts).
    if (PlatformStyle.isFluent) {
      page = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        },
        child: Focus(autofocus: true, child: page),
      );
    }

    return MultiBlocListener(
      listeners: [
        if (_isEditing)
          BlocListener<UpdateTripBloc, UpdateTripState>(
            listener: (context, state) => _onSaveResult(
              success: state is TripUpdateSuccessState,
              error: state is TripUpdateErrorState ? state.message : null,
            ),
          )
        else
          BlocListener<CreateTripBloc, CreateTripState>(
            listener: (context, state) => _onSaveResult(
              success: state is TripCreateSuccessState,
              error: state is TripCreateErrorState ? state.message : null,
            ),
          ),
        BlocListener<WeatherBloc, WeatherState>(listener: _onWeather),
        BlocListener<TripLocationBloc, TripLocationState>(
          listener: _onLocation,
        ),
      ],
      child: page,
    );
  }

  Widget _buildPage(BuildContext context, {required bool saving}) {
    final title = _isEditing ? AppStrings.editTrip : AppStrings.addTrip;

    return AppPage(
      title: title,
      parentTitle: AppStrings.navTrips,
      actions: [
        PageAction(
          label: AppStrings.save,
          icon: AppIcons.save,
          primary: true,
          showOnMaterial: false,
          onPressed: _save,
        ),
        PageAction(
          label: AppStrings.cancel,
          icon: AppIcons.cancel,
          showOnMaterial: false,
          onPressed: _cancel,
        ),
      ],
      materialBottomBar: _MaterialFormBar(
        onCancel: _cancel,
        onSave: _save,
        saving: saving,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final twoColumns = constraints.maxWidth >= Breakpoints.twoColumns;
          final main = [
            _section(AppStrings.trip, _tripFields()),
            _section(
              AppStrings.weather,
              _weatherFields(),
              trailing: FillWeatherButton(onPressed: _fillWeather),
            ),
            _section(AppStrings.tackle, _tackleFields()),
            _section(AppStrings.notes, [
              AppTextField(
                label: AppStrings.notes,
                hint: AppStrings.notesHint,
                controller: _notes,
                maxLines: 4,
              ),
            ]),
          ];
          final catchSection = _catchSection();

          final isFluent = PlatformStyle.isFluent;
          return Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            child: SingleChildScrollView(
              padding: pagePadding(),
              child: ContentConstraint(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isFluent && _invalid) ...[
                      // Windows (Fluent) only: error bar on top (mockup).
                      const FormErrorBar(
                        title: AppStrings.cantSaveYet,
                        message: AppStrings.fixFormErrors,
                      ),
                      const SizedBox(height: AppSpacing.m),
                    ],
                    if (twoColumns)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _column(main)),
                          const SizedBox(width: AppSpacing.l),
                          Expanded(child: catchSection),
                        ],
                      )
                    else
                      _column([...main.take(3), catchSection, main.last]),
                    if (isFluent)
                      _FluentFormBar(
                        onCancel: _cancel,
                        onSave: _save,
                        saving: saving,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final child in children) ...[
        child,
        const SizedBox(height: AppSpacing.m),
      ],
    ],
  );

  /// Material: plain titled group; Windows: group on a card (mockup).
  Widget _section(String title, List<Widget> children, {Widget? trailing}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: title, trailing: trailing),
        ...children,
      ],
    );
    return PlatformStyle.isFluent ? AppCard(child: content) : content;
  }

  List<Widget> _tripFields() => [
    _pair(
      AppDateField(
        label: AppStrings.date,
        value: _dateTime,
        onChanged: (value) => setState(() => _dateTime = value),
      ),
      AppTimeField(
        label: AppStrings.time,
        value: _dateTime,
        onChanged: (value) => setState(() => _dateTime = value),
      ),
    ),
    const SizedBox(height: AppSpacing.m),
    AppTextField(
      label: AppStrings.waterBodyRequired,
      hint: AppStrings.waterBodyHint,
      controller: _waterBody,
      prefixIcon: AppIcons.waterBody,
      textInputAction: TextInputAction.next,
      validator: Validators.waterBody,
      // Places of the user's own earlier trips ("Sh" → "Shatsk Pond").
      suggestions: context.read<TripsBloc>().state.waterBodies,
    ),
    const SizedBox(height: AppSpacing.m),
    Text(AppStrings.tripPhoto, style: AppTextStyles.label(context)),
    const SizedBox(height: AppSpacing.s),
    _photoSlotView(_tripPhoto, addLabel: AppStrings.addTripPhoto),
  ];

  /// A photo slot of the form, rebuilding the form when its photo changes
  /// and telling the photo sync about photos queued offline.
  Widget _photoSlotView(PhotoUploadBloc bloc, {String? addLabel}) =>
      BlocProvider.value(
        value: bloc,
        child: BlocListener<PhotoUploadBloc, PhotoUploadState>(
          listener: (context, state) {
            setState(() {});
            if (state is PhotoUploaded && state.photo.isPending) {
              context.read<PhotoSyncBloc>().add(const PhotoSyncRequested());
            }
          },
          child: PhotoSlot(addLabel: addLabel),
        ),
      );

  List<Widget> _weatherFields() {
    return [
      _pair(
        AppTextField(
          label: AppStrings.temperatureC,
          hint: AppStrings.temperatureHint,
          prefixIcon: AppIcons.temperature,
          controller: _temperature,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          validator: Validators.wholeNumber,
        ),
        AppTextField(
          label: AppStrings.pressureHpa,
          hint: AppStrings.pressureHint,
          prefixIcon: AppIcons.pressure,
          controller: _pressure,
          keyboardType: TextInputType.number,
          validator: Validators.positiveWholeNumber,
        ),
      ),
      const SizedBox(height: AppSpacing.m),
      _pair(
        AppTextField(
          label: PlatformStyle.isFluent
              ? AppStrings.windSpeed
              : AppStrings.windSpeedShort,
          hint: AppStrings.windSpeedHint,
          prefixIcon: AppIcons.wind,
          controller: _windSpeed,
          keyboardType: TextInputType.number,
          validator: Validators.wholeNumber,
        ),
        AppSelectField(
          label: PlatformStyle.isFluent
              ? AppStrings.windDirection
              : AppStrings.direction,
          placeholder: AppStrings.select,
          options: Weather.compassPoints,
          value: _windDirection,
          onChanged: (value) => setState(() => _windDirection = value),
        ),
      ),
    ];
  }

  List<Widget> _tackleFields() => [
    if (_tackle.isNotEmpty) ...[
      Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.s,
        children: [
          for (final item in _tackle)
            InfoChip(
              icon: const Icon(AppIcons.tackle),
              label: item,
              onDeleted: () => setState(() => _tackle.remove(item)),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.m),
    ],
    Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: AppTextField(
            label: AppStrings.tackleName,
            hint: AppStrings.tackleHint,
            controller: _tackleController,
            prefixIcon: AppIcons.tackle,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addTackle(),
          ),
        ),
        const SizedBox(width: AppSpacing.s),
        AppButton.secondary(
          label: AppStrings.add,
          icon: AppIcons.add,
          onPressed: _addTackle,
        ),
      ],
    ),
  ];

  Widget _catchSection() {
    void addCatch() => setState(() => _catches.add(_newDraft()));
    final isFluent = PlatformStyle.isFluent;
    // Mockup: in the section header on Windows, a full-width button under
    // the catches on Android.
    final addButton = AppButton.secondary(
      label: AppStrings.addCatch,
      icon: AppIcons.add,
      expand: !isFluent,
      onPressed: addCatch,
    );
    return _section(
      AppStrings.catchTitle,
      trailing: isFluent ? addButton : null,
      [
        if (_catches.isEmpty)
          Text(
            AppStrings.noCatchMessage,
            style: AppTextStyles.secondary(context),
          ),
        for (var i = 0; i < _catches.length; i++) ...[
          _CatchEditor(
            key: _catches[i].key,
            number: i + 1,
            draft: _catches[i],
            showErrors: _showErrors,
            onChanged: () => setState(() {}),
            onRemove: () => setState(() {
              // A photo uploaded for this row is not needed anymore; a
              // saved one is deleted by UpdateTripBloc after saving.
              _catches.removeAt(i).photos.close(discardDraft: true);
            }),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (!isFluent) addButton, // Android (Material 3) only
      ],
    );
  }

  /// Two fields side by side.
  Widget _pair(Widget first, Widget second) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: first),
      const SizedBox(width: AppSpacing.sm),
      Expanded(child: second),
    ],
  );
}

/// One catch entry: species, weight, count and photo.
class _CatchEditor extends StatelessWidget {
  const _CatchEditor({
    super.key,
    required this.number,
    required this.draft,
    required this.showErrors,
    required this.onChanged,
    required this.onRemove,
  });

  final int number;
  final _CatchDraft draft;

  /// "Save" was pressed: mark a missing species.
  final bool showErrors;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    // Firestore list (or its copy on the device); a species saved earlier
    // stays selectable even if the list hasn't loaded.
    final loaded = context.select((SpeciesBloc bloc) => bloc.state.species);
    final current = draft.species;
    final species = [
      ...loaded,
      if (current != null && !loaded.contains(current)) current,
    ];
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.catchNumber(number),
                  style: AppTextStyles.bodyStrong(context),
                ),
              ),
              AppIconButton(
                icon: AppIcons.delete,
                tooltip: AppStrings.remove,
                onPressed: onRemove,
              ),
            ],
          ),
          AppSelectField(
            label: AppStrings.species,
            placeholder: species.isEmpty
                ? AppStrings.speciesOffline
                : AppStrings.selectSpecies,
            options: species,
            value: draft.species,
            errorText: showErrors && !draft.isBlank && draft.species == null
                ? AppStrings.speciesRequired
                : null,
            onChanged: (value) {
              draft.species = value;
              onChanged();
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: AppStrings.weightKg,
                  hint: AppStrings.weightHint,
                  initialValue: draft.weight,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) =>
                      draft.isBlank ? null : Validators.positiveDecimal(value),
                  // Rebuild: the row may stop being blank (species error).
                  onChanged: (value) {
                    draft.weight = value;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppTextField(
                  label: AppStrings.count,
                  hint: AppStrings.countHint,
                  initialValue: draft.count,
                  keyboardType: TextInputType.number,
                  validator: (value) => draft.isBlank
                      ? null
                      : Validators.positiveWholeNumber(value),
                  onChanged: (value) => draft.count = value,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          BlocProvider.value(
            value: draft.photos,
            // Rebuild the form when the photo changes (a row with only a
            // photo is not blank anymore).
            child: BlocListener<PhotoUploadBloc, PhotoUploadState>(
              listener: (context, state) {
                onChanged();
                // Offline: the photo joined the upload queue — let the
                // sync badge know now, not on the next periodic check.
                if (state is PhotoUploaded && state.photo.isPending) {
                  context.read<PhotoSyncBloc>().add(const PhotoSyncRequested());
                }
              },
              child: const PhotoSlot(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Windows form actions repeated at the end of the form (mockup), so they
/// are at hand after scrolling down: Cancel / Save on the right.
class _FluentFormBar extends StatelessWidget {
  const _FluentFormBar({
    required this.onCancel,
    required this.onSave,
    required this.saving,
  });

  final VoidCallback onCancel;
  final VoidCallback onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppDivider(spacing: AppSpacing.l),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              width: 120,
              child: AppButton.secondary(
                label: AppStrings.cancel,
                expand: true,
                onPressed: onCancel,
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            SizedBox(
              width: 120,
              child: AppButton(
                label: AppStrings.save,
                expand: true,
                loading: saving,
                onPressed: onSave,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Android form actions pinned to the bottom: Cancel / Save.
class _MaterialFormBar extends StatelessWidget {
  const _MaterialFormBar({
    required this.onCancel,
    required this.onSave,
    required this.saving,
  });

  final VoidCallback onCancel;
  final VoidCallback onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.s,
          AppSpacing.m,
          AppSpacing.m,
        ),
        child: Row(
          children: [
            Expanded(
              child: AppButton.secondary(
                label: AppStrings.cancel,
                onPressed: onCancel,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppButton(
                label: AppStrings.save,
                loading: saving,
                onPressed: onSave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
