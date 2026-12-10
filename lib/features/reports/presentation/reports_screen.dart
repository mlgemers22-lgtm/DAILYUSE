import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/app_card.dart';
import '../../finance/data/finance_repository.dart';
import '../../tasks/data/task_repository.dart';

/// PRD Module 6: 4 Laporan Offline (dihitung 100% dari SQLite lokal):
/// 1. Pengeluaran per kategori (Donut chart + daftar nominal & persentase, pilih bulan)
/// 2. Arus kas (Bar chart pemasukan vs pengeluaran 6 bulan terakhir)
/// 3. Produktivitas tugas (Jumlah tugas selesai & rata-rata keterlambatan 4 minggu terakhir)
/// 4. Jam kerja terjadwal (Total jam blok kalender mingguan / bulanan)
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _monthlyHours = false;

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(recentTransactionsProvider).value ?? const [];
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final ws = ref.watch(currentWorkspaceProvider);

    // 1. Pengeluaran per kategori untuk bulan terpilih
    final monthExpenses = txs.where((t) =>
        t.type == 'expense' &&
        t.occurredAt.year == _selectedMonth.year &&
        t.occurredAt.month == _selectedMonth.month);
    final byCategory = <String, ({int total, Color color})>{};
    var totalMonthExpense = 0;
    for (final tx in monthExpenses) {
      final name = tx.categoryName ?? 'Lainnya';
      final color = AppTheme.parseHexColor(tx.categoryColor);
      final prev = byCategory[name];
      byCategory[name] = (total: (prev?.total ?? 0) + tx.amount, color: color);
      totalMonthExpense += tx.amount;
    }
    final catEntries = byCategory.entries.toList()
      ..sort((a, b) => b.value.total.compareTo(a.value.total));

    // 2. Arus kas 6 bulan terakhir
    final now = DateTime.now();
    final cashflowMonths = List.generate(6, (i) {
      final d = DateTime(now.year, now.month - (5 - i), 1);
      var inc = 0;
      var exp = 0;
      for (final tx in txs) {
        if (tx.occurredAt.year == d.year && tx.occurredAt.month == d.month) {
          if (tx.type == 'income') inc += tx.amount;
          if (tx.type == 'expense') exp += tx.amount;
        }
      }
      return (
        label: DateFormat('MMM', 'id_ID').format(d),
        income: inc,
        expense: exp,
      );
    });
    final maxCashflow = cashflowMonths.fold<int>(
      1,
      (m, e) => math.max(m, math.max(e.income, e.expense)),
    );

    // 3. Produktivitas tugas 4 minggu terakhir
    final fourWeeksAgo = now.subtract(const Duration(days: 28));
    final completed4w = tasks.where((t) =>
        t.isDone &&
        t.completedAt != null &&
        !t.completedAt!.isBefore(fourWeeksAgo)).toList();
    var lateCount = 0;
    var totalLateHours = 0.0;
    for (final t in completed4w) {
      if (t.dueAt != null && t.completedAt!.isAfter(t.dueAt!)) {
        lateCount++;
        totalLateHours += t.completedAt!.difference(t.dueAt!).inMinutes / 60.0;
      }
    }
    final avgLateHours = lateCount == 0 ? 0.0 : totalLateHours / lateCount;
    final avgPerDay = completed4w.length / 28.0;

    // 4. Jam kerja terjadwal (mingguan atau bulanan)
    final periodStart = _monthlyHours
        ? DateTime(now.year, now.month, 1)
        : now.subtract(Duration(days: now.weekday - 1));
    final scheduledMinutes = tasks
        .where((t) =>
            t.startAt != null &&
            t.endAt != null &&
            !t.startAt!.isBefore(periodStart))
        .fold<int>(
          0,
          (sum, t) => sum + t.endAt!.difference(t.startAt!).inMinutes.clamp(0, 1440),
        );
    final scheduledHours = scheduledMinutes / 60.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Laporan (Offline)')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // Report 1: Pengeluaran per Kategori (Donut)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('1. Pengeluaran per Kategori',
                        style: Theme.of(context).textTheme.titleMedium),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => setState(() {
                            _selectedMonth = DateTime(
                              _selectedMonth.year,
                              _selectedMonth.month - 1,
                            );
                          }),
                        ),
                        Text(
                          DateFormat('MMM yyyy', 'id_ID').format(_selectedMonth),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => setState(() {
                            _selectedMonth = DateTime(
                              _selectedMonth.year,
                              _selectedMonth.month + 1,
                            );
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (catEntries.isEmpty)
                  Text('Belum ada pengeluaran di bulan ini.',
                      style: Theme.of(context).textTheme.bodySmall)
                else ...[
                  Center(
                    child: SizedBox(
                      width: 170,
                      height: 170,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(170, 170),
                            painter: _DonutChartPainter(
                              slices: catEntries
                                  .map((e) => (
                                        value: e.value.total.toDouble(),
                                        color: e.value.color,
                                      ))
                                  .toList(),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Total',
                                  style: Theme.of(context).textTheme.bodySmall),
                              Text(
                                formatIdr(totalMonthExpense),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...catEntries.map((e) {
                    final pct = totalMonthExpense == 0
                        ? 0
                        : (e.value.total / totalMonthExpense * 100).round();
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: e.value.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(e.key)),
                          Text(
                            '${formatIdr(e.value.total)} ($pct%)',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Report 2: Arus Kas 6 Bulan Terakhir (Bar Chart)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('2. Arus Kas (6 Bulan Terakhir)',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                const Row(
                  children: [
                    Icon(Icons.square_rounded,
                        size: 12, color: AppTheme.incomeGreen),
                    SizedBox(width: 4),
                    Text('Pemasukan',
                        style: TextStyle(
                            fontSize: 12, color: AppTheme.textSecondary)),
                    SizedBox(width: 14),
                    Icon(Icons.square_rounded,
                        size: 12, color: AppTheme.expenseRed),
                    SizedBox(width: 4),
                    Text('Pengeluaran',
                        style: TextStyle(
                            fontSize: 12, color: AppTheme.textSecondary)),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 140,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: cashflowMonths.map((m) {
                      final incH = (m.income / maxCashflow) * 105;
                      final expH = (m.expense / maxCashflow) * 105;
                      return Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  width: 12,
                                  height: incH.clamp(4.0, 105.0),
                                  decoration: BoxDecoration(
                                    color: AppTheme.incomeGreen,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  width: 12,
                                  height: expH.clamp(4.0, 105.0),
                                  decoration: BoxDecoration(
                                    color: AppTheme.expenseRed,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(m.label,
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Report 3: Produktivitas Tugas (4 Minggu Terakhir)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('3. Produktivitas Tugas (4 Minggu Terakhir)',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        label: 'Selesai',
                        value: '${completed4w.length}',
                        sub: '${avgPerDay.toStringAsFixed(1)}/hari',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MetricTile(
                        label: 'Terlambat',
                        value: '$lateCount',
                        sub: 'Rata-rata ${avgLateHours.toStringAsFixed(1)} jam',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Report 4: Jam Kerja Terjadwal
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '4. Jam Kerja Terjadwal (${ws?.name ?? 'Personal'})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(_monthlyHours ? 'Bulanan' : 'Mingguan'),
                      selected: true,
                      onSelected: (_) =>
                          setState(() => _monthlyHours = !_monthlyHours),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${scheduledHours.toStringAsFixed(1)} jam',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        color: AppTheme.defaultAccent,
                      ),
                ),
                Text(
                  _monthlyHours
                      ? 'Total durasi blok kalender bulan berjalan'
                      : 'Total durasi blok kalender minggu ini',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.paperElevated,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          Text(sub, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<({double value, Color color})> slices;
  _DonutChartPainter({required this.slices});

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(0, (s, e) => s + e.value);
    if (total <= 0) return;

    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: size.width / 2 - 14,
    );
    var startAngle = -math.pi / 2;

    for (final slice in slices) {
      final sweep = (slice.value / total) * 2 * math.pi;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle, sweep - 0.02, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.slices != slices;
}
