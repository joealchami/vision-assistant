/// Small helpers to show dates and lengths the way the designs do:
/// "Today, 14:20", "Yesterday, 18:05", "Fri 7 Nov, 14:20", "21 min".
class Format {
  Format._();

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// "14:20"
  static String time(DateTime? t) => t == null ? '–' : '${_two(t.hour)}:${_two(t.minute)}';

  /// "Today", "Yesterday", or "Fri 7 Nov"
  static String day(DateTime? t) {
    if (t == null) return '–';
    final today = DateTime.now();
    final d = DateTime(t.year, t.month, t.day);
    final diff = DateTime(today.year, today.month, today.day).difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    final year = t.year == today.year ? '' : ' ${t.year}';
    return '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}$year';
  }

  /// "Today, 14:20"
  static String dayTime(DateTime? t) => '${day(t)}, ${time(t)}';

  /// "Today, 14:20 – 14:41" (the end time only if there is one)
  static String span(DateTime? start, DateTime? end) =>
      end == null ? dayTime(start) : '${dayTime(start)} – ${time(end)}';

  /// "45 s", "21 min", "1 h 05 min"
  static String length(Duration d) {
    if (d.inMinutes < 1) return '${d.inSeconds} s';
    if (d.inHours < 1) return '${d.inMinutes} min';
    return '${d.inHours} h ${_two(d.inMinutes % 60)} min';
  }

  /// "80 cm", "3 m", "2.5 m" (distances from the AI)
  static String meters(num m) {
    if (m < 1) return '${(m * 100).round()} cm';
    if (m < 10 && m != m.roundToDouble()) return '${m.toStringAsFixed(1)} m';
    return '${m.round()} m';
  }

  /// "1 alert", "2 alerts"
  static String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

  static const languages = {'en': 'English', 'ar': 'Arabic', 'fr': 'French'};
  static String language(String code) => languages[code] ?? code;
}
