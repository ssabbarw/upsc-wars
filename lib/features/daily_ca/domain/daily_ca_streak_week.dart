/// Which calendar days belong to the visible home streak.
///
/// [streak] is the number of active days. [graceIsos] are skipped days that
/// kept the run alive, so they are not drawn as completed.
abstract final class DailyCaStreakWeek {
  DailyCaStreakWeek._();

  static Set<String> activeDates({
    required int streak,
    required String? lastActiveIso,
    required Iterable<String> graceIsos,
  }) {
    if (streak <= 0 || lastActiveIso == null || lastActiveIso.isEmpty) {
      return const {};
    }
    final start = DateTime.tryParse(lastActiveIso);
    if (start == null) return const {};
    final grace = graceIsos.toSet();
    final out = <String>{};
    var cursor = DateTime(start.year, start.month, start.day);
    var guard = 0;
    while (out.length < streak && guard < 80) {
      final key = iso(cursor);
      if (!grace.contains(key)) out.add(key);
      cursor = cursor.subtract(const Duration(days: 1));
      guard++;
    }
    return out;
  }

  /// Monday of the week that contains [day].
  static DateTime mondayOf(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    return date.subtract(Duration(days: date.weekday - 1));
  }

  static String iso(DateTime day) {
    final y = day.year.toString().padLeft(4, '0');
    final m = day.month.toString().padLeft(2, '0');
    final d = day.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
