import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/db/powersync_db.dart';
import '../../../core/utils/formatters.dart';

/// Pure function for unit testing wallet balance calculation (PRD requirement).
int calculateWalletBalance({
  required int initialBalance,
  required String walletId,
  required Iterable<({String type, int amount, String walletId, String? toWalletId})>
      transactions,
}) {
  var balance = initialBalance;
  for (final tx in transactions) {
    if (tx.type == 'income' && tx.walletId == walletId) {
      balance += tx.amount;
    } else if (tx.type == 'expense' && tx.walletId == walletId) {
      balance -= tx.amount;
    } else if (tx.type == 'transfer') {
      if (tx.walletId == walletId) balance -= tx.amount;
      if (tx.toWalletId == walletId) balance += tx.amount;
    }
  }
  return balance;
}

class WalletModel {
  final String id;
  final String name;
  final String kind;
  final int initialBalance;
  final int currentBalance;

  const WalletModel({
    required this.id,
    required this.name,
    required this.kind,
    required this.initialBalance,
    required this.currentBalance,
  });

  factory WalletModel.fromRow(Map<String, dynamic> r) => WalletModel(
        id: r['id'] as String,
        name: (r['name'] as String?) ?? 'Wallet',
        kind: (r['kind'] as String?) ?? 'cash',
        initialBalance: (r['initial_balance'] as int?) ?? 0,
        currentBalance: (r['current_balance'] as int?) ?? 0,
      );
}

class FinanceCategoryModel {
  final String id;
  final String name;
  final String kind; // income | expense
  final String? icon;
  final String? color;

  const FinanceCategoryModel({
    required this.id,
    required this.name,
    required this.kind,
    this.icon,
    this.color,
  });

  factory FinanceCategoryModel.fromRow(Map<String, dynamic> r) =>
      FinanceCategoryModel(
        id: r['id'] as String,
        name: (r['name'] as String?) ?? 'Lainnya',
        kind: (r['kind'] as String?) ?? 'expense',
        icon: r['icon'] as String?,
        color: r['color'] as String?,
      );
}

class TransactionModel {
  final String id;
  final String type; // income | expense | transfer
  final int amount;
  final String walletId;
  final String? walletName;
  final String? toWalletId;
  final String? categoryId;
  final String? categoryName;
  final String? categoryColor;
  final DateTime occurredAt;
  final String? note;

  const TransactionModel({
    required this.id,
    required this.type,
    required this.amount,
    required this.walletId,
    this.walletName,
    this.toWalletId,
    this.categoryId,
    this.categoryName,
    this.categoryColor,
    required this.occurredAt,
    this.note,
  });

  factory TransactionModel.fromRow(Map<String, dynamic> r) => TransactionModel(
        id: r['id'] as String,
        type: (r['type'] as String?) ?? 'expense',
        amount: (r['amount'] as int?) ?? 0,
        walletId: (r['wallet_id'] as String?) ?? '',
        walletName: r['wallet_name'] as String?,
        toWalletId: r['to_wallet_id'] as String?,
        categoryId: r['category_id'] as String?,
        categoryName: r['category_name'] as String?,
        categoryColor: r['category_color'] as String?,
        occurredAt: parseIsoLocal(r['occurred_at']) ?? DateTime.now(),
        note: r['note'] as String?,
      );
}

class BudgetModel {
  final String id;
  final String categoryId;
  final String categoryName;
  final String? categoryColor;
  final String periodMonth; // YYYY-MM-01
  final int amount;
  final int spent;

  const BudgetModel({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    this.categoryColor,
    required this.periodMonth,
    required this.amount,
    required this.spent,
  });

  double get ratio => amount <= 0 ? 0.0 : spent / amount;
  int get remaining => amount - spent;
  bool get isWarning80 => ratio >= 0.8 && ratio < 1.0;
  bool get isExceeded100 => ratio >= 1.0;

  factory BudgetModel.fromRow(Map<String, dynamic> r) => BudgetModel(
        id: r['id'] as String,
        categoryId: (r['category_id'] as String?) ?? '',
        categoryName: (r['category_name'] as String?) ?? 'Kategori',
        categoryColor: r['category_color'] as String?,
        periodMonth: (r['period_month'] as String?) ?? '',
        amount: (r['amount'] as int?) ?? 0,
        spent: (r['spent'] as int?) ?? 0,
      );
}

String currentPeriodMonthKey([DateTime? refDate]) {
  final d = refDate ?? DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-01';
}

/// PRD rule: Wallet balance is ALWAYS recalculated from initial_balance + all transactions.
final walletsProvider = StreamProvider<List<WalletModel>>((ref) {
  final auth = ref.watch(authProvider);
  if (!auth.isSignedIn) return Stream.value(const []);
  return db
      .watch(
        '''SELECT
             w.id,
             w.name,
             w.kind,
             w.initial_balance,
             w.initial_balance
               + COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.wallet_id = w.id AND t.type = 'income' AND t.deleted_at IS NULL), 0)
               - COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.wallet_id = w.id AND t.type = 'expense' AND t.deleted_at IS NULL), 0)
               - COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.wallet_id = w.id AND t.type = 'transfer' AND t.deleted_at IS NULL), 0)
               + COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.to_wallet_id = w.id AND t.type = 'transfer' AND t.deleted_at IS NULL), 0)
               AS current_balance
           FROM wallets w
           WHERE w.user_id = ? AND w.deleted_at IS NULL AND w.is_archived = 0
           ORDER BY w.name ASC''',
        parameters: [auth.userId],
      )
      .map((rows) => rows.map(WalletModel.fromRow).toList());
});

final financeCategoriesProvider =
    StreamProvider<List<FinanceCategoryModel>>((ref) {
  final auth = ref.watch(authProvider);
  if (!auth.isSignedIn) return Stream.value(const []);
  return db
      .watch(
        '''SELECT * FROM finance_categories
           WHERE user_id = ? AND deleted_at IS NULL
           ORDER BY kind ASC, name ASC''',
        parameters: [auth.userId],
      )
      .map((rows) => rows.map(FinanceCategoryModel.fromRow).toList());
});

final recentTransactionsProvider = StreamProvider<List<TransactionModel>>((ref) {
  final auth = ref.watch(authProvider);
  if (!auth.isSignedIn) return Stream.value(const []);
  return db
      .watch(
        '''SELECT t.*,
             w.name AS wallet_name,
             c.name AS category_name,
             c.color AS category_color
           FROM transactions t
           LEFT JOIN wallets w ON w.id = t.wallet_id
           LEFT JOIN finance_categories c ON c.id = t.category_id
           WHERE t.user_id = ? AND t.deleted_at IS NULL
           ORDER BY t.occurred_at DESC
           LIMIT 500''',
        parameters: [auth.userId],
      )
      .map((rows) => rows.map(TransactionModel.fromRow).toList());
});

final currentMonthBudgetsProvider = StreamProvider<List<BudgetModel>>((ref) {
  final auth = ref.watch(authProvider);
  if (!auth.isSignedIn) return Stream.value(const []);
  final now = DateTime.now();
  final period = currentPeriodMonthKey(now);
  final monthPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}%';

  return db
      .watch(
        '''SELECT b.*,
             c.name AS category_name,
             c.color AS category_color,
             COALESCE((
               SELECT SUM(t.amount)
               FROM transactions t
               WHERE t.user_id = b.user_id
                 AND t.category_id = b.category_id
                 AND t.type = 'expense'
                 AND t.deleted_at IS NULL
                 AND t.occurred_at LIKE ?
             ), 0) AS spent
           FROM budgets b
           LEFT JOIN finance_categories c ON c.id = b.category_id
           WHERE b.user_id = ? AND b.period_month = ? AND b.deleted_at IS NULL
           ORDER BY c.name ASC''',
        parameters: [monthPrefix, auth.userId, period],
      )
      .map((rows) => rows.map(BudgetModel.fromRow).toList());
});

class FinanceRepository {
  /// Returns an optional budget threshold warning message (80% or 100%) per PRD.
  Future<String?> createTransaction({
    required String userId,
    required String type,
    required int amount,
    required String walletId,
    String? toWalletId,
    String? categoryId,
    DateTime? occurredAt,
    String? note,
  }) async {
    if (amount <= 0) return null;
    final now = DateTime.now().toUtc().toIso8601String();
    final txDate = occurredAt ?? DateTime.now();

    await db.execute(
      '''INSERT INTO transactions (
           id, user_id, type, amount, wallet_id, to_wallet_id,
           category_id, occurred_at, note, created_at, updated_at
         ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        generateId(),
        userId,
        type,
        amount,
        walletId,
        toWalletId,
        categoryId,
        txDate.toUtc().toIso8601String(),
        note?.trim(),
        now,
        now,
      ],
    );

    if (type == 'expense' && categoryId != null) {
      return _checkBudgetAlert(userId, categoryId, txDate);
    }
    return null;
  }

  Future<String?> _checkBudgetAlert(
    String userId,
    String categoryId,
    DateTime date,
  ) async {
    final period = currentPeriodMonthKey(date);
    final budgetRow = await db.getOptional(
      '''SELECT b.amount, c.name AS category_name
         FROM budgets b
         LEFT JOIN finance_categories c ON c.id = b.category_id
         WHERE b.user_id = ? AND b.category_id = ? AND b.period_month = ? AND b.deleted_at IS NULL''',
      [userId, categoryId, period],
    );
    if (budgetRow == null) return null;

    final budgetAmount = (budgetRow['amount'] as int?) ?? 0;
    if (budgetAmount <= 0) return null;

    final monthPrefix = '${date.year}-${date.month.toString().padLeft(2, '0')}%';
    final spentRow = await db.get(
      '''SELECT COALESCE(SUM(amount), 0) AS spent
         FROM transactions
         WHERE user_id = ? AND category_id = ? AND type = 'expense'
           AND deleted_at IS NULL AND occurred_at LIKE ?''',
      [userId, categoryId, monthPrefix],
    );
    final spent = (spentRow['spent'] as int?) ?? 0;
    final pct = (spent / budgetAmount * 100).round();
    final catName = (budgetRow['category_name'] as String?) ?? 'Kategori';

    if (pct >= 100) {
      return 'Peringatan: Anggaran $catName mencapai $pct% (${formatIdr(spent)} / ${formatIdr(budgetAmount)})!';
    }
    if (pct >= 80) {
      return 'Perhatian: Anggaran $catName sudah terpakai $pct% (${formatIdr(spent)} / ${formatIdr(budgetAmount)}).';
    }
    return null;
  }

  Future<void> softDeleteTransaction(String id) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE transactions SET deleted_at = ?, updated_at = ? WHERE id = ?',
      [now, now, id],
    );
  }

  Future<void> upsertBudget({
    required String userId,
    required String categoryId,
    required int amount,
    DateTime? month,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final period = currentPeriodMonthKey(month);

    final existing = await db.getOptional(
      '''SELECT id FROM budgets
         WHERE user_id = ? AND category_id = ? AND period_month = ?''',
      [userId, categoryId, period],
    );

    if (existing != null) {
      await db.execute(
        'UPDATE budgets SET amount = ?, deleted_at = NULL, updated_at = ? WHERE id = ?',
        [amount, now, existing['id']],
      );
    } else {
      await db.execute(
        '''INSERT INTO budgets (id, user_id, category_id, period_month, amount, updated_at)
           VALUES (?, ?, ?, ?, ?, ?)''',
        [generateId(), userId, categoryId, period, amount, now],
      );
    }
  }

  Future<void> createWallet({
    required String userId,
    required String name,
    required String kind,
    required int initialBalance,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      '''INSERT INTO wallets (id, user_id, name, kind, initial_balance, is_archived, updated_at)
         VALUES (?, ?, ?, ?, ?, 0, ?)''',
      [generateId(), userId, name.trim(), kind, initialBalance, now],
    );
  }

  Future<void> updateWalletInitialBalance(String walletId, int initialBalance) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE wallets SET initial_balance = ?, updated_at = ? WHERE id = ?',
      [initialBalance, now, walletId],
    );
  }
}

final financeRepositoryProvider =
    Provider<FinanceRepository>((_) => FinanceRepository());
