import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Generates a time-ordered UUID v7 on the client (PRD requirement).
String generateId() => _uuid.v7();

final _idrFormat = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

/// Formats an integer Rupiah amount without decimals, e.g. `Rp 25.000`.
String formatIdr(int amount) => _idrFormat.format(amount);

/// Formats a DateTime as `HH:mm` in local time.
String formatTime(DateTime dt) => DateFormat('HH:mm').format(dt.toLocal());

/// Formats a DateTime as `Sen, 11 Des` in Indonesian locale.
String formatShortDate(DateTime dt) =>
    DateFormat('EEE, d MMM', 'id_ID').format(dt.toLocal());

/// Formats a DateTime as `Jumat, 11 Desember 2026`.
String formatFullDate(DateTime dt) =>
    DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(dt.toLocal());

/// Parses an ISO-8601 string safely into a local DateTime.
DateTime? parseIsoLocal(dynamic value) {
  if (value == null) return null;
  final s = value.toString();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toLocal();
}
