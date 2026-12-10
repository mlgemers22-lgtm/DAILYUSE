import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/db/powersync_db.dart';
import '../../../core/utils/formatters.dart';

class WorkspaceModel {
  final String id;
  final String name;
  final String type;
  final String color;
  final String ownerId;
  final String currentUserRole; // owner | editor | viewer

  const WorkspaceModel({
    required this.id,
    required this.name,
    required this.type,
    required this.color,
    required this.ownerId,
    this.currentUserRole = 'owner',
  });

  bool get canEdit =>
      currentUserRole == 'owner' || currentUserRole == 'editor';
  bool get isOwner => currentUserRole == 'owner';
  bool get isProject => type == 'project';

  factory WorkspaceModel.fromRow(Map<String, dynamic> r) => WorkspaceModel(
        id: r['id'] as String,
        name: (r['name'] as String?) ?? 'Personal',
        type: (r['type'] as String?) ?? 'personal',
        color: (r['color'] as String?) ?? '#2F6FED',
        ownerId: (r['owner_id'] as String?) ?? '',
        currentUserRole: (r['member_role'] as String?) ?? 'owner',
      );
}

class WorkspaceMemberModel {
  final String id;
  final String workspaceId;
  final String userId;
  final String role;
  final String displayName;
  final String? avatarUrl;

  const WorkspaceMemberModel({
    required this.id,
    required this.workspaceId,
    required this.userId,
    required this.role,
    required this.displayName,
    this.avatarUrl,
  });

  factory WorkspaceMemberModel.fromRow(Map<String, dynamic> r) =>
      WorkspaceMemberModel(
        id: r['id'] as String,
        workspaceId: (r['workspace_id'] as String?) ?? '',
        userId: (r['user_id'] as String?) ?? '',
        role: (r['role'] as String?) ?? 'editor',
        displayName: (r['display_name'] as String?)?.isNotEmpty == true
            ? r['display_name'] as String
            : 'Anggota',
        avatarUrl: r['avatar_url'] as String?,
      );
}

class LabelModel {
  final String id;
  final String workspaceId;
  final String name;
  final String color;

  const LabelModel({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.color,
  });

  factory LabelModel.fromRow(Map<String, dynamic> r) => LabelModel(
        id: r['id'] as String,
        workspaceId: (r['workspace_id'] as String?) ?? '',
        name: (r['name'] as String?) ?? '',
        color: (r['color'] as String?) ?? '#2F6FED',
      );
}

class TaskModel {
  final String id;
  final String workspaceId;
  final String title;
  final String? description;
  final String status; // todo | in_progress | done
  final int priority; // 0: Rendah, 1: Normal, 2: Tinggi
  final String? assigneeId;
  final String? assigneeName;
  final String createdBy;
  final DateTime? dueAt;
  final DateTime? startAt;
  final DateTime? endAt;
  final bool allDay;
  final String? recurrenceRule;
  final String? recurrenceParentId;
  final String? color;
  final DateTime? completedAt;
  final int totalItems;
  final int doneItems;
  final List<String> labelIds;

  const TaskModel({
    required this.id,
    required this.workspaceId,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.assigneeId,
    this.assigneeName,
    required this.createdBy,
    this.dueAt,
    this.startAt,
    this.endAt,
    this.allDay = false,
    this.recurrenceRule,
    this.recurrenceParentId,
    this.color,
    this.completedAt,
    this.totalItems = 0,
    this.doneItems = 0,
    this.labelIds = const [],
  });

  bool get isDone => status == 'done';

  /// PRD rule: progress auto-calculated from sub-items; if no sub-items, 0% or 100%.
  double get progress {
    if (totalItems == 0) return isDone ? 1.0 : 0.0;
    return doneItems / totalItems;
  }

  String get priorityLabel => switch (priority) {
        2 => 'Tinggi',
        0 => 'Rendah',
        _ => 'Normal',
      };

  factory TaskModel.fromRow(Map<String, dynamic> r) {
    final rawLabels = (r['label_ids'] as String?) ?? '';
    return TaskModel(
      id: r['id'] as String,
      workspaceId: (r['workspace_id'] as String?) ?? '',
      title: (r['title'] as String?) ?? '',
      description: r['description'] as String?,
      status: (r['status'] as String?) ?? 'todo',
      priority: (r['priority'] as int?) ?? 1,
      assigneeId: r['assignee_id'] as String?,
      assigneeName: r['assignee_name'] as String?,
      createdBy: (r['created_by'] as String?) ?? '',
      dueAt: parseIsoLocal(r['due_at']),
      startAt: parseIsoLocal(r['start_at']),
      endAt: parseIsoLocal(r['end_at']),
      allDay: (r['all_day'] as int? ?? 0) == 1,
      recurrenceRule: r['recurrence_rule'] as String?,
      recurrenceParentId: r['recurrence_parent_id'] as String?,
      color: r['color'] as String?,
      completedAt: parseIsoLocal(r['completed_at']),
      totalItems: (r['total_items'] as int?) ?? 0,
      doneItems: (r['done_items'] as int?) ?? 0,
      labelIds: rawLabels.isEmpty ? const [] : rawLabels.split(','),
    );
  }
}

class TaskItemModel {
  final String id;
  final String taskId;
  final String workspaceId;
  final String content;
  final bool isDone;
  final double position;

  const TaskItemModel({
    required this.id,
    required this.taskId,
    required this.workspaceId,
    required this.content,
    required this.isDone,
    required this.position,
  });

  factory TaskItemModel.fromRow(Map<String, dynamic> r) => TaskItemModel(
        id: r['id'] as String,
        taskId: r['task_id'] as String,
        workspaceId: (r['workspace_id'] as String?) ?? '',
        content: (r['content'] as String?) ?? '',
        isDone: (r['is_done'] as int? ?? 0) == 1,
        position: (r['position'] as num?)?.toDouble() ?? 0.0,
      );
}

final workspacesProvider = StreamProvider<List<WorkspaceModel>>((ref) {
  final auth = ref.watch(authProvider);
  if (!auth.isSignedIn) return Stream.value(const []);
  return db
      .watch(
        '''SELECT w.*, wm.role AS member_role FROM workspaces w
           INNER JOIN workspace_members wm ON wm.workspace_id = w.id
           WHERE wm.user_id = ? AND w.deleted_at IS NULL
           ORDER BY CASE WHEN w.type = 'personal' THEN 0 ELSE 1 END, w.created_at ASC''',
        parameters: [auth.userId],
      )
      .map((rows) => rows.map(WorkspaceModel.fromRow).toList());
});

final currentWorkspaceProvider = Provider<WorkspaceModel?>((ref) {
  final list = ref.watch(workspacesProvider).value ?? const [];
  if (list.isEmpty) return null;
  final selectedId = ref.watch(activeWorkspaceIdProvider);
  if (selectedId == null) return list.first;
  return list.firstWhere((w) => w.id == selectedId, orElse: () => list.first);
});

final workspaceMembersProvider =
    StreamProvider<List<WorkspaceMemberModel>>((ref) {
  final ws = ref.watch(currentWorkspaceProvider);
  if (ws == null) return Stream.value(const []);
  return db
      .watch(
        '''SELECT * FROM workspace_members
           WHERE workspace_id = ?
           ORDER BY CASE WHEN role = 'owner' THEN 0 WHEN role = 'editor' THEN 1 ELSE 2 END, joined_at ASC''',
        parameters: [ws.id],
      )
      .map((rows) => rows.map(WorkspaceMemberModel.fromRow).toList());
});

final labelsProvider = StreamProvider<List<LabelModel>>((ref) {
  final ws = ref.watch(currentWorkspaceProvider);
  if (ws == null) return Stream.value(const []);
  return db
      .watch(
        '''SELECT * FROM labels
           WHERE workspace_id = ? AND deleted_at IS NULL
           ORDER BY name ASC''',
        parameters: [ws.id],
      )
      .map((rows) => rows.map(LabelModel.fromRow).toList());
});

final tasksProvider = StreamProvider<List<TaskModel>>((ref) {
  final ws = ref.watch(currentWorkspaceProvider);
  if (ws == null) return Stream.value(const []);
  return db
      .watch(
        '''SELECT t.*,
             (SELECT wm.display_name FROM workspace_members wm WHERE wm.workspace_id = t.workspace_id AND wm.user_id = t.assignee_id LIMIT 1) AS assignee_name,
             (SELECT count(*) FROM task_items ti WHERE ti.task_id = t.id AND ti.deleted_at IS NULL) AS total_items,
             (SELECT count(*) FROM task_items ti WHERE ti.task_id = t.id AND ti.deleted_at IS NULL AND ti.is_done = 1) AS done_items,
             (SELECT group_concat(el.label_id, ',') FROM entity_labels el WHERE el.entity_type = 'task' AND el.entity_id = t.id) AS label_ids
           FROM tasks t
           WHERE t.workspace_id = ? AND t.deleted_at IS NULL
           ORDER BY
             CASE WHEN t.status = 'done' THEN 1 ELSE 0 END,
             t.priority DESC,
             COALESCE(t.due_at, t.start_at, t.created_at) ASC''',
        parameters: [ws.id],
      )
      .map((rows) => rows.map(TaskModel.fromRow).toList());
});

final taskItemsProvider =
    StreamProvider.family<List<TaskItemModel>, String>((ref, taskId) {
  return db
      .watch(
        '''SELECT * FROM task_items
           WHERE task_id = ? AND deleted_at IS NULL
           ORDER BY position ASC''',
        parameters: [taskId],
      )
      .map((rows) => rows.map(TaskItemModel.fromRow).toList());
});

class TaskRepository {
  Future<String> createTask({
    required String workspaceId,
    required String userId,
    required String title,
    String? description,
    int priority = 1,
    String? assigneeId,
    DateTime? dueAt,
    DateTime? startAt,
    DateTime? endAt,
    String? recurrenceRule,
    String? recurrenceParentId,
    List<String> subItems = const [],
    List<String> labelIds = const [],
  }) async {
    final taskId = generateId();
    final now = DateTime.now().toUtc().toIso8601String();

    await db.execute(
      '''INSERT INTO tasks (
           id, workspace_id, title, description, status, priority,
           assignee_id, created_by, updated_by, due_at, start_at, end_at,
           all_day, recurrence_rule, recurrence_parent_id, created_at, updated_at
         ) VALUES (?, ?, ?, ?, 'todo', ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?)''',
      [
        taskId,
        workspaceId,
        title.trim(),
        description?.trim(),
        priority,
        assigneeId ?? userId,
        userId,
        userId,
        dueAt?.toUtc().toIso8601String(),
        startAt?.toUtc().toIso8601String(),
        endAt?.toUtc().toIso8601String(),
        recurrenceRule,
        recurrenceParentId,
        now,
        now,
      ],
    );

    for (var i = 0; i < subItems.length; i++) {
      final text = subItems[i].trim();
      if (text.isEmpty) continue;
      await db.execute(
        '''INSERT INTO task_items (id, task_id, workspace_id, content, is_done, position, updated_at)
           VALUES (?, ?, ?, ?, 0, ?, ?)''',
        [generateId(), taskId, workspaceId, text, (i + 1) * 1000.0, now],
      );
    }

    if (labelIds.isNotEmpty) {
      await setEntityLabels(
        workspaceId: workspaceId,
        entityType: 'task',
        entityId: taskId,
        labelIds: labelIds,
      );
    }

    return taskId;
  }

  Future<void> updateTask({
    required String taskId,
    required String workspaceId,
    required String userId,
    required String title,
    String? description,
    required String status,
    required int priority,
    String? assigneeId,
    DateTime? dueAt,
    DateTime? startAt,
    DateTime? endAt,
    String? recurrenceRule,
    List<String>? labelIds,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final completedAt = status == 'done' ? now : null;

    await db.execute(
      '''UPDATE tasks
         SET title = ?, description = ?, status = ?, priority = ?,
             assignee_id = ?, updated_by = ?, due_at = ?, start_at = ?,
             end_at = ?, recurrence_rule = ?, completed_at = ?, updated_at = ?
         WHERE id = ?''',
      [
        title.trim(),
        description?.trim(),
        status,
        priority,
        assigneeId,
        userId,
        dueAt?.toUtc().toIso8601String(),
        startAt?.toUtc().toIso8601String(),
        endAt?.toUtc().toIso8601String(),
        recurrenceRule,
        completedAt,
        now,
        taskId,
      ],
    );

    if (labelIds != null) {
      await setEntityLabels(
        workspaceId: workspaceId,
        entityType: 'task',
        entityId: taskId,
        labelIds: labelIds,
      );
    }
  }

  /// Updates start/end time on calendar drag or bottom-edge resize (15-min snap).
  /// If [isVirtualOccurrence] is true, creates a single-occurrence override row
  /// per PRD without altering the recurring series!
  Future<void> updateTaskSchedule({
    required TaskModel task,
    required String userId,
    required DateTime newStart,
    required DateTime newEnd,
    bool isVirtualOccurrence = false,
  }) async {
    if (isVirtualOccurrence) {
      await createTask(
        workspaceId: task.workspaceId,
        userId: userId,
        title: task.title,
        description: task.description,
        priority: task.priority,
        assigneeId: task.assigneeId,
        dueAt: newEnd,
        startAt: newStart,
        endAt: newEnd,
        recurrenceParentId: task.recurrenceParentId ?? task.id,
        labelIds: task.labelIds,
      );
      return;
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      '''UPDATE tasks
         SET start_at = ?, end_at = ?, updated_by = ?, updated_at = ?
         WHERE id = ?''',
      [
        newStart.toUtc().toIso8601String(),
        newEnd.toUtc().toIso8601String(),
        userId,
        now,
        task.id,
      ],
    );
  }

  /// PRD rule: Marking parent task done checks all sub-items.
  Future<void> toggleTaskDone(TaskModel task, String userId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final newStatus = task.isDone ? 'todo' : 'done';
    final completedAt = newStatus == 'done' ? now : null;

    await db.execute(
      '''UPDATE tasks
         SET status = ?, completed_at = ?, updated_by = ?, updated_at = ?
         WHERE id = ?''',
      [newStatus, completedAt, userId, now, task.id],
    );

    if (newStatus == 'done') {
      await db.execute(
        '''UPDATE task_items
           SET is_done = 1, done_by = ?, updated_at = ?
           WHERE task_id = ? AND deleted_at IS NULL''',
        [userId, now, task.id],
      );
    }
  }

  /// Returns `true` if ALL sub-items of the task are now checked.
  Future<bool> toggleTaskItem(TaskItemModel item, String userId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final nextDone = item.isDone ? 0 : 1;

    await db.execute(
      '''UPDATE task_items
         SET is_done = ?, done_by = ?, updated_at = ?
         WHERE id = ?''',
      [nextDone, nextDone == 1 ? userId : null, now, item.id],
    );

    if (nextDone == 1) {
      final remaining = await db.get(
        '''SELECT count(*) AS cnt FROM task_items
           WHERE task_id = ? AND deleted_at IS NULL AND is_done = 0''',
        [item.taskId],
      );
      return (remaining['cnt'] as int? ?? 1) == 0;
    }
    return false;
  }

  Future<void> addTaskItem({
    required String taskId,
    required String workspaceId,
    required String content,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final maxRow = await db.getOptional(
      'SELECT max(position) AS m FROM task_items WHERE task_id = ? AND deleted_at IS NULL',
      [taskId],
    );
    final nextPos = ((maxRow?['m'] as num?)?.toDouble() ?? 0.0) + 1000.0;

    await db.execute(
      '''INSERT INTO task_items (id, task_id, workspace_id, content, is_done, position, updated_at)
         VALUES (?, ?, ?, ?, 0, ?, ?)''',
      [generateId(), taskId, workspaceId, content.trim(), nextPos, now],
    );
  }

  Future<void> softDeleteTaskItem(String itemId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE task_items SET deleted_at = ?, updated_at = ? WHERE id = ?',
      [now, now, itemId],
    );
  }

  Future<void> softDeleteTask(String taskId, String userId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE tasks SET deleted_at = ?, updated_by = ?, updated_at = ? WHERE id = ?',
      [now, userId, now, taskId],
    );
  }

  Future<String> createLabel({
    required String workspaceId,
    required String name,
    required String color,
  }) async {
    final id = generateId();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'INSERT INTO labels (id, workspace_id, name, color, updated_at) VALUES (?, ?, ?, ?, ?)',
      [id, workspaceId, name.trim(), color, now],
    );
    return id;
  }

  Future<void> setEntityLabels({
    required String workspaceId,
    required String entityType,
    required String entityId,
    required List<String> labelIds,
  }) async {
    await db.execute(
      'DELETE FROM entity_labels WHERE entity_type = ? AND entity_id = ?',
      [entityType, entityId],
    );
    for (final lid in labelIds.toSet()) {
      await db.execute(
        '''INSERT INTO entity_labels (id, label_id, workspace_id, entity_type, entity_id)
           VALUES (?, ?, ?, ?, ?)''',
        [generateId(), lid, workspaceId, entityType, entityId],
      );
    }
  }
}

final taskRepositoryProvider = Provider<TaskRepository>((_) => TaskRepository());
