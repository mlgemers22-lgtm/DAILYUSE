/// Pure Dart recurrence expansion engine (PRD v1 scope):
/// - FREQ=DAILY
/// - FREQ=WEEKLY;BYDAY=MO,WE,FR
/// - FREQ=MONTHLY;BYMONTHDAY=15
///
/// Single-occurrence exceptions are stored as override rows in `tasks` with
/// `recurrence_parent_id = parent.id`, so expanding skips any date that already
/// has an override row.
class RecurrenceOccurrence {
  final DateTime start;
  final DateTime end;
  final bool isVirtual;

  const RecurrenceOccurrence({
    required this.start,
    required this.end,
    required this.isVirtual,
  });
}

class RecurrenceHelper {
  RecurrenceHelper._();

  static const Map<int, String> _weekdayToCode = {
    DateTime.monday: 'MO',
    DateTime.tuesday: 'TU',
    DateTime.wednesday: 'WE',
    DateTime.thursday: 'TH',
    DateTime.friday: 'FR',
    DateTime.saturday: 'SA',
    DateTime.sunday: 'SU',
  };

  static String? buildRule({
    required String frequency, // none | daily | weekly | monthly
    required DateTime anchorDate,
    List<int>? weekdays,
  }) {
    switch (frequency) {
      case 'daily':
        return 'FREQ=DAILY';
      case 'weekly':
        final days = (weekdays != null && weekdays.isNotEmpty)
            ? weekdays
            : [anchorDate.weekday];
        final codes = days.map((d) => _weekdayToCode[d] ?? 'MO').join(',');
        return 'FREQ=WEEKLY;BYDAY=$codes';
      case 'monthly':
        return 'FREQ=MONTHLY;BYMONTHDAY=${anchorDate.day}';
      default:
        return null;
    }
  }

  static String labelForRule(String? rule) {
    if (rule == null || rule.isEmpty) return 'Tidak berulang';
    if (rule.startsWith('FREQ=DAILY')) return 'Harian';
    if (rule.startsWith('FREQ=WEEKLY')) return 'Mingguan';
    if (rule.startsWith('FREQ=MONTHLY')) return 'Bulanan';
    return 'Berulang';
  }

  /// Expands a recurring task between [rangeStart] and [rangeEnd] (inclusive).
  /// Dates present in [overrideDates] (YYYY-MM-DD local keys) are skipped because
  /// the override row itself will be rendered on that date.
  static List<RecurrenceOccurrence> expand({
    required DateTime baseStart,
    required DateTime baseEnd,
    required String? rule,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    Set<String> overrideDates = const {},
  }) {
    final duration = baseEnd.difference(baseStart);
    final results = <RecurrenceOccurrence>[];

    if (rule == null || rule.isEmpty) {
      if (!baseStart.isBefore(rangeStart) && !baseStart.isAfter(rangeEnd)) {
        results.add(RecurrenceOccurrence(
          start: baseStart,
          end: baseEnd,
          isVirtual: false,
        ));
      }
      return results;
    }

    final parts = <String, String>{};
    for (final segment in rule.split(';')) {
      final kv = segment.split('=');
      if (kv.length == 2) parts[kv[0].toUpperCase()] = kv[1].toUpperCase();
    }
    final freq = parts['FREQ'];
    final byDay = (parts['BYDAY'] ?? '')
        .split(',')
        .where((e) => e.isNotEmpty)
        .toSet();
    final byMonthDay = int.tryParse(parts['BYMONTHDAY'] ?? '') ?? baseStart.day;

    final startDay = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final endDay = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
    final baseDay = DateTime(baseStart.year, baseStart.month, baseStart.day);

    for (var day = startDay;
        !day.isAfter(endDay);
        day = day.add(const Duration(days: 1))) {
      if (day.isBefore(baseDay)) continue;

      bool matches = false;
      if (freq == 'DAILY') {
        matches = true;
      } else if (freq == 'WEEKLY') {
        final code = _weekdayToCode[day.weekday]!;
        matches = byDay.isEmpty ? day.weekday == baseStart.weekday : byDay.contains(code);
      } else if (freq == 'MONTHLY') {
        matches = day.day == byMonthDay;
      }

      if (!matches) continue;

      final key = dateKey(day);
      final isBaseDay = day == baseDay;
      if (!isBaseDay && overrideDates.contains(key)) continue;

      final occStart = DateTime(
        day.year,
        day.month,
        day.day,
        baseStart.hour,
        baseStart.minute,
      );
      results.add(RecurrenceOccurrence(
        start: occStart,
        end: occStart.add(duration),
        isVirtual: !isBaseDay,
      ));
    }

    return results;
  }

  static String dateKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
