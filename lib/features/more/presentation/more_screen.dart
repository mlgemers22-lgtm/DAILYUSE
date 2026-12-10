import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/sync_status_badge.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../notes/data/note_repository.dart';
import '../../notes/presentation/note_form_sheet.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../tasks/data/task_repository.dart';
import '../../workspace/presentation/workspace_screen.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final workspaces = ref.watch(workspacesProvider).value ?? const [];
    final currentWs = ref.watch(currentWorkspaceProvider);
    final notes = ref.watch(notesProvider).value ?? const [];
    final themeMode = ref.watch(themeModeProvider);
    final canEdit = currentWs?.canEdit ?? true;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Catatan & Lainnya'),
        actions: const [ThemeToggleButton(), SyncStatusBadge()],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => showNoteFormSheet(context),
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Catatan'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Profile, Theme Switch & Workspace Switcher Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor:
                          AppTheme.defaultAccent.withValues(alpha: 0.18),
                      child: Text(
                        auth.displayName.isNotEmpty
                            ? auth.displayName[0].toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.defaultAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(auth.displayName,
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                            auth.isOfflineDemo
                                ? 'Mode Offline Lokal (SQLite)'
                                : (auth.email ?? ''),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(authProvider.notifier).signOut(),
                      child: const Text('Keluar',
                          style: TextStyle(color: AppTheme.expenseRed)),
                    ),
                  ],
                ),
                Divider(height: 22, color: context.paperBorder),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  secondary: Icon(
                    themeMode == ThemeMode.dark
                        ? Icons.dark_mode_rounded
                        : Icons.wb_sunny_rounded,
                    color: AppTheme.warningAmber,
                  ),
                  title: const Text('Mode Gelap (Charcoal Journal)'),
                  subtitle: Text(
                    themeMode == ThemeMode.dark
                        ? 'Aktif — ketuk untuk Kertas Terang'
                        : 'Nonaktif — memakai Kertas Krem Terang',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  value: themeMode == ThemeMode.dark,
                  onChanged: (dark) => ref
                      .read(themeModeProvider.notifier)
                      .setMode(dark ? ThemeMode.dark : ThemeMode.light),
                ),
                if (workspaces.isNotEmpty) ...[
                  Divider(height: 20, color: context.paperBorder),
                  Text('Workspace Aktif (juga tampil di Widget HP)',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: workspaces
                        .map(
                          (w) => ChoiceChip(
                            label: Text(w.name),
                            selected: currentWs?.id == w.id,
                            onSelected: (_) => ref
                                .read(activeWorkspaceIdProvider.notifier)
                                .select(w.id),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Quick Menu: Laporan, Workspace & Tim, Pengaturan
          Row(
            children: [
              Expanded(
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ReportsScreen()),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.pie_chart_rounded,
                          color: AppTheme.incomeGreen),
                      SizedBox(height: 6),
                      Text('Laporan',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorkspaceScreen()),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.groups_rounded, color: AppTheme.defaultAccent),
                      SizedBox(height: 6),
                      Text('Tim & Proyek',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.notifications_active_rounded,
                          color: AppTheme.warningAmber),
                      SizedBox(height: 6),
                      Text('Notifikasi',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Sticky-Note Style Notes Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Lembaran Catatan',
                  style: Theme.of(context).textTheme.titleMedium),
              Text('${notes.length} catatan',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 8),
          if (notes.isEmpty)
            AppCard(
              backgroundColor: context.stickyColor(0),
              onTap: canEdit ? () => showNoteFormSheet(context) : null,
              child: Row(
                children: [
                  Icon(Icons.sticky_note_2_outlined,
                      color: context.inkSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Belum ada catatan. Ketuk untuk menulis catatan bebas atau checklist inline.',
                      style: TextStyle(color: context.inkSecondary),
                    ),
                  ),
                ],
              ),
            )
          else
            ...notes.asMap().entries.map((entry) {
              final idx = entry.key;
              final note = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  backgroundColor: context.stickyColor(idx),
                  padding: const EdgeInsets.all(14),
                  onTap: canEdit
                      ? () => showNoteFormSheet(context, existingNote: note)
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (note.isPinned) ...[
                            const Icon(Icons.push_pin_rounded,
                                size: 15, color: AppTheme.warningAmber),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              note.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (canEdit) ...[
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                note.isPinned
                                    ? Icons.push_pin_rounded
                                    : Icons.push_pin_outlined,
                                size: 18,
                                color: note.isPinned
                                    ? AppTheme.warningAmber
                                    : context.inkSecondary,
                              ),
                              onPressed: () => ref
                                  .read(noteRepositoryProvider)
                                  .togglePin(note),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.delete_outline_rounded,
                                  size: 18, color: context.inkSecondary),
                              onPressed: () => ref
                                  .read(noteRepositoryProvider)
                                  .softDeleteNote(note.id),
                            ),
                          ],
                        ],
                      ),
                      if (note.body.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          note.body,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
