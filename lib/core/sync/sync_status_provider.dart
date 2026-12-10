import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:powersync/powersync.dart';

import '../auth/auth_provider.dart';
import '../config/app_env.dart';
import '../db/powersync_db.dart';

enum AppSyncState { synced, pending, offlineLocal, error }

class SyncBadgeInfo {
  final AppSyncState state;
  final int pendingCount;
  final String label;
  final String? errorMessage;

  const SyncBadgeInfo({
    required this.state,
    this.pendingCount = 0,
    required this.label,
    this.errorMessage,
  });
}

final powerSyncStatusProvider = StreamProvider<SyncStatus>((ref) async* {
  yield db.currentStatus;
  yield* db.statusStream;
});

final pendingCrudCountProvider = StreamProvider<int>((ref) {
  return db
      .watch('SELECT count(*) AS cnt FROM ps_crud')
      .map((rows) => rows.isEmpty ? 0 : (rows.first['cnt'] as int? ?? 0));
});

final syncBadgeProvider = Provider<SyncBadgeInfo>((ref) {
  final auth = ref.watch(authProvider);
  if (auth.isOfflineDemo || !AppEnv.hasPowerSyncConfig) {
    return const SyncBadgeInfo(
      state: AppSyncState.offlineLocal,
      label: 'Offline Lokal',
    );
  }

  final status = ref.watch(powerSyncStatusProvider).value;
  final pending = ref.watch(pendingCrudCountProvider).value ?? 0;

  if (status?.anyError != null) {
    return SyncBadgeInfo(
      state: AppSyncState.error,
      pendingCount: pending,
      label: 'Gagal sync',
      errorMessage: status!.anyError.toString(),
    );
  }

  if (status == null || !status.connected || pending > 0) {
    return SyncBadgeInfo(
      state: AppSyncState.pending,
      pendingCount: pending,
      label: pending > 0 ? 'Menunggu ($pending)' : 'Menunggu jaringan',
    );
  }

  return const SyncBadgeInfo(
    state: AppSyncState.synced,
    label: 'Tersinkron',
  );
});
