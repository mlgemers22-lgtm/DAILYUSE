import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_env.dart';
import '../utils/formatters.dart';
import 'schema.dart';

/// Singleton PowerSync database instance (all UI reads from this local SQLite DB).
late final PowerSyncDatabase db;

/// Fixed UUID used when testing offline without a Supabase account yet.
const String kOfflineLocalUserId = '00000000-0000-0000-0000-000000000001';
const String kOfflinePersonalWsId = '00000000-0000-0000-0000-000000000010';

/// Postgres error codes that are fatal and should not be retried indefinitely.
final RegExp _fatalResponseCodes = RegExp(r'^(22|23|42501)');

class SupabaseConnector extends PowerSyncBackendConnector {
  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    if (!AppEnv.hasSupabaseConfig || !AppEnv.hasPowerSyncConfig) {
      return null;
    }
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      return null;
    }
    return PowerSyncCredentials(
      endpoint: AppEnv.powersyncUrl,
      token: session.accessToken,
      userId: session.user.id,
      expiresAt: session.expiresAt != null
          ? DateTime.fromMillisecondsSinceEpoch(session.expiresAt! * 1000)
          : null,
    );
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    if (!AppEnv.hasSupabaseConfig) return;

    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) return;

    final rest = Supabase.instance.client.rest;
    try {
      for (final op in transaction.crud) {
        final table = rest.from(op.table);
        final data = Map<String, dynamic>.of(op.opData ?? {});
        const compositeTables = {'workspace_members', 'entity_labels'};
        if (!compositeTables.contains(op.table)) {
          data['id'] = op.id;
        }

        if (op.op == UpdateType.put) {
          await table.upsert(data);
        } else if (op.op == UpdateType.patch) {
          if (compositeTables.contains(op.table)) continue;
          await table.update(op.opData!).eq('id', op.id);
        } else if (op.op == UpdateType.delete) {
          if (compositeTables.contains(op.table)) continue;
          await table.delete().eq('id', op.id);
        }
      }
      await transaction.complete();
    } on PostgrestException catch (e) {
      if (e.code != null && _fatalResponseCodes.hasMatch(e.code!)) {
        debugPrint('[PowerSync] Fatal upload error (${e.code}): ${e.message}');
        await transaction.complete();
      } else {
        rethrow;
      }
    }
  }
}

Future<void> openLocalDatabase() async {
  final dir = await getApplicationSupportDirectory();
  final dbPath = p.join(dir.path, 'dailyuse.db');
  db = PowerSyncDatabase(schema: schema, path: dbPath);
  await db.initialize();
}

Future<void> connectPowerSyncIfReady() async {
  if (AppEnv.hasSupabaseConfig && AppEnv.hasPowerSyncConfig) {
    final session = Supabase.instance.client.auth.currentSession;
    if (session != null) {
      db.connect(connector: SupabaseConnector());
    }
  }
}

/// Ensures the local SQLite database has a Personal Workspace, default wallets,
/// and default finance categories when running in Offline Local Mode (or before
/// the first remote sync completes).
Future<void> ensureLocalSeedData(String userId, {String displayName = 'Pengguna'}) async {
  final now = DateTime.now().toUtc().toIso8601String();

  final existingProfile = await db.getOptional(
    'SELECT id FROM profiles WHERE id = ?',
    [userId],
  );
  if (existingProfile == null) {
    await db.execute(
      '''INSERT INTO profiles (id, display_name, timezone, created_at, updated_at)
         VALUES (?, ?, 'Asia/Makassar', ?, ?)''',
      [userId, displayName, now, now],
    );
  }

  final existingWs = await db.getOptional(
    "SELECT id FROM workspaces WHERE owner_id = ? AND type = 'personal' AND deleted_at IS NULL",
    [userId],
  );
  if (existingWs == null) {
    final wsId = userId == kOfflineLocalUserId ? kOfflinePersonalWsId : generateId();
    await db.execute(
      '''INSERT INTO workspaces (id, name, type, color, owner_id, created_at, updated_at)
         VALUES (?, 'Personal', 'personal', '#2F6FED', ?, ?, ?)''',
      [wsId, userId, now, now],
    );
    await db.execute(
      '''INSERT INTO workspace_members (id, workspace_id, user_id, role, display_name, joined_at)
         VALUES (?, ?, ?, 'owner', ?, ?)''',
      [generateId(), wsId, userId, displayName, now],
    );
  }

  final existingWallets = await db.getOptional(
    'SELECT id FROM wallets WHERE user_id = ? AND deleted_at IS NULL LIMIT 1',
    [userId],
  );
  if (existingWallets == null) {
    final defaultWallets = [
      ('Cash', 'cash', 500000),
      ('Bank', 'bank', 2500000),
      ('E-wallet', 'ewallet', 350000),
    ];
    for (final w in defaultWallets) {
      await db.execute(
        '''INSERT INTO wallets (id, user_id, name, kind, initial_balance, is_archived, updated_at)
           VALUES (?, ?, ?, ?, ?, 0, ?)''',
        [generateId(), userId, w.$1, w.$2, w.$3, now],
      );
    }
  }

  final existingCats = await db.getOptional(
    'SELECT id FROM finance_categories WHERE user_id = ? AND deleted_at IS NULL LIMIT 1',
    [userId],
  );
  if (existingCats == null) {
    final cats = [
      ('Makan', 'expense', 'restaurant', '#F97316'),
      ('Transport', 'expense', 'directions_car', '#3B82F6'),
      ('Belanja', 'expense', 'shopping_bag', '#EC4899'),
      ('Tagihan', 'expense', 'receipt_long', '#EF4444'),
      ('Hiburan', 'expense', 'movie', '#8B5CF6'),
      ('Kesehatan', 'expense', 'medical_services', '#10B981'),
      ('Pendidikan', 'expense', 'school', '#06B6D4'),
      ('Lainnya', 'expense', 'category', '#64748B'),
      ('Gaji', 'income', 'payments', '#22C55E'),
      ('Freelance', 'income', 'work', '#14B8A6'),
      ('Bonus', 'income', 'card_giftcard', '#EAB308'),
      ('Lainnya', 'income', 'account_balance_wallet', '#64748B'),
    ];
    for (final c in cats) {
      await db.execute(
        '''INSERT INTO finance_categories (id, user_id, name, kind, icon, color, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)''',
        [generateId(), userId, c.$1, c.$2, c.$3, c.$4, now],
      );
    }
  }
}
