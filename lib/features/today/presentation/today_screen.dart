import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/sync_status_badge.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../finance/data/finance_repository.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../notes/presentation/note_form_sheet.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/presentation/task_form_sheet.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  void _showQuickAddMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Tambah Cepat', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded,
                    color: AppTheme.defaultAccent),
                title: const Text('Tugas Baru'),
                subtitle: const Text('Dengan checklist & jadwal opsional'),
                onTap: () {
                  Navigator.pop(ctx);
                  showTaskFormSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.note_add_outlined,
                    color: AppTheme.warningAmber),
                title: const Text('Catatan Baru'),
                subtitle: const Text('Catatan bebas & checklist inline'),
                onTap: () {
                  Navigator.pop(ctx);
                  showNoteFormSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined,
                    color: AppTheme.incomeGreen),
                title: const Text('Transaksi Baru'),
                subtitle: const Text('Catat pengeluaran/pemasukan cepat'),
                onTap: () {
                  Navigator.pop(ctx);
                  showTransactionFormSheet(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _greeting(DateTime now) {
    if (now.hour < 11) return 'Selamat pagi';
    if (now.hour < 15) return 'Selamat siang';
    if (now.hour < 19) return 'Selamat sore';
    return 'Selamat malam';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final ws = ref.watch(currentWorkspaceProvider);
    final accent = AppTheme.parseHexColor(ws?.color);
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final txs = ref.watch(recentTransactionsProvider).value ?? const [];
    final now = DateTime.now();

    bool isSameDay(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;

    final todayAgenda = tasks
        .where((t) => t.startAt != null && isSameDay(t.startAt!, now))
        .toList()
      ..sort((a, b) => a.startAt!.compareTo(b.startAt!));

    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final dueOrOverdue = tasks.where((t) {
      if (t.dueAt == null) return false;
      return !t.dueAt!.isAfter(endOfToday);
    }).toList();

    final todayExpense = txs
        .where((t) => t.type == 'expense' && isSameDay(t.occurredAt, now))
        .fold<int>(0, (sum, t) => sum + t.amount);
    final monthExpense = txs
        .where((t) =>
            t.type == 'expense' &&
            t.occurredAt.year == now.year &&
            t.occurredAt.month == now.month)
        .fold<int>(0, (sum, t) => sum + t.amount);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${_greeting(now)}, ${auth.displayName.split(' ').first}'),
            Text(
              '${formatFullDate(now)} • ${ws?.name ?? 'Personal'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: const [ThemeToggleButton(), SyncStatusBadge()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showQuickAddMenu(context),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('Tulis'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Section 1: Ringkasan Keuangan Hari Ini (Warm pastel paper sheet)
          AppCard(
            backgroundColor: context.stickyColor(0),
            onTap: () => showTransactionFormSheet(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Pengeluaran Hari Ini',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Icon(Icons.add_circle_outline_rounded,
                        size: 18, color: context.inkSecondary),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  formatIdr(todayExpense),
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        color: todayExpense > 0
                            ? AppTheme.expenseRed
                            : context.inkPrimary,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Total bulan ini: ${formatIdr(monthExpense)} • Ketuk untuk catat cepat',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Section 2: Agenda Hari Ini
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Agenda Hari Ini',
                  style: Theme.of(context).textTheme.titleMedium),
              Text('${todayAgenda.length} jadwal',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 8),
          if (todayAgenda.isEmpty)
            AppCard(
              onTap: () => showTaskFormSheet(context, initialStart: now),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, color: context.inkSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Belum ada blok jadwal hari ini. Ketuk untuk menjadwalkan tugas.',
                      style: TextStyle(color: context.inkSecondary),
                    ),
                  ),
                ],
              ),
            )
          else
            ...todayAgenda.map((task) {
              final isOngoing = task.startAt != null &&
                  task.endAt != null &&
                  now.isAfter(task.startAt!) &&
                  now.isBefore(task.endAt!);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  accentStripColor: isOngoing ? accent : accent.withValues(alpha: 0.45),
                  borderColor: isOngoing ? accent : null,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatTime(task.startAt!),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          if (task.endAt != null)
                            Text(
                              formatTime(task.endAt!),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Opacity(
                          opacity: task.isDone ? 0.5 : 1.0,
                          child: Text(
                            task.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: task.isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      if (isOngoing)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Berlangsung',
                            style: TextStyle(
                              fontSize: 11,
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 18),

          // Section 3: Tugas Jatuh Tempo Hari Ini & Terlambat
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Tugas Hari Ini & Terlambat',
                  style: Theme.of(context).textTheme.titleMedium),
              Text('${dueOrOverdue.length} tugas',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 8),
          if (dueOrOverdue.isEmpty)
            AppCard(
              backgroundColor: context.stickyColor(1),
              onTap: () => showTaskFormSheet(context),
              child: Row(
                children: [
                  const Icon(Icons.task_alt_rounded,
                      color: AppTheme.incomeGreen),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Semua tugas beres! Ketuk untuk mencatat tugas baru.',
                      style: TextStyle(color: context.inkSecondary),
                    ),
                  ),
                ],
              ),
            )
          else
            ...dueOrOverdue.map((task) {
              final isOverdue = !task.isDone &&
                  task.dueAt != null &&
                  task.dueAt!.isBefore(
                    DateTime(now.year, now.month, now.day),
                  );
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: CheckboxListTile(
                    value: task.isDone,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (_) {
                      if (auth.userId != null) {
                        ref
                            .read(taskRepositoryProvider)
                            .toggleTaskDone(task, auth.userId!);
                      }
                    },
                    title: Text(
                      task.title,
                      style: TextStyle(
                        decoration:
                            task.isDone ? TextDecoration.lineThrough : null,
                        color: task.isDone
                            ? context.inkSecondary
                            : context.inkPrimary,
                      ),
                    ),
                    subtitle: Row(
                      children: [
                        if (isOverdue)
                          const Text(
                            'Terlambat • ',
                            style: TextStyle(
                              color: AppTheme.expenseRed,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (task.totalItems > 0)
                          Text(
                            '${task.doneItems}/${task.totalItems} sub-item (${(task.progress * 100).round()}%)',
                            style: Theme.of(context).textTheme.bodySmall,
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
