import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/sync_status_badge.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../reports/presentation/reports_screen.dart';
import '../data/finance_repository.dart';
import 'transaction_form_sheet.dart';

class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  Future<void> _showBudgetDialog(
    BuildContext context,
    WidgetRef ref,
    List<FinanceCategoryModel> categories,
  ) async {
    final expenseCats = categories.where((c) => c.kind == 'expense').toList();
    if (expenseCats.isEmpty) return;

    var selectedCatId = expenseCats.first.id;
    final amountCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Atur Anggaran Bulanan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedCatId,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: expenseCats
                    .map((c) =>
                        DropdownMenuItem(value: c.id, child: Text(c.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selectedCatId = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Batas Bulanan',
                  prefixText: 'Rp ',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
                final uid = ref.read(authProvider).userId;
                if (amount <= 0 || uid == null) return;
                await ref.read(financeRepositoryProvider).upsertBudget(
                      userId: uid,
                      categoryId: selectedCatId,
                      amount: amount,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showWalletDialog(
    BuildContext context,
    WidgetRef ref, {
    WalletModel? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final balCtrl = TextEditingController(
      text: existing != null ? existing.initialBalance.toString() : '0',
    );
    var kind = existing?.kind ?? 'cash';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Tambah Wallet' : 'Ubah Saldo Awal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (existing == null) ...[
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Wallet'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Jenis'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'bank', child: Text('Bank')),
                    DropdownMenuItem(value: 'ewallet', child: Text('E-wallet')),
                    DropdownMenuItem(value: 'other', child: Text('Lainnya')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => kind = v);
                  },
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: balCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Saldo Awal',
                  prefixText: 'Rp ',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final bal = int.tryParse(balCtrl.text.trim()) ?? 0;
                final uid = ref.read(authProvider).userId;
                if (uid == null) return;
                if (existing != null) {
                  await ref
                      .read(financeRepositoryProvider)
                      .updateWalletInitialBalance(existing.id, bal);
                } else {
                  if (nameCtrl.text.trim().isEmpty) return;
                  await ref.read(financeRepositoryProvider).createWallet(
                        userId: uid,
                        name: nameCtrl.text,
                        kind: kind,
                        initialBalance: bal,
                      );
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallets = ref.watch(walletsProvider).value ?? const [];
    final categories = ref.watch(financeCategoriesProvider).value ?? const [];
    final budgets = ref.watch(currentMonthBudgetsProvider).value ?? const [];
    final txs = ref.watch(recentTransactionsProvider).value ?? const [];
    final totalBalance =
        wallets.fold<int>(0, (sum, w) => sum + w.currentBalance);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Keuangan (Personal)'),
        actions: [
          IconButton(
            tooltip: 'Laporan Keuangan',
            icon: const Icon(Icons.pie_chart_outline_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReportsScreen()),
            ),
          ),
          const ThemeToggleButton(),
          const SyncStatusBadge(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTransactionFormSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catat'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Total Balance & Wallets Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total Saldo',
                        style: Theme.of(context).textTheme.bodySmall),
                    TextButton.icon(
                      onPressed: () => _showWalletDialog(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Wallet'),
                    ),
                  ],
                ),
                Text(
                  formatIdr(totalBalance),
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: wallets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final w = wallets[idx];
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () =>
                            _showWalletDialog(context, ref, existing: w),
                        child: Container(
                          width: 152,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.paperElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: context.paperBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(w.name,
                                  style: Theme.of(context).textTheme.bodySmall),
                              const SizedBox(height: 4),
                              Text(
                                formatIdr(w.currentBalance),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Monthly Budgets (80% & 100% warnings per PRD)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Anggaran Bulan Ini',
                  style: Theme.of(context).textTheme.titleMedium),
              TextButton.icon(
                onPressed: () => _showBudgetDialog(context, ref, categories),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Atur'),
              ),
            ],
          ),
          if (budgets.isEmpty)
            AppCard(
              onTap: () => _showBudgetDialog(context, ref, categories),
              child: const Row(
                children: [
                  Icon(Icons.savings_outlined, color: AppTheme.textSecondary),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Belum ada anggaran bulanan. Ketuk untuk mengatur batas per kategori.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                ],
              ),
            )
          else
            ...budgets.map((b) {
              final barColor = b.isExceeded100
                  ? AppTheme.expenseRed
                  : (b.isWarning80
                      ? AppTheme.warningAmber
                      : AppTheme.incomeGreen);
              final pct = (b.ratio * 100).round();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: b.isExceeded100
                      ? AppTheme.expenseRed
                      : (b.isWarning80
                          ? AppTheme.warningAmber
                          : AppTheme.borderDark),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(b.categoryName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '${formatIdr(b.spent)} / ${formatIdr(b.amount)} ($pct%)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: barColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: b.ratio.clamp(0.0, 1.0),
                          minHeight: 6,
                          color: barColor,
                          backgroundColor: context.paperElevated,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 18),

          Text('Transaksi Terbaru',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (txs.isEmpty)
            AppCard(
              onTap: () => showTransactionFormSheet(context),
              child: const Row(
                children: [
                  Icon(Icons.receipt_long_rounded,
                      color: AppTheme.textSecondary),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Belum ada transaksi. Ketuk Catat untuk menambah pengeluaran pertama.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                ],
              ),
            )
          else
            ...txs.map((tx) {
              final isIncome = tx.type == 'income';
              final isTransfer = tx.type == 'transfer';
              final amountColor = isIncome
                  ? AppTheme.incomeGreen
                  : (isTransfer ? AppTheme.defaultAccent : AppTheme.expenseRed);
              final prefix = isIncome ? '+' : (isTransfer ? '⇄ ' : '-');

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Dismissible(
                  key: ValueKey(tx.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(
                      color: AppTheme.expenseRed.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                    ),
                    child: const Icon(Icons.delete_outline_rounded,
                        color: AppTheme.expenseRed),
                  ),
                  onDismissed: (_) => ref
                      .read(financeRepositoryProvider)
                      .softDeleteTransaction(tx.id),
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: amountColor.withValues(alpha: 0.16),
                          child: Icon(
                            isIncome
                                ? Icons.arrow_downward_rounded
                                : (isTransfer
                                    ? Icons.swap_horiz_rounded
                                    : Icons.arrow_upward_rounded),
                            color: amountColor,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tx.categoryName ??
                                    (isTransfer ? 'Transfer' : 'Transaksi'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              Text(
                                [
                                  if (tx.walletName != null) tx.walletName!,
                                  if (tx.note != null && tx.note!.isNotEmpty)
                                    tx.note!,
                                  formatShortDate(tx.occurredAt),
                                ].join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$prefix${formatIdr(tx.amount)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: amountColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
