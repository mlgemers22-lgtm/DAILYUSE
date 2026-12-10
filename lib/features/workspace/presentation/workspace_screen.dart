import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../tasks/data/task_repository.dart';
import '../data/workspace_repository.dart';

class WorkspaceScreen extends ConsumerWidget {
  const WorkspaceScreen({super.key});

  Future<void> _showCreateWorkspaceDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    const palette = [
      '#10B981',
      '#2F6FED',
      '#F97316',
      '#EC4899',
      '#8B5CF6',
      '#06B6D4',
    ];
    var pickedColor = palette.first;
    var isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Project Workspace Baru'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                enabled: !isSubmitting,
                decoration:
                    const InputDecoration(hintText: 'Nama proyek / tim'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: palette.map((hex) {
                  final c = AppTheme.parseHexColor(hex);
                  return GestureDetector(
                    onTap: isSubmitting
                        ? null
                        : () => setDlg(() => pickedColor = hex),
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: c,
                      child: pickedColor == hex
                          ? const Icon(Icons.check,
                              size: 16, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final auth = ref.read(authProvider);
                      if (nameCtrl.text.trim().isEmpty || auth.userId == null) {
                        return;
                      }
                      setDlg(() => isSubmitting = true);
                      try {
                        final wsId = await ref
                            .read(workspaceRepositoryProvider)
                            .createProjectWorkspace(
                              name: nameCtrl.text,
                              color: pickedColor,
                              userId: auth.userId!,
                              displayName: auth.displayName,
                              isOfflineDemo: auth.isOfflineDemo,
                            );
                        ref
                            .read(activeWorkspaceIdProvider.notifier)
                            .select(wsId);
                        if (ctx.mounted &&
                            (ModalRoute.of(ctx)?.isCurrent ?? false)) {
                          Navigator.of(ctx).pop();
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlg(() => isSubmitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('Gagal membuat workspace: $e')),
                          );
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Buat'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showInviteDialog(
    BuildContext context,
    WidgetRef ref,
    WorkspaceModel ws,
  ) async {
    var role = 'editor';
    var isSubmitting = false;
    final emailCtrl = TextEditingController();

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Undang ke ${ws.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Peran (Role)'),
                items: const [
                  DropdownMenuItem(
                      value: 'editor', child: Text('Editor (bisa ubah tugas)')),
                  DropdownMenuItem(
                      value: 'viewer', child: Text('Viewer (hanya baca)')),
                ],
                onChanged: isSubmitting
                    ? null
                    : (v) {
                        if (v != null) setDlg(() => role = v);
                      },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emailCtrl,
                enabled: !isSubmitting,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (opsional)',
                  hintText: 'Kosongkan untuk link umum 7 hari',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final uid = ref.read(authProvider).userId;
                      if (uid == null) return;
                      setDlg(() => isSubmitting = true);
                      try {
                        final link = await ref
                            .read(workspaceRepositoryProvider)
                            .createInviteToken(
                              workspaceId: ws.id,
                              invitedBy: uid,
                              role: role,
                              email: emailCtrl.text,
                            );
                        await Clipboard.setData(ClipboardData(text: link));
                        if (ctx.mounted &&
                            (ModalRoute.of(ctx)?.isCurrent ?? false)) {
                          Navigator.of(ctx).pop();
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content:
                                  Text('Link undangan 7 hari disalin:\n$link'),
                            ),
                          );
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlg(() => isSubmitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal buat undangan: $e')),
                          );
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Buat & Salin Link'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showJoinDialog(BuildContext context, WidgetRef ref) async {
    final tokenCtrl = TextEditingController();
    var isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Gabung Workspace Tim'),
          content: TextField(
            controller: tokenCtrl,
            autofocus: true,
            enabled: !isSubmitting,
            decoration: const InputDecoration(
              hintText: 'Tempel link dailyuse://invite/... atau token',
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      if (tokenCtrl.text.trim().isEmpty) return;
                      setDlg(() => isSubmitting = true);
                      try {
                        final wsId = await ref
                            .read(workspaceRepositoryProvider)
                            .acceptInvite(tokenCtrl.text);
                        ref
                            .read(activeWorkspaceIdProvider.notifier)
                            .select(wsId);
                        if (ctx.mounted &&
                            (ModalRoute.of(ctx)?.isCurrent ?? false)) {
                          Navigator.of(ctx).pop();
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Berhasil bergabung ke Project Workspace!')),
                          );
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlg(() => isSubmitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal bergabung: $e')),
                          );
                        }
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Gabung'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaces = ref.watch(workspacesProvider).value ?? const [];
    final currentWs = ref.watch(currentWorkspaceProvider);
    final members = ref.watch(workspaceMembersProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Workspace & Tim')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _showCreateWorkspaceDialog(context, ref),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Buat Proyek'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                    ),
                  ),
                  onPressed: () => _showJoinDialog(context, ref),
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('Gabung Link'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Text('Daftar Workspace',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...workspaces.map((w) {
            final selected = currentWs?.id == w.id;
            final color = AppTheme.parseHexColor(w.color);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                borderColor: selected ? color : AppTheme.borderDark,
                onTap: () =>
                    ref.read(activeWorkspaceIdProvider.notifier).select(w.id),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: color.withValues(alpha: 0.2),
                      child: Icon(
                        w.isProject
                            ? Icons.groups_rounded
                            : Icons.person_rounded,
                        size: 18,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(w.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            '${w.isProject ? 'Project Workspace' : 'Personal (Privat)'} • Role: ${w.currentUserRole}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (selected) Icon(Icons.check_circle_rounded, color: color),
                  ],
                ),
              ),
            );
          }),

          if (currentWs != null && currentWs.isProject) ...[
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Anggota ${currentWs.name} (${members.length})',
                    style: Theme.of(context).textTheme.titleMedium),
                if (currentWs.isOwner)
                  TextButton.icon(
                    onPressed: () =>
                        _showInviteDialog(context, ref, currentWs),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Undang'),
                  ),
              ],
            ),
            ...members.map(
              (m) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        child: Text(m.displayName[0].toUpperCase()),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.displayName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Text(m.role.toUpperCase(),
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      if (currentWs.isOwner && m.role != 'owner')
                        PopupMenuButton<String>(
                          onSelected: (action) async {
                            final repo = ref.read(workspaceRepositoryProvider);
                            if (action == 'remove') {
                              await repo.removeMember(
                                workspaceId: currentWs.id,
                                userId: m.userId,
                              );
                            } else {
                              await repo.updateMemberRole(
                                workspaceId: currentWs.id,
                                userId: m.userId,
                                role: action,
                              );
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'editor', child: Text('Jadikan Editor')),
                            PopupMenuItem(
                                value: 'viewer', child: Text('Jadikan Viewer')),
                            PopupMenuItem(
                                value: 'remove',
                                child: Text('Hapus Anggota',
                                    style:
                                        TextStyle(color: AppTheme.expenseRed))),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
