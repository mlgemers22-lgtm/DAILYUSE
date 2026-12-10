import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../data/finance_repository.dart';

/// PRD target: Log an expense in <= 3 taps from Home (FAB -> Transaksi -> Nominal + Simpan).
Future<void> showTransactionFormSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _TransactionFormSheet(),
  );
}

class _TransactionFormSheet extends ConsumerStatefulWidget {
  const _TransactionFormSheet();

  @override
  ConsumerState<_TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<_TransactionFormSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _type = 'expense';
  String? _selectedWalletId;
  String? _selectedToWalletId;
  String? _selectedCategoryId;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(
    List<WalletModel> wallets,
    List<FinanceCategoryModel> categories,
  ) async {
    final raw = _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    final amount = int.tryParse(raw) ?? 0;
    if (amount <= 0 || wallets.isEmpty) return;

    final auth = ref.read(authProvider);
    if (auth.userId == null) return;

    final walletId = _selectedWalletId ?? wallets.first.id;
    String? toWalletId;
    if (_type == 'transfer') {
      toWalletId = _selectedToWalletId ??
          wallets.firstWhere((w) => w.id != walletId, orElse: () => wallets.first).id;
      if (toWalletId == walletId) return;
    }

    final filteredCats = categories.where((c) => c.kind == _type).toList();
    final categoryId = _type == 'transfer'
        ? null
        : (_selectedCategoryId ??
            (filteredCats.isNotEmpty ? filteredCats.first.id : null));

    final warningMsg = await ref.read(financeRepositoryProvider).createTransaction(
          userId: auth.userId!,
          type: _type,
          amount: amount,
          walletId: walletId,
          toWalletId: toWalletId,
          categoryId: categoryId,
          note: _noteCtrl.text,
        );

    if (mounted) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      if (warningMsg != null) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.warningAmber,
            content: Text(
              warningMsg,
              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallets = ref.watch(walletsProvider).value ?? const [];
    final categories = ref.watch(financeCategoriesProvider).value ?? const [];
    final filteredCats = categories.where((c) => c.kind == _type).toList();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final effectiveWalletId =
        _selectedWalletId ?? (wallets.isNotEmpty ? wallets.first.id : null);
    final effectiveCatId = _selectedCategoryId ??
        (filteredCats.isNotEmpty ? filteredCats.first.id : null);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Catat Transaksi', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'expense', label: Text('Keluar')),
                ButtonSegment(value: 'income', label: Text('Masuk')),
                ButtonSegment(value: 'transfer', label: Text('Transfer')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() {
                _type = s.first;
                _selectedCategoryId = null;
              }),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: Theme.of(context).textTheme.headlineMedium,
              decoration: const InputDecoration(
                prefixText: 'Rp ',
                hintText: '25000',
              ),
            ),
            const SizedBox(height: 12),
            if (wallets.isNotEmpty) ...[
              Text(
                _type == 'transfer' ? 'Dari Wallet' : 'Wallet',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: wallets
                    .map(
                      (w) => ChoiceChip(
                        label: Text(w.name),
                        selected: effectiveWalletId == w.id,
                        onSelected: (_) => setState(() => _selectedWalletId = w.id),
                      ),
                    )
                    .toList(),
              ),
            ],
            if (_type == 'transfer' && wallets.length > 1) ...[
              const SizedBox(height: 10),
              Text('Ke Wallet', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: wallets
                    .where((w) => w.id != effectiveWalletId)
                    .map(
                      (w) => ChoiceChip(
                        label: Text(w.name),
                        selected: _selectedToWalletId == w.id,
                        onSelected: (_) =>
                            setState(() => _selectedToWalletId = w.id),
                      ),
                    )
                    .toList(),
              ),
            ],
            if (_type != 'transfer' && filteredCats.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Kategori', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: filteredCats
                    .map(
                      (c) => ChoiceChip(
                        label: Text(c.name),
                        selected: effectiveCatId == c.id,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryId = c.id),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                hintText: 'Catatan (opsional), misal: Makan siang',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _type == 'income'
                    ? AppTheme.incomeGreen
                    : (_type == 'expense'
                        ? AppTheme.expenseRed
                        : AppTheme.defaultAccent),
              ),
              onPressed: () => _save(wallets, categories),
              child: const Text('Simpan Transaksi'),
            ),
          ],
        ),
      ),
    );
  }
}
