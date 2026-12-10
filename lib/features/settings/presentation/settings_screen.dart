import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';

class NotificationPrefsState {
  final int scheduleReminderMinutes; // 5, 10, 15, 30, 60
  final bool deadlineReminder;
  final bool dailyExpenseReminder;
  final String dailyExpenseTime;
  final bool budget80Alert;
  final bool pushAssigned;
  final bool pushTeamChanged;

  const NotificationPrefsState({
    this.scheduleReminderMinutes = 15,
    this.deadlineReminder = true,
    this.dailyExpenseReminder = true,
    this.dailyExpenseTime = '21:00',
    this.budget80Alert = true,
    this.pushAssigned = true,
    this.pushTeamChanged = true,
  });

  NotificationPrefsState copyWith({
    int? scheduleReminderMinutes,
    bool? deadlineReminder,
    bool? dailyExpenseReminder,
    String? dailyExpenseTime,
    bool? budget80Alert,
    bool? pushAssigned,
    bool? pushTeamChanged,
  }) =>
      NotificationPrefsState(
        scheduleReminderMinutes:
            scheduleReminderMinutes ?? this.scheduleReminderMinutes,
        deadlineReminder: deadlineReminder ?? this.deadlineReminder,
        dailyExpenseReminder: dailyExpenseReminder ?? this.dailyExpenseReminder,
        dailyExpenseTime: dailyExpenseTime ?? this.dailyExpenseTime,
        budget80Alert: budget80Alert ?? this.budget80Alert,
        pushAssigned: pushAssigned ?? this.pushAssigned,
        pushTeamChanged: pushTeamChanged ?? this.pushTeamChanged,
      );
}

class NotificationPrefsController extends Notifier<NotificationPrefsState> {
  @override
  NotificationPrefsState build() => const NotificationPrefsState();

  void update(NotificationPrefsState next) => state = next;
}

final notificationPrefsProvider =
    NotifierProvider<NotificationPrefsController, NotificationPrefsState>(
  NotificationPrefsController.new,
);

/// PRD Module: Pengaturan 6 jenis notifikasi (Lokal & Push FCM) + info zona waktu.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPrefsProvider);
    final ctrl = ref.read(notificationPrefsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Notifikasi')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Notifikasi Lokal (Berbasis Waktu)',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pengingat Jadwal Akan Mulai',
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [5, 10, 15, 30, 60]
                      .map((m) => ChoiceChip(
                            label: Text('$m mnt'),
                            selected: prefs.scheduleReminderMinutes == m,
                            onSelected: (_) => ctrl.update(
                                prefs.copyWith(scheduleReminderMinutes: m)),
                          ))
                      .toList(),
                ),
                const Divider(height: 24, color: AppTheme.borderDark),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Deadline Tugas'),
                  subtitle: const Text('H-1 pukul 20:00 dan pada jam due date'),
                  value: prefs.deadlineReminder,
                  onChanged: (v) =>
                      ctrl.update(prefs.copyWith(deadlineReminder: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pengingat Catat Pengeluaran'),
                  subtitle: Text(
                      'Harian pukul ${prefs.dailyExpenseTime} (dilewati jika sudah ada transaksi)'),
                  value: prefs.dailyExpenseReminder,
                  onChanged: (v) =>
                      ctrl.update(prefs.copyWith(dailyExpenseReminder: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Peringatan Anggaran 80% & 100%'),
                  subtitle: const Text('Saat transaksi melewati ambang kategori'),
                  value: prefs.budget80Alert,
                  onChanged: (v) =>
                      ctrl.update(prefs.copyWith(budget80Alert: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('Notifikasi Push Tim (FCM)',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ditugaskan ke Anda'),
                  subtitle:
                      const Text('Saat anggota tim menugaskan tugas kepada Anda'),
                  value: prefs.pushAssigned,
                  onChanged: (v) =>
                      ctrl.update(prefs.copyWith(pushAssigned: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tugas Tim Diubah'),
                  subtitle: const Text(
                      'Perubahan judul/due/status (maks 1 notif / 10 menit)'),
                  value: prefs.pushTeamChanged,
                  onChanged: (v) =>
                      ctrl.update(prefs.copyWith(pushTeamChanged: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
