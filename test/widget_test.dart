import 'package:dailyuse/core/utils/formatters.dart';
import 'package:dailyuse/features/calendar/domain/recurrence_helper.dart';
import 'package:dailyuse/features/finance/data/finance_repository.dart';
import 'package:dailyuse/features/notes/data/note_repository.dart';
import 'package:dailyuse/features/tasks/data/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatIdr formats integer Rupiah without decimals', () {
    expect(formatIdr(25000), 'Rp 25.000');
    expect(formatIdr(0), 'Rp 0');
    expect(formatIdr(1500000), 'Rp 1.500.000');
  });

  test('calculateWalletBalance matches manual calculation across 200 transactions', () {
    final txs = <({String type, int amount, String walletId, String? toWalletId})>[];
    // 100 incomes of 50.000 (+5.000.000)
    for (var i = 0; i < 100; i++) {
      txs.add((type: 'income', amount: 50000, walletId: 'w1', toWalletId: null));
    }
    // 80 expenses of 25.000 (-2.000.000)
    for (var i = 0; i < 80; i++) {
      txs.add((type: 'expense', amount: 25000, walletId: 'w1', toWalletId: null));
    }
    // 10 transfers out of 100.000 (-1.000.000 from w1, +1.000.000 to w2)
    for (var i = 0; i < 10; i++) {
      txs.add((type: 'transfer', amount: 100000, walletId: 'w1', toWalletId: 'w2'));
    }
    // 10 transfers in of 30.000 (+300.000 to w1, -300.000 from w2)
    for (var i = 0; i < 10; i++) {
      txs.add((type: 'transfer', amount: 30000, walletId: 'w2', toWalletId: 'w1'));
    }

    expect(txs.length, 200);
    // w1: 1.000.000 + 5.000.000 - 2.000.000 - 1.000.000 + 300.000 = 3.300.000
    expect(
      calculateWalletBalance(initialBalance: 1000000, walletId: 'w1', transactions: txs),
      3300000,
    );
    // w2: 500.000 + 1.000.000 - 300.000 = 1.200.000
    expect(
      calculateWalletBalance(initialBalance: 500000, walletId: 'w2', transactions: txs),
      1200000,
    );
  });

  test('TaskModel.progress follows PRD rules', () {
    const withSubItems = TaskModel(
      id: '1',
      workspaceId: 'ws',
      title: 'Test',
      status: 'in_progress',
      priority: 1,
      createdBy: 'u1',
      totalItems: 5,
      doneItems: 3,
    );
    expect(withSubItems.progress, closeTo(0.6, 0.001));

    const withoutSubItemsTodo = TaskModel(
      id: '2',
      workspaceId: 'ws',
      title: 'Test 2',
      status: 'todo',
      priority: 1,
      createdBy: 'u1',
    );
    expect(withoutSubItemsTodo.progress, 0.0);

    const withoutSubItemsDone = TaskModel(
      id: '3',
      workspaceId: 'ws',
      title: 'Test 3',
      status: 'done',
      priority: 1,
      createdBy: 'u1',
    );
    expect(withoutSubItemsDone.progress, 1.0);
  });

  test('RecurrenceHelper expands daily, weekly, monthly and skips overridden dates', () {
    final baseStart = DateTime(2026, 12, 7, 9, 0); // Monday
    final baseEnd = DateTime(2026, 12, 7, 10, 0);

    // Daily over 5 days with 1 override on Dec 9
    final daily = RecurrenceHelper.expand(
      baseStart: baseStart,
      baseEnd: baseEnd,
      rule: 'FREQ=DAILY',
      rangeStart: DateTime(2026, 12, 7),
      rangeEnd: DateTime(2026, 12, 11, 23, 59),
      overrideDates: {'2026-12-09'},
    );
    expect(daily.length, 4);
    expect(daily.any((o) => o.start.day == 9), isFalse);

    // Weekly on MO,WE,FR
    final weekly = RecurrenceHelper.expand(
      baseStart: baseStart,
      baseEnd: baseEnd,
      rule: 'FREQ=WEEKLY;BYDAY=MO,WE,FR',
      rangeStart: DateTime(2026, 12, 7),
      rangeEnd: DateTime(2026, 12, 13, 23, 59),
    );
    expect(weekly.map((o) => o.start.day).toList(), [7, 9, 11]);

    // Monthly on day 7 across 2 months
    final monthly = RecurrenceHelper.expand(
      baseStart: baseStart,
      baseEnd: baseEnd,
      rule: 'FREQ=MONTHLY;BYMONTHDAY=7',
      rangeStart: DateTime(2026, 12, 1),
      rangeEnd: DateTime(2027, 1, 31),
    );
    expect(monthly.length, 2);
  });

  test('NoteRepository.toggleChecklistAtLine toggles [] and [x] cleanly', () {
    const body = '# Belanja\n[] Susu\n[x] Kopi';
    final toggled1 = NoteRepository.toggleChecklistAtLine(body, 1);
    expect(toggled1, '# Belanja\n[x] Susu\n[x] Kopi');
    final toggled2 = NoteRepository.toggleChecklistAtLine(toggled1, 2);
    expect(toggled2, '# Belanja\n[x] Susu\n[] Kopi');
  });
}
