import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Development only (ENABLE_LOGGING, LR7): prints every BLoC event, state
/// change and error to the console.
class LogBlocObserver extends BlocObserver {
  const LogBlocObserver([this._sink]);

  /// Where the lines go (tests collect them); the console by default.
  final void Function(String line)? _sink;

  void print(String line) => (_sink ?? debugPrint)(line);

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    print('[bloc] ${bloc.runtimeType} ← $event');
  }

  @override
  void onTransition(
    Bloc<dynamic, dynamic> bloc,
    Transition<dynamic, dynamic> transition,
  ) {
    super.onTransition(bloc, transition);
    print('[bloc] ${bloc.runtimeType}: ${transition.nextState.runtimeType}');
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    print('[bloc] ${bloc.runtimeType} error: $error');
  }
}
