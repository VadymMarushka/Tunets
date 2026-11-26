import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/widgets/info_chips.dart';
import '../photos/bloc/photo_sync_bloc.dart';
import 'bloc/trips_bloc.dart';

/// [SyncBadge] for the user's data: Offline when Firestore serves its
/// device cache, "Not synced yet" while changes or photos taken offline
/// wait for the server.
class TripsSyncBadge extends StatelessWidget {
  const TripsSyncBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final photosWaiting = context.select(
      (PhotoSyncBloc bloc) => bloc.state.waiting > 0,
    );
    final status = context.select((TripsBloc bloc) {
      final state = bloc.state;
      if (state.status != TripsStatus.success) return SyncStatus.synced;
      if (state.isOffline) return SyncStatus.offline;
      if (state.hasPendingWrites) return SyncStatus.pending;
      return SyncStatus.synced;
    });
    if (status == SyncStatus.synced && photosWaiting) {
      return const SyncBadge(status: SyncStatus.pending);
    }
    return SyncBadge(status: status);
  }
}
