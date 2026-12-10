import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/sync_status_badge.dart';
import '../../../shared/widgets/theme_toggle_button.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/presentation/task_form_sheet.dart';
import '../domain/recurrence_helper.dart';

class _CalendarBlock {
  final TaskModel task;
  final DateTime start;
  final DateTime end;
  final bool isVirtual;
  int columnIndex = 0;
  int totalColumns = 1;

  _CalendarBlock({
    required this.task,
    required this.start,
    required this.end,
    required this.isVirtual,
  });
}

/// PRD Module 2: Kalender & Timeline Kerja
/// - Tampilan Day dan Week (grid 00:00-23:00, default scroll 07:00)
/// - Long-press slot jam buat blok baru
/// - Drag pindah blok & tarik tepi bawah untuk resize (snap 15 menit)
/// - Blok bertabrakan ditampilkan berdampingan dengan lebar terbagi
/// - Recurrence harian/mingguan/bulanan + override satu kejadian
/// - Blok tugas selesai tampil dicoret dengan opacity 50%
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  static const double _hourHeight = 64.0;
  late final ScrollController _scrollCtrl;
  DateTime _selectedDay = DateTime.now();
  bool _isWeekView = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl = ScrollController(initialScrollOffset: 7 * _hourHeight);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  List<_CalendarBlock> _blocksForDay(List<TaskModel> tasks, DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day, 23, 59, 59);

    // Map parent task ID -> set of overridden YYYY-MM-DD keys
    final overridesByParent = <String, Set<String>>{};
    for (final t in tasks) {
      if (t.recurrenceParentId != null && t.startAt != null) {
        overridesByParent
            .putIfAbsent(t.recurrenceParentId!, () => {})
            .add(RecurrenceHelper.dateKey(t.startAt!));
      }
    }

    final blocks = <_CalendarBlock>[];
    for (final t in tasks) {
      if (t.startAt == null) continue;
      final end = t.endAt ?? t.startAt!.add(const Duration(hours: 1));
      final occs = RecurrenceHelper.expand(
        baseStart: t.startAt!,
        baseEnd: end,
        rule: t.recurrenceRule,
        rangeStart: dayStart,
        rangeEnd: dayEnd,
        overrideDates: overridesByParent[t.id] ?? const {},
      );
      for (final occ in occs) {
        blocks.add(_CalendarBlock(
          task: t,
          start: occ.start,
          end: occ.end,
          isVirtual: occ.isVirtual,
        ));
      }
    }

    // Assign side-by-side columns for overlapping blocks
    blocks.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < blocks.length; i++) {
      final current = blocks[i];
      final overlapping = <_CalendarBlock>[current];
      for (var j = 0; j < blocks.length; j++) {
        if (i == j) continue;
        final other = blocks[j];
        if (other.start.isBefore(current.end) &&
            other.end.isAfter(current.start)) {
          overlapping.add(other);
        }
      }
      if (overlapping.length > 1) {
        overlapping.sort((a, b) => a.start.compareTo(b.start));
        final usedCols = <int>{};
        for (final o in overlapping) {
          if (o != current && o.totalColumns > 1) {
            usedCols.add(o.columnIndex);
          }
        }
        var col = 0;
        while (usedCols.contains(col)) {
          col++;
        }
        current.columnIndex = col;
        final maxCols = overlapping.length;
        for (final o in overlapping) {
          if (o.totalColumns < maxCols) o.totalColumns = maxCols;
        }
      }
    }

    return blocks;
  }

  DateTime _startOfWeek(DateTime d) {
    final diff = d.weekday - DateTime.monday;
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: diff));
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final ws = ref.watch(currentWorkspaceProvider);
    final canEdit = ws?.canEdit ?? true;
    final accent = AppTheme.parseHexColor(ws?.color);

    final weekStart = _startOfWeek(_selectedDay);
    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Kalender'),
        actions: const [ThemeToggleButton(), SyncStatusBadge()],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton(
              onPressed: () => showTaskFormSheet(
                context,
                initialStart: DateTime(
                  _selectedDay.year,
                  _selectedDay.month,
                  _selectedDay.day,
                  9,
                  0,
                ),
              ),
              child: const Icon(Icons.add_rounded),
            )
          : null,
      body: Column(
        children: [
          // Top controls: Day / Week toggle + date navigator
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => setState(() {
                    _selectedDay = _selectedDay.subtract(
                      Duration(days: _isWeekView ? 7 : 1),
                    );
                  }),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _selectedDay = DateTime.now()),
                    child: Text(
                      _isWeekView
                          ? '${formatShortDate(weekDays.first)} - ${formatShortDate(weekDays.last)}'
                          : formatFullDate(_selectedDay),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => setState(() {
                    _selectedDay = _selectedDay.add(
                      Duration(days: _isWeekView ? 7 : 1),
                    );
                  }),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Harian (Day)')),
                ButtonSegment(value: true, label: Text('Mingguan (Week)')),
              ],
              selected: {_isWeekView},
              onSelectionChanged: (s) => setState(() => _isWeekView = s.first),
            ),
          ),
          Divider(height: 1, color: context.paperBorder),

          if (_isWeekView)
            Expanded(
              child: _buildWeekView(weekDays, tasks, accent, canEdit),
            )
          else
            Expanded(
              child: _buildDayView(
                _blocksForDay(tasks, _selectedDay),
                accent,
                canEdit,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWeekView(
    List<DateTime> weekDays,
    List<TaskModel> tasks,
    Color accent,
    bool canEdit,
  ) {
    final now = DateTime.now();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: weekDays.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final day = weekDays[idx];
        final isToday = day.year == now.year &&
            day.month == now.month &&
            day.day == now.day;
        final blocks = _blocksForDay(tasks, day);

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.paperSurface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: isToday ? accent : context.paperBorder,
              width: isToday ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatFullDate(day),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isToday ? accent : context.inkPrimary,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _selectedDay = day;
                      _isWeekView = false;
                    }),
                    child: Text('${blocks.length} blok →'),
                  ),
                ],
              ),
              if (blocks.isEmpty)
                Text('Kosong', style: Theme.of(context).textTheme.bodySmall)
              else
                ...blocks.map(
                  (b) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: canEdit
                          ? () => showTaskFormSheet(context,
                              existingTask: b.task)
                          : null,
                      child: Opacity(
                        opacity: b.task.isDone ? 0.5 : 1.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border(
                              left: BorderSide(color: accent, width: 3),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                '${formatTime(b.start)}-${formatTime(b.end)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  b.task.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    decoration: b.task.isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                              if (b.task.recurrenceRule != null)
                                const Icon(Icons.repeat_rounded,
                                    size: 14, color: AppTheme.textSecondary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDayView(
    List<_CalendarBlock> dayBlocks,
    Color accent,
    bool canEdit,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const leftGutter = 64.0;
        const rightPad = 12.0;
        final availableWidth =
            (constraints.maxWidth - leftGutter - rightPad).clamp(120.0, 2000.0);

        return SingleChildScrollView(
          controller: _scrollCtrl,
          child: SizedBox(
            height: 24 * _hourHeight,
            child: Stack(
              children: [
                // 24-hour background grid (00:00 - 23:00)
                Column(
                  children: List.generate(24, (hour) {
                    final label = '${hour.toString().padLeft(2, '0')}:00';
                    return GestureDetector(
                      onLongPress: canEdit
                          ? () => showTaskFormSheet(
                                context,
                                initialStart: DateTime(
                                  _selectedDay.year,
                                  _selectedDay.month,
                                  _selectedDay.day,
                                  hour,
                                  0,
                                ),
                              )
                          : null,
                      child: Container(
                        height: _hourHeight,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: AppTheme.borderDark,
                              width: 0.6,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 58,
                              child: Padding(
                                padding:
                                    const EdgeInsets.only(top: 6, left: 12),
                                child: Text(
                                  label,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ),
                            const VerticalDivider(
                              width: 1,
                              color: AppTheme.borderDark,
                            ),
                            const Expanded(child: SizedBox.expand()),
                          ],
                        ),
                      ),
                    );
                  }),
                ),

                // Interactive draggable & resizable blocks
                ...dayBlocks.map((block) {
                  final colWidth = availableWidth / block.totalColumns;
                  final left = leftGutter + (block.columnIndex * colWidth);
                  return _InteractiveCalendarBlock(
                    key: ValueKey('${block.task.id}_${block.start.toIso8601String()}'),
                    block: block,
                    hourHeight: _hourHeight,
                    left: left,
                    width: colWidth - 4,
                    accent: accent,
                    canEdit: canEdit,
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InteractiveCalendarBlock extends ConsumerStatefulWidget {
  final _CalendarBlock block;
  final double hourHeight;
  final double left;
  final double width;
  final Color accent;
  final bool canEdit;

  const _InteractiveCalendarBlock({
    super.key,
    required this.block,
    required this.hourHeight,
    required this.left,
    required this.width,
    required this.accent,
    required this.canEdit,
  });

  @override
  ConsumerState<_InteractiveCalendarBlock> createState() =>
      _InteractiveCalendarBlockState();
}

class _InteractiveCalendarBlockState
    extends ConsumerState<_InteractiveCalendarBlock> {
  double _dragDeltaY = 0;
  double _resizeDeltaY = 0;

  int _snapTo15Minutes(double deltaY) {
    final rawMinutes = (deltaY / widget.hourHeight) * 60.0;
    return (rawMinutes / 15.0).round() * 15;
  }

  Future<void> _commitMove() async {
    final snappedMinutes = _snapTo15Minutes(_dragDeltaY);
    setState(() => _dragDeltaY = 0);
    if (snappedMinutes == 0) return;

    final auth = ref.read(authProvider);
    if (auth.userId == null) return;

    final newStart = widget.block.start.add(Duration(minutes: snappedMinutes));
    final newEnd = widget.block.end.add(Duration(minutes: snappedMinutes));
    await ref.read(taskRepositoryProvider).updateTaskSchedule(
          task: widget.block.task,
          userId: auth.userId!,
          newStart: newStart,
          newEnd: newEnd,
          isVirtualOccurrence: widget.block.isVirtual,
        );
  }

  Future<void> _commitResize() async {
    final snappedMinutes = _snapTo15Minutes(_resizeDeltaY);
    setState(() => _resizeDeltaY = 0);
    if (snappedMinutes == 0) return;

    final auth = ref.read(authProvider);
    if (auth.userId == null) return;

    final currentDur =
        widget.block.end.difference(widget.block.start).inMinutes;
    final nextDur = (currentDur + snappedMinutes).clamp(15, 720);
    final newEnd = widget.block.start.add(Duration(minutes: nextDur));

    await ref.read(taskRepositoryProvider).updateTaskSchedule(
          task: widget.block.task,
          userId: auth.userId!,
          newStart: widget.block.start,
          newEnd: newEnd,
          isVirtualOccurrence: widget.block.isVirtual,
        );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.block;
    final startMin = b.start.hour * 60 + b.start.minute;
    final durMin = b.end.difference(b.start).inMinutes.clamp(15, 720);

    final top = ((startMin / 60.0) * widget.hourHeight + _dragDeltaY)
        .clamp(0.0, 23.5 * widget.hourHeight);
    final height = ((durMin / 60.0) * widget.hourHeight + _resizeDeltaY)
        .clamp(28.0, 12 * widget.hourHeight);

    return Positioned(
      top: top + 1,
      left: widget.left,
      width: widget.width,
      height: height - 2,
      child: GestureDetector(
        onTap: widget.canEdit
            ? () => showTaskFormSheet(context, existingTask: b.task)
            : null,
        onVerticalDragUpdate: widget.canEdit
            ? (details) => setState(() => _dragDeltaY += details.delta.dy)
            : null,
        onVerticalDragEnd: widget.canEdit ? (_) => _commitMove() : null,
        child: Opacity(
          opacity: b.task.isDone ? 0.5 : 1.0,
          child: Container(
            decoration: BoxDecoration(
              color: widget.accent.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.accent, width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 8, 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                b.task.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  decoration: b.task.isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                            if (b.task.recurrenceRule != null)
                              const Icon(Icons.repeat_rounded,
                                  size: 12, color: AppTheme.textSecondary),
                          ],
                        ),
                        if (height >= 44)
                          Text(
                            '${formatTime(b.start)} - ${formatTime(b.end)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Bottom-edge resize handle (15-min snap)
                if (widget.canEdit)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: (d) =>
                        setState(() => _resizeDeltaY += d.delta.dy),
                    onVerticalDragEnd: (_) => _commitResize(),
                    child: Container(
                      height: 10,
                      alignment: Alignment.center,
                      child: Container(
                        width: 28,
                        height: 3,
                        decoration: BoxDecoration(
                          color: widget.accent.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
