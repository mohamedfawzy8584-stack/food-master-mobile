import 'package:intl/intl.dart';

/// All money values are stored and computed as integer piasters (1 EGP = 100).
const String kCurrency = 'EGP';
const String kCurrencyAr = 'ج.م';

final NumberFormat _moneyFmt = NumberFormat('#,##0.00', 'en');
final NumberFormat _intFmt = NumberFormat('#,##0', 'en');

const List<String> _arMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String fmtMoney(int piasters) => _moneyFmt.format(piasters / 100);

String fmtMoneyNoCur(int piasters) => _moneyFmt.format(piasters / 100);

String fmtMoneyWithCur(int piasters) => '${_moneyFmt.format(piasters / 100)} $kCurrencyAr';

String fmtInt(num v) => _intFmt.format(v);

/// Quantities keep up to 3 decimals, trailing zeros trimmed.
String fmtQty(double q) {
  if ((q - q.roundToDouble()).abs() < 0.0005) return _intFmt.format(q.round());
  var s = q.toStringAsFixed(3);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  final parts = s.split('.');
  return '${_intFmt.format(int.tryParse(parts[0]) ?? 0)}.${parts.length > 1 ? parts[1] : ''}';
}

int parseMoney(String input) {
  final cleaned = input
      .replaceAll(',', '')
      .replaceAll('٫', '.')
      .replaceAll(RegExp(r'[^0-9.\-]'), '')
      .trim();
  if (cleaned.isEmpty || cleaned == '-') return 0;
  final v = double.tryParse(cleaned) ?? 0;
  return (v * 100).round();
}

double parseQty(String input) {
  final cleaned = input
      .replaceAll(',', '')
      .replaceAll('٫', '.')
      .replaceAll(RegExp(r'[^0-9.\-]'), '')
      .trim();
  if (cleaned.isEmpty || cleaned == '-') return 0;
  return double.tryParse(cleaned) ?? 0;
}

String _p2(int v) => v.toString().padLeft(2, '0');

String fmtDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_p2(d.month)}-${_p2(d.day)}';

String fmtDateAr(DateTime d) => '${d.day} ${_arMonths[d.month - 1]} ${d.year}';

String fmtDateTimeAr(DateTime d) =>
    '${d.day} ${_arMonths[d.month - 1]} ${d.year} - ${_p2(d.hour)}:${_p2(d.minute)}';

String fmtMonthDay(DateTime d) => '${d.day}/${d.month}';

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime endOfDay(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59);
DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month, 1);

DateTime parseDbDate(String? s) {
  if (s == null || s.isEmpty) return DateTime.now();
  return DateTime.tryParse(s) ?? DateTime.now();
}

String dbDate(DateTime d) => fmtDate(d);

String todayStr() => fmtDate(DateTime.now());

/// Arabic labels for weekdays, index 1..7 (Mon..Sun)
const Map<int, String> kWeekdayAr = {
  1: 'الاثنين',
  2: 'الثلاثاء',
  3: 'الأربعاء',
  4: 'الخميس',
  5: 'الجمعة',
  6: 'السبت',
  7: 'الأحد',
};
