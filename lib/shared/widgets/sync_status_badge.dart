import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/powersync_db.dart';
import '../../core/sync/sync_status_provider.dart';
import '../../core/theme/app_theme.dart';

/// PRD requirement: Top-right sync status indicator showing
/// Tersinkron, Menunggu jaringan (with pending count), or Gagal sync with retry.
class SyncStatusBadge extends ConsumerWidget {
  const SyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(syncBadgeProvider);

    final (Color color, IconData icon) = switch (info.state) {
      AppSyncState.synced => (AppTheme.incomeGreen, Icons.cloud_done_rounded),
      AppSyncState.pending => (AppTheme.warningAmber, Icons.cloud_upload_rounded),
      AppSyncState.offlineLocal => (AppTheme.textSecondary, Icons.offline_pin_rounded),
      AppSyncState.error => (AppTheme.expenseRed, Icons.sync_problem_rounded),
    };

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          if (info.state == AppSyncState.error) {
            connectPowerSyncIfReady();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Gagal sync: ${info.errorMessage ?? "unknown"}. Mencoba ulang...',
                ),
              ),
            );
          } else {
            final raw = db.currentStatus;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  info.state == AppSyncState.offlineLocal
                      ? 'Berjalan offline di SQLite lokal. Isi file .env untuk sync Supabase + PowerSync.'
                      : 'Status: ${info.label} (connected=${raw.connected}, connecting=${raw.connecting}, synced=${raw.hasSynced})',
                ),
              ),
            );
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                info.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              if (info.state == AppSyncState.error) ...[
                const SizedBox(width: 4),
                Icon(Icons.refresh_rounded, size: 13, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
