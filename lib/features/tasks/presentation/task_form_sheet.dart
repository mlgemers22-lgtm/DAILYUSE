import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../calendar/domain/recurrence_helper.dart';
import '../data/task_repository.dart';

Future<void> showTaskFormSheet(
  BuildContext context, {
  DateTime? initialStart,
  TaskModel? existingTask,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TaskFormSheet(
      initialStart: initialStart,
      existingTask: existingTask,
    ),
  );
}

class _TaskFormSheet extends ConsumerStatefulWidget {
  final DateTime? initialStart;
  final TaskModel? existingTask;
  const _TaskFormSheet({this.initialStart, this.existingTask});

  @override
  ConsumerState<_TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends ConsumerState<_TaskFormSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _subItemCtrl = TextEditingController();
  final List<String> _newSubItems = [];
  final Set<String> _selectedLabelIds = {};

  int _priority = 1;
  String _status = 'todo';
  String? _assigneeId;
  bool _includeSchedule = false;
  String _recurrenceFreq = 'none'; // none | daily | weekly | monthly
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 0);

  bool get _isEdit => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTask;
    if (t != null) {
      _titleCtrl.text = t.title;
      _descCtrl.text = t.description ?? '';
      _priority = t.priority;
      _status = t.status;
      _assigneeId = t.assigneeId;
      _selectedLabelIds.addAll(t.labelIds);
      if (t.startAt != null) {
        _includeSchedule = true;
        _selectedDate = t.startAt!;
        _startTime = TimeOfDay.fromDateTime(t.startAt!);
        final endDt = t.endAt ?? t.startAt!.add(const Duration(hours: 1));
        _endTime = TimeOfDay.fromDateTime(endDt);
      } else if (t.dueAt != null) {
        _selectedDate = t.dueAt!;
      }
      if (t.recurrenceRule != null) {
        if (t.recurrenceRule!.startsWith('FREQ=DAILY')) {
          _recurrenceFreq = 'daily';
        } else if (t.recurrenceRule!.startsWith('FREQ=WEEKLY')) {
          _recurrenceFreq = 'weekly';
        } else if (t.recurrenceRule!.startsWith('FREQ=MONTHLY')) {
          _recurrenceFreq = 'monthly';
        }
      }
    } else if (widget.initialStart != null) {
      _includeSchedule = true;
      _selectedDate = widget.initialStart!;
      _startTime = TimeOfDay.fromDateTime(widget.initialStart!);
      final endDt = widget.initialStart!.add(const Duration(hours: 1));
      _endTime = TimeOfDay.fromDateTime(endDt);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _subItemCtrl.dispose();
    super.dispose();
  }

  Future<void> _addSubItem() async {
    final text = _subItemCtrl.text.trim();
    if (text.isEmpty) return;
    if (_isEdit) {
      await ref.read(taskRepositoryProvider).addTaskItem(
            taskId: widget.existingTask!.id,
            workspaceId: widget.existingTask!.workspaceId,
            content: text,
          );
      _subItemCtrl.clear();
    } else {
      setState(() {
        _newSubItems.add(text);
        _subItemCtrl.clear();
      });
    }
  }

  Future<void> _showCreateLabelDialog(String workspaceId) async {
    final ctrl = TextEditingController();
    const palette = ['#2F6FED', '#10B981', '#F97316', '#EC4899', '#8B5CF6', '#EF4444'];
    var pickedColor = palette.first;

    final createdId = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          title: const Text('Label Baru'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Nama label'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: palette.map((hex) {
                  final c = AppTheme.parseHexColor(hex);
                  final selected = pickedColor == hex;
                  return GestureDetector(
                    onTap: () => setDlg(() => pickedColor = hex),
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: c,
                      child: selected
                          ? const Icon(Icons.check, size: 16, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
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
                if (ctrl.text.trim().isEmpty) return;
                final id = await ref.read(taskRepositoryProvider).createLabel(
                      workspaceId: workspaceId,
                      name: ctrl.text.trim(),
                      color: pickedColor,
                    );
                if (ctx.mounted) Navigator.pop(ctx, id);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (createdId != null && mounted) {
      setState(() => _selectedLabelIds.add(createdId));
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;

    final auth = ref.read(authProvider);
    final ws = ref.read(currentWorkspaceProvider);
    if (auth.userId == null || ws == null) return;

    DateTime? startAt;
    DateTime? endAt;
    if (_includeSchedule) {
      startAt = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _startTime.hour,
        _startTime.minute,
      );
      endAt = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _endTime.hour,
        _endTime.minute,
      );
      if (!endAt.isAfter(startAt)) {
        endAt = startAt.add(const Duration(minutes: 30));
      }
    }

    final dueAt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      23,
      59,
    );

    final rule = _includeSchedule
        ? RecurrenceHelper.buildRule(
            frequency: _recurrenceFreq,
            anchorDate: _selectedDate,
          )
        : null;

    if (_isEdit) {
      await ref.read(taskRepositoryProvider).updateTask(
            taskId: widget.existingTask!.id,
            workspaceId: ws.id,
            userId: auth.userId!,
            title: title,
            description: _descCtrl.text,
            status: _status,
            priority: _priority,
            assigneeId: _assigneeId ?? auth.userId,
            dueAt: dueAt,
            startAt: startAt,
            endAt: endAt,
            recurrenceRule: rule,
            labelIds: _selectedLabelIds.toList(),
          );
    } else {
      await ref.read(taskRepositoryProvider).createTask(
            workspaceId: ws.id,
            userId: auth.userId!,
            title: title,
            description: _descCtrl.text,
            priority: _priority,
            assigneeId: _assigneeId ?? auth.userId,
            dueAt: dueAt,
            startAt: startAt,
            endAt: endAt,
            recurrenceRule: rule,
            subItems: _newSubItems,
            labelIds: _selectedLabelIds.toList(),
          );
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final ws = ref.watch(currentWorkspaceProvider);
    final labels = ref.watch(labelsProvider).value ?? const [];
    final members = ref.watch(workspaceMembersProvider).value ?? const [];
    final existingItems = _isEdit
        ? (ref.watch(taskItemsProvider(widget.existingTask!.id)).value ?? const [])
        : const <TaskItemModel>[];

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEdit ? 'Edit Tugas' : 'Tugas Baru',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleCtrl,
              autofocus: !_isEdit,
              decoration: const InputDecoration(
                hintText: 'Apa yang ingin dikerjakan?',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Deskripsi (opsional)',
              ),
            ),
            const SizedBox(height: 12),

            // Status (when editing)
            if (_isEdit) ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final s in [
                    ('todo', 'Belum'),
                    ('in_progress', 'Dikerjakan'),
                    ('done', 'Selesai'),
                  ])
                    ChoiceChip(
                      label: Text(s.$2),
                      selected: _status == s.$1,
                      onSelected: (_) => setState(() => _status = s.$1),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],

            // Priority
            Row(
              children: [
                const Text('Prioritas:',
                    style: TextStyle(color: AppTheme.textSecondary)),
                const SizedBox(width: 8),
                for (final p in [(0, 'Rendah'), (1, 'Normal'), (2, 'Tinggi')])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(p.$2),
                      selected: _priority == p.$1,
                      onSelected: (_) => setState(() => _priority = p.$1),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Assignee picker (when Project Workspace has members)
            if (ws != null && ws.isProject && members.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: members.any((m) => m.userId == _assigneeId)
                    ? _assigneeId
                    : members.first.userId,
                decoration: const InputDecoration(
                  labelText: 'Ditugaskan ke',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                items: members
                    .map((m) => DropdownMenuItem(
                          value: m.userId,
                          child: Text('${m.displayName} (${m.role})'),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _assigneeId = v),
              ),
              const SizedBox(height: 10),
            ],

            // Labels
            if (ws != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Label', style: Theme.of(context).textTheme.bodySmall),
                  TextButton.icon(
                    onPressed: () => _showCreateLabelDialog(ws.id),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Label Baru'),
                  ),
                ],
              ),
              if (labels.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: labels.map((l) {
                    final color = AppTheme.parseHexColor(l.color);
                    final selected = _selectedLabelIds.contains(l.id);
                    return FilterChip(
                      label: Text(l.name),
                      selected: selected,
                      selectedColor: color.withValues(alpha: 0.25),
                      checkmarkColor: color,
                      onSelected: (v) => setState(() {
                        if (v) {
                          _selectedLabelIds.add(l.id);
                        } else {
                          _selectedLabelIds.remove(l.id);
                        }
                      }),
                    );
                  }).toList(),
                ),
            ],

            // Date & Schedule toggle
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) setState(() => _selectedDate = picked);
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text('Tanggal: ${formatShortDate(_selectedDate)}'),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Jadwalkan di Timeline Kalender'),
              subtitle: Text(
                _includeSchedule
                    ? '${_startTime.format(context)} - ${_endTime.format(context)}'
                    : 'Opsional — tampil sebagai blok jam',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _includeSchedule,
              onChanged: (v) => setState(() => _includeSchedule = v),
            ),
            if (_includeSchedule) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _startTime,
                        );
                        if (picked != null) setState(() => _startTime = picked);
                      },
                      child: Text('Mulai: ${_startTime.format(context)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _endTime,
                        );
                        if (picked != null) setState(() => _endTime = picked);
                      },
                      child: Text('Selesai: ${_endTime.format(context)}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final r in [
                    ('none', 'Sekali'),
                    ('daily', 'Harian'),
                    ('weekly', 'Mingguan'),
                    ('monthly', 'Bulanan'),
                  ])
                    ChoiceChip(
                      label: Text(r.$2),
                      selected: _recurrenceFreq == r.$1,
                      onSelected: (_) => setState(() => _recurrenceFreq = r.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Sub-items input
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _subItemCtrl,
                    onSubmitted: (_) => _addSubItem(),
                    decoration: const InputDecoration(
                      hintText: 'Tambah sub-item checklist...',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _addSubItem,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            if (_isEdit && existingItems.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...existingItems.map(
                (item) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    item.isDone
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    size: 18,
                  ),
                  title: Text(item.content),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => ref
                        .read(taskRepositoryProvider)
                        .softDeleteTaskItem(item.id),
                  ),
                ),
              ),
            ] else if (!_isEdit && _newSubItems.isNotEmpty) ...[
              const SizedBox(height: 8),
              ..._newSubItems.asMap().entries.map(
                    (e) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.check_box_outline_blank_rounded,
                          size: 18),
                      title: Text(e.value),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () =>
                            setState(() => _newSubItems.removeAt(e.key)),
                      ),
                    ),
                  ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              child: Text(_isEdit ? 'Simpan Perubahan' : 'Simpan Tugas'),
            ),
          ],
        ),
      ),
    );
  }
}
