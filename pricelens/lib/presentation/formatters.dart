/// Display formatting shared by the screens.
class Fmt {
  Fmt._();

  static const List<String> _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// 1234.5 → "1,234.50"
  static String money(double value) {
    final fixed = value.abs().toStringAsFixed(2);
    final parts = fixed.split('.');
    return '${value < 0 ? '-' : ''}${group(parts[0])}.${parts[1]}';
  }

  /// "RM 1,234.50"
  static String rm(double value) => 'RM ${money(value)}';

  /// 1234567.8 → "1,234,568"
  static String wholeNumber(double value) => group(value.round().toString());

  /// Adds thousands separators to a string of digits.
  static String group(String digits) {
    final negative = digits.startsWith('-');
    final d = negative ? digits.substring(1) : digits;
    final buffer = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) buffer.write(',');
      buffer.write(d[i]);
    }
    return '${negative ? '-' : ''}$buffer';
  }

  /// Formats a typed amount ("45000" → "45,000", "1200.5" stays as typed after the dot).
  static String typedAmount(String raw) {
    if (raw.isEmpty) return '0';
    final dot = raw.indexOf('.');
    if (dot < 0) return group(raw);
    return '${group(raw.substring(0, dot).isEmpty ? '0' : raw.substring(0, dot))}${raw.substring(dot)}';
  }

  /// Small rates get 4 decimals, others 2.
  static String rate(double value) => value < 1 ? value.toStringAsFixed(4) : value.toStringAsFixed(2);

  static String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static String weekday(DateTime t) => _weekdays[t.weekday - 1];

  static String shortDate(DateTime t) =>
      '${_weekdays[t.weekday - 1].substring(0, 3)}, ${t.day} ${_months[t.month - 1]}';

  /// "Wed, 15 Oct 2026"
  static String longDate(DateTime t) => '${shortDate(t)} ${t.year}';

  /// "15 Oct"
  static String dayMonth(DateTime t) => '${t.day} ${_months[t.month - 1]}';

  /// "Oct 2026"
  static String monthYear(DateTime t) => '${_months[t.month - 1]} ${t.year}';

  /// "Wed 15"
  static String weekdayDay(DateTime t) => '${_weekdays[t.weekday - 1].substring(0, 3)} ${t.day}';

  static bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

  /// "Today 14:05", "Yesterday", "3 days ago"
  static String timeAgo(DateTime t) {
    final now = DateTime.now();
    if (sameDay(t, now)) return 'Today ${hhmm(t)}';
    final days = dateOnly(now).difference(dateOnly(t)).inDays;
    return days == 1 ? 'Yesterday' : '$days days ago';
  }

  /// "Today", "Yesterday", "Monday", "12 Mar", "Mar 2024"
  static String relativeDate(DateTime t) {
    final now = DateTime.now();
    final days = dateOnly(now).difference(dateOnly(t)).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return weekday(t);
    if (t.year == now.year) return '${t.day} ${_months[t.month - 1]}';
    return '${_months[t.month - 1]} ${t.year}';
  }

  static String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
}
