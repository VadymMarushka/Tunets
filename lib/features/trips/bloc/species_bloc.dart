import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/repositories/species_repository.dart';

/// The fish species list for the catch rows (Firestore `species`, with a
/// copy on the device). Loaded after sign-in; the form asks again when the
/// list is still empty (e.g. the first launch was offline).
class SpeciesBloc extends Bloc<SpeciesEvent, SpeciesState> {
  SpeciesBloc(this._species) : super(const SpeciesState()) {
    on<SpeciesRequested>(_onRequested, transformer: droppable());
  }

  final SpeciesRepository _species;

  Future<void> _onRequested(
    SpeciesRequested event,
    Emitter<SpeciesState> emit,
  ) async {
    emit(SpeciesState(species: state.species, isLoading: true));
    final species = await _species.loadSpecies();
    emit(SpeciesState(species: species));
  }
}

sealed class SpeciesEvent {
  const SpeciesEvent();
}

final class SpeciesRequested extends SpeciesEvent {
  const SpeciesRequested();
}

final class SpeciesState {
  const SpeciesState({this.species = const [], this.isLoading = false});

  final List<String> species;
  final bool isLoading;
}
