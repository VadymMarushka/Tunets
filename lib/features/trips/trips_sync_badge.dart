import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/widgets/info_chips.dart';
import 'bloc/trips_bloc.dart';

/// [SyncBadge] for the user's trips: Offline when Firestore serves its
/// device cache, "Not synced yet" while local changes wait for the server.
class TripsSyncBadge extends StatelessWidget {
  const TripsSyncBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select((TripsBloc bloc) {
      final state = bloc.state;
      if (state.status != TripsStatus.success) return SyncStatus.synced;
      if (state.isOffline) return SyncStatus.offline;
      if (state.hasPendingWrites) return SyncStatus.pending;
      return SyncStatus.synced;
    });
    return SyncBadge(status: status);
  }
}
