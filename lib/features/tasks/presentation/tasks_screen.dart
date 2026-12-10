import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/sync_status_badge.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../data/task_repository.dart';
import 'task_form_sheet.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'all'; // all | active | done
  int? _priorityFilter; // null | 0 | 1 | 2
  String? _labelFilterId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allTasks = ref.watch(tasksProvider).value ?? const [];
    final labels = ref.watch(labelsProvider).value ?? const [];
    final ws = ref.watch(currentWorkspaceProvider);
    final canEdit = ws?.canEdit ?? true;

    final labelById = {for (final l in labels) l.id: l};

    final tasks = allTasks.where((t) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = t.title.toLowerCase().contains(q);
        final matchDesc = (t.description ?? '').toLowerCase().contains(q);
        if (!matchTitle && !matchDesc) return false;
      }
      if (_statusFilter == 'active' && t.isDone) return false;
      if (_statusFilter == 'done' && !t.isDone) return false;
      if (_priorityFilter != null && t.priority != _priorityFilter) return false;
      if (_labelFilterId != null && !t.labelIds.contains(_labelFilterId)) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Tugas • ${ws?.name ?? 'Personal'}'),
        actions: const [ThemeToggleButton(), SyncStatusBadge()],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton(
              onPressed: () => showTaskFormSheet(context),
              child: const Icon(Icons.add_rounded),
            )
          : null,
      body: Column(
        children: [
          // Search & Filters
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Cari tugas...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final f in [
                        ('all', 'Semua'),
                        ('active', 'Aktif'),
                        ('done', 'Selesai'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(f.$2),
                            selected: _statusFilter == f.$1,
                            onSelected: (_) =>
                                setState(() => _statusFilter = f.$1),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: const Text('Prioritas Tinggi'),
                          selected: _priorityFilter == 2,
                          onSelected: (v) =>
                              setState(() => _priorityFilter = v ? 2 : null),
                        ),
                      ),
                      ...labels.map(
                        (l) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(l.name),
                            selected: _labelFilterId == l.id,
                            onSelected: (v) => setState(
                                () => _labelFilterId = v ? l.id : null),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: tasks.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.checklist_rounded,
                              size: 56, color: AppTheme.textSecondary),
                          const SizedBox(height: 12),
                          Text(
                            allTasks.isEmpty
                                ? 'Belum ada tugas'
                                : 'Tidak ada tugas yang cocok',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            canEdit
                                ? 'Tekan tombol + untuk membuat tugas dengan checklist atau jadwal.'
                                : 'Anda memiliki akses Viewer (hanya baca) pada workspace ini.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: tasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _TaskCard(
                      task: tasks[index],
                      labelById: labelById,
                      canEdit: canEdit,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends ConsumerStatefulWidget {
  final TaskModel task;
  final Map<String, LabelModel> labelById;
  final bool canEdit;

  const _TaskCard({
    required this.task,
    required this.labelById,
    required this.canEdit,
  });

  @override
  ConsumerState<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends ConsumerState<_TaskCard> {
  bool _expanded = false;
  final _quickSubCtrl = TextEditingController();

  @override
  void dispose() {
    _quickSubCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final auth = ref.watch(authProvider);
    final itemsAsync =
        _expanded ? ref.watch(taskItemsProvider(task.id)) : null;

    final priorityColor = switch (task.priority) {
      2 => AppTheme.expenseRed,
      0 => AppTheme.textSecondary,
      _ => AppTheme.defaultAccent,
    };

    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => setState(() => _expanded = !_expanded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: task.isDone,
                onChanged: widget.canEdit
                    ? (_) {
                        if (auth.userId != null) {
                          ref
                              .read(taskRepositoryProvider)
                              .toggleTaskDone(task, auth.userId!);
                        }
                      }
                    : null,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        decoration:
                            task.isDone ? TextDecoration.lineThrough : null,
                        color: task.isDone
                            ? context.inkSecondary
                            : context.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: priorityColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            task.priorityLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: priorityColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (task.assigneeName != null)
                          Text(
                            '@${task.assigneeName}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (task.totalItems > 0)
                          Text(
                            '${task.doneItems}/${task.totalItems} (${(task.progress * 100).round()}%)',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ...task.labelIds
                            .map((id) => widget.labelById[id])
                            .whereType<LabelModel>()
                            .map((l) {
                          final c = AppTheme.parseHexColor(l.color);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              l.name,
                              style: TextStyle(
                                fontSize: 10,
                                color: c,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
              if (widget.canEdit) ...[
                IconButton(
                  icon: const Icon(Icons.edit_outlined,
                      size: 19, color: AppTheme.textSecondary),
                  onPressed: () =>
                      showTaskFormSheet(context, existingTask: task),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      size: 19, color: AppTheme.textSecondary),
                  onPressed: () {
                    if (auth.userId != null) {
                      ref
                          .read(taskRepositoryProvider)
                          .softDeleteTask(task.id, auth.userId!);
                    }
                  },
                ),
              ],
            ],
          ),
          if (task.totalItems > 0) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: task.progress,
                minHeight: 5,
                backgroundColor: context.paperElevated,
              ),
            ),
          ],
          if (_expanded && itemsAsync != null) ...[
            Divider(height: 16, color: context.paperBorder),
            if (task.description != null && task.description!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 8),
                child: Text(task.description!,
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            ...?itemsAsync.value?.map(
              (item) => CheckboxListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 12),
                controlAffinity: ListTileControlAffinity.leading,
                value: item.isDone,
                title: Text(
                  item.content,
                  style: TextStyle(
                    fontSize: 13,
                    decoration: item.isDone ? TextDecoration.lineThrough : null,
                    color: item.isDone
                        ? context.inkSecondary
                        : context.inkPrimary,
                  ),
                ),
                onChanged: widget.canEdit
                    ? (_) async {
                        if (auth.userId == null) return;
                        final allDone = await ref
                            .read(taskRepositoryProvider)
                            .toggleTaskItem(item, auth.userId!);
                        if (allDone && !task.isDone && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Semua sub-item selesai!'),
                              action: SnackBarAction(
                                label: 'Tandai tugas selesai',
                                onPressed: () => ref
                                    .read(taskRepositoryProvider)
                                    .toggleTaskDone(task, auth.userId!),
                              ),
                            ),
                          );
                        }
                      }
                    : null,
              ),
            ),
            if (widget.canEdit)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _quickSubCtrl,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          hintText: '+ Tambah sub-item...',
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                        ),
                        onSubmitted: (val) async {
                          if (val.trim().isEmpty) return;
                          await ref.read(taskRepositoryProvider).addTaskItem(
                                taskId: task.id,
                                workspaceId: task.workspaceId,
                                content: val,
                              );
                          _quickSubCtrl.clear();
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
