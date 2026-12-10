import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/powersync_db.dart';
import '../../../core/utils/formatters.dart';
import '../../tasks/data/task_repository.dart';

class NoteModel {
  final String id;
  final String workspaceId;
  final String title;
  final String body;
  final bool isPinned;
  final DateTime updatedAt;

  const NoteModel({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.body,
    required this.isPinned,
    required this.updatedAt,
  });

  factory NoteModel.fromRow(Map<String, dynamic> r) => NoteModel(
        id: r['id'] as String,
        workspaceId: (r['workspace_id'] as String?) ?? '',
        title: (r['title'] as String?) ?? '',
        body: (r['body'] as String?) ?? '',
        isPinned: (r['is_pinned'] as int? ?? 0) == 1,
        updatedAt: parseIsoLocal(r['updated_at']) ?? DateTime.now(),
      );
}

final notesProvider = StreamProvider<List<NoteModel>>((ref) {
  final ws = ref.watch(currentWorkspaceProvider);
  if (ws == null) return Stream.value(const []);
  return db
      .watch(
        '''SELECT * FROM notes
           WHERE workspace_id = ? AND deleted_at IS NULL
           ORDER BY is_pinned DESC, updated_at DESC''',
        parameters: [ws.id],
      )
      .map((rows) => rows.map(NoteModel.fromRow).toList());
});

class NoteRepository {
  static final RegExp checklistPattern = RegExp(r'^\s*\[([ xX]?)\]\s*(.*)$');

  Future<void> createNote({
    required String workspaceId,
    required String userId,
    required String title,
    required String body,
    bool isPinned = false,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      '''INSERT INTO notes (id, workspace_id, title, body, is_pinned, created_by, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        generateId(),
        workspaceId,
        title.trim(),
        body,
        isPinned ? 1 : 0,
        userId,
        now,
        now,
      ],
    );
  }

  Future<void> updateNote({
    required String noteId,
    required String title,
    required String body,
    required bool isPinned,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE notes SET title = ?, body = ?, is_pinned = ?, updated_at = ? WHERE id = ?',
      [title.trim(), body, isPinned ? 1 : 0, now, noteId],
    );
  }

  Future<void> togglePin(NoteModel note) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE notes SET is_pinned = ?, updated_at = ? WHERE id = ?',
      [note.isPinned ? 0 : 1, now, note.id],
    );
  }

  Future<void> softDeleteNote(String id) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      'UPDATE notes SET deleted_at = ?, updated_at = ? WHERE id = ?',
      [now, now, id],
    );
  }

  /// Toggles an inline `[]` <-> `[x]` checklist line in a note's body.
  static String toggleChecklistAtLine(String body, int lineIndex) {
    final lines = body.split('\n');
    if (lineIndex < 0 || lineIndex >= lines.length) return body;
    final match = checklistPattern.firstMatch(lines[lineIndex]);
    if (match == null) return body;
    final checked = (match.group(1) ?? '').toLowerCase() == 'x';
    final text = match.group(2) ?? '';
    lines[lineIndex] = checked ? '[] $text' : '[x] $text';
    return lines.join('\n');
  }

  /// PRD rule: Convert note to task; checklist lines (`[]` / `[x]`) become sub-items.
  Future<String> convertNoteToTask({
    required NoteModel note,
    required String userId,
    required TaskRepository taskRepo,
  }) async {
    final lines = note.body.split('\n');
    final subItems = <String>[];
    final descLines = <String>[];

    for (final line in lines) {
      final match = checklistPattern.firstMatch(line);
      if (match != null) {
        final content = (match.group(2) ?? '').trim();
        if (content.isNotEmpty) subItems.add(content);
      } else if (line.trim().isNotEmpty) {
        descLines.add(line);
      }
    }

    return taskRepo.createTask(
      workspaceId: note.workspaceId,
      userId: userId,
      title: note.title.isEmpty ? 'Tugas dari Catatan' : note.title,
      description: descLines.join('\n'),
      subItems: subItems,
    );
  }
}

final noteRepositoryProvider = Provider<NoteRepository>((_) => NoteRepository());
