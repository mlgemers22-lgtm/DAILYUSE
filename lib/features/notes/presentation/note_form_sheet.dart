import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../tasks/data/task_repository.dart';
import '../data/note_repository.dart';

Future<void> showNoteFormSheet(
  BuildContext context, {
  NoteModel? existingNote,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _NoteFormSheet(existingNote: existingNote),
  );
}

class _NoteFormSheet extends ConsumerStatefulWidget {
  final NoteModel? existingNote;
  const _NoteFormSheet({this.existingNote});

  @override
  ConsumerState<_NoteFormSheet> createState() => _NoteFormSheetState();
}

class _NoteFormSheetState extends ConsumerState<_NoteFormSheet> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  bool _isPinned = false;
  bool _previewMode = false;

  bool get _isEdit => widget.existingNote != null;

  @override
  void initState() {
    super.initState();
    final n = widget.existingNote;
    if (n != null) {
      _titleCtrl.text = n.title;
      _bodyCtrl.text = n.body;
      _isPinned = n.isPinned;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  void _insertPrefix(String prefix) {
    final text = _bodyCtrl.text;
    final sel = _bodyCtrl.selection;
    final pos = sel.isValid ? sel.start : text.length;
    final needsNewline = pos > 0 && text[pos - 1] != '\n';
    final insertion = '${needsNewline ? '\n' : ''}$prefix';
    final updated = text.replaceRange(pos, pos, insertion);
    _bodyCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: pos + insertion.length),
    );
    setState(() {});
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text;
    if (title.isEmpty && body.trim().isEmpty) return;

    final auth = ref.read(authProvider);
    final ws = ref.read(currentWorkspaceProvider);
    if (auth.userId == null || ws == null) return;

    if (_isEdit) {
      await ref.read(noteRepositoryProvider).updateNote(
            noteId: widget.existingNote!.id,
            title: title.isEmpty ? 'Catatan Tanpa Judul' : title,
            body: body,
            isPinned: _isPinned,
          );
    } else {
      await ref.read(noteRepositoryProvider).createNote(
            workspaceId: ws.id,
            userId: auth.userId!,
            title: title.isEmpty ? 'Catatan Tanpa Judul' : title,
            body: body,
            isPinned: _isPinned,
          );
    }

    if (mounted) Navigator.pop(context);
  }

  Future<void> _convertToTask() async {
    final auth = ref.read(authProvider);
    final ws = ref.read(currentWorkspaceProvider);
    if (auth.userId == null || ws == null) return;

    final note = NoteModel(
      id: widget.existingNote?.id ?? '',
      workspaceId: ws.id,
      title: _titleCtrl.text.trim(),
      body: _bodyCtrl.text,
      isPinned: _isPinned,
      updatedAt: DateTime.now(),
    );

    await ref.read(noteRepositoryProvider).convertNoteToTask(
          note: note,
          userId: auth.userId!,
          taskRepo: ref.read(taskRepositoryProvider),
        );

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Catatan dikonversi menjadi tugas (+ checklist sub-item)!'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final lines = _bodyCtrl.text.split('\n');

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit Catatan' : 'Catatan Baru',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Pin ke atas',
                  icon: Icon(
                    _isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    color: _isPinned
                        ? AppTheme.warningAmber
                        : AppTheme.textSecondary,
                  ),
                  onPressed: () => setState(() => _isPinned = !_isPinned),
                ),
                IconButton(
                  tooltip: _previewMode ? 'Mode Edit' : 'Pratinjau Checklist',
                  icon: Icon(
                    _previewMode
                        ? Icons.edit_note_rounded
                        : Icons.check_box_outlined,
                    color: AppTheme.defaultAccent,
                  ),
                  onPressed: () => setState(() => _previewMode = !_previewMode),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _titleCtrl,
              autofocus: !_isEdit,
              decoration: const InputDecoration(hintText: 'Judul catatan'),
            ),
            const SizedBox(height: 8),

            // Simple formatting toolbar (PRD: heading, bold, italic, bullet, checklist)
            if (!_previewMode)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ActionChip(
                      label: const Text('# Heading'),
                      onPressed: () => _insertPrefix('# '),
                    ),
                    const SizedBox(width: 6),
                    ActionChip(
                      label: const Text('[] Checklist'),
                      onPressed: () => _insertPrefix('[] '),
                    ),
                    const SizedBox(width: 6),
                    ActionChip(
                      label: const Text('• Bullet'),
                      onPressed: () => _insertPrefix('- '),
                    ),
                    const SizedBox(width: 6),
                    ActionChip(
                      label: const Text('**Bold**'),
                      onPressed: () => _insertPrefix('**teks**'),
                    ),
                    const SizedBox(width: 6),
                    ActionChip(
                      label: const Text('*Italic*'),
                      onPressed: () => _insertPrefix('*teks*'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),

            if (_previewMode)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                  border: Border.all(color: AppTheme.borderDark),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: List.generate(lines.length, (idx) {
                    final line = lines[idx];
                    final match = NoteRepository.checklistPattern.firstMatch(line);
                    if (match != null) {
                      final checked =
                          (match.group(1) ?? '').toLowerCase() == 'x';
                      final content = match.group(2) ?? '';
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: checked,
                        title: Text(
                          content,
                          style: TextStyle(
                            decoration:
                                checked ? TextDecoration.lineThrough : null,
                            color: checked
                                ? AppTheme.textSecondary
                                : AppTheme.textPrimary,
                          ),
                        ),
                        onChanged: (_) => setState(() {
                          _bodyCtrl.text = NoteRepository.toggleChecklistAtLine(
                            _bodyCtrl.text,
                            idx,
                          );
                        }),
                      );
                    }
                    if (line.startsWith('# ')) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          line.substring(2),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(line),
                    );
                  }),
                ),
              )
            else
              TextField(
                controller: _bodyCtrl,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText:
                      'Tulis catatan...\nKetik [] di awal baris untuk checklist',
                ),
              ),

            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radius),
                      ),
                    ),
                    onPressed: _convertToTask,
                    icon: const Icon(Icons.transform_rounded, size: 18),
                    label: const Text('Jadikan Tugas'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    child: const Text('Simpan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
