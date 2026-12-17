/// IST scheduling rules for daily current-affairs tests.
///
/// A day's questions open the **next** morning at [openHourIst]. Tapping the
/// 16th shows the test and the ranks from the 15th. Sunday has no test.
/// Saturday's news waits through Sunday and opens Monday morning.
abstract final class DailyCaSchedule {
  DailyCaSchedule._();

  /// Hour (IST) when the previous day's paper quiz opens.
  static const openHourIst = 6;

  static const istOffset = Duration(hours: 5, minutes: 30);

  /// Fallback when Remote Config is unavailable or invalid.
  /// First public Daily CA paper date — calendars never go earlier.
  static final DateTime defaultCalendarMinDate = DateTime(2026, 8, 18);

  static String get defaultCalendarMinDateIso =>
      formatIsoDate(defaultCalendarMinDate);

  static final _isoDatePattern = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$');

  /// Parses `YYYY-MM-DD` from Remote Config; falls back to [defaultCalendarMinDate].
  static DateTime parseCalendarMinDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultCalendarMinDate;

    final match = _isoDatePattern.firstMatch(trimmed);
    if (match == null) return defaultCalendarMinDate;

    final parsed = DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
    if (parsed.isBefore(defaultCalendarMinDate)) {
      return defaultCalendarMinDate;
    }
    return parsed;
  }

  /// Current IST wall clock as a timezone-agnostic [DateTime].
  ///
  /// Do not return a UTC-tagged value: [nextOpensAt] is a local civil time,
  /// and mixing the two shortens countdowns by the IST offset (~5h).
  static DateTime nowIst([DateTime? utcNow]) {
    final utc = (utcNow ?? DateTime.now()).toUtc();
    final shifted = utc.add(istOffset);
    return DateTime(
      shifted.year,
      shifted.month,
      shifted.day,
      shifted.hour,
      shifted.minute,
      shifted.second,
      shifted.millisecond,
      shifted.microsecond,
    );
  }

  static DateTime dateOnly(DateTime ist) =>
      DateTime(ist.year, ist.month, ist.day);

  static bool isSunday(DateTime istDate) => istDate.weekday == DateTime.sunday;

  static bool isSaturday(DateTime istDate) =>
      istDate.weekday == DateTime.saturday;

  /// Sunday has no newspaper pack. Saturday is a normal test day.
  static bool isTestDay(DateTime istDate) => !isSunday(istDate);

  static String formatIsoDate(DateTime istDate) {
    final y = istDate.year.toString().padLeft(4, '0');
    final m = istDate.month.toString().padLeft(2, '0');
    final d = istDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime parseIsoDate(String iso) {
    final parts = iso.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  /// When [contentDate]'s questions open, at [openHourIst].
  ///
  /// The next morning, except Saturday's news skips Sunday and opens Monday.
  static DateTime opensAtForDate(DateTime contentDate) {
    var next = dateOnly(contentDate).add(const Duration(days: 1));
    if (isSunday(next)) next = next.add(const Duration(days: 1));
    return DateTime(next.year, next.month, next.day, openHourIst);
  }

  /// Whether the quiz for news dated [istDate] is attemptable at [referenceIst].
  static bool isPublishedForDate(DateTime istDate, {DateTime? referenceIst}) {
    if (!isTestDay(istDate)) return false;
    final now = referenceIst ?? nowIst();
    return !now.isBefore(opensAtForDate(istDate));
  }

  /// History calendar cells that should open the day sheet.
  ///
  /// Sundays stay tappable so the screen can say there is no test. Every other
  /// cell is the morning a paper opens: today (even before 6 AM) and any past
  /// morning whose news is already published. Later weekdays stay closed.
  static bool isCalendarDaySelectable(
    DateTime istDate, {
    required DateTime minDate,
    DateTime? referenceIst,
  }) {
    final now = referenceIst ?? nowIst();
    if (isSunday(istDate)) return true;
    final content = calendarTapContentDate(istDate, referenceIst: now);
    if (content == null || !isOnOrAfterMinDate(content, minDate)) return false;
    final day = dateOnly(istDate);
    final today = dateOnly(now);
    if (day.isAfter(today)) return false;
    if (day == today) return true;
    return isPublishedForDate(content, referenceIst: now);
  }

  /// News date a tap on [tappedDate] should open.
  ///
  /// The 16th opens the 15th. Monday opens Saturday, because Sunday has no
  /// newspaper. Sunday itself has no paper.
  static DateTime? calendarTapContentDate(
    DateTime tappedDate, {
    DateTime? referenceIst,
  }) {
    final day = dateOnly(tappedDate);
    if (isSunday(day)) return null;
    var content = day.subtract(const Duration(days: 1));
    if (isSunday(content)) content = content.subtract(const Duration(days: 1));
    return isTestDay(content) ? content : null;
  }

  /// Whether [isoDate] is the currently ranked live paper (today's quiz).
  static bool isRankedLiveDate(String isoDate, {DateTime? referenceIst}) {
    final current = paperQuizContentDate(referenceIst: referenceIst);
    if (current == null) return false;
    return formatIsoDate(current) == isoDate.trim();
  }

  /// Content day the current paper is drawn from, open yet or not.
  ///
  /// Always yesterday, except that Sunday carries no newspaper pack — so
  /// Monday reaches back to Saturday. It never reaches further than that:
  /// dressing up an older paper as today's hides a day the pipeline missed,
  /// and the reader has no way to tell they are re-attempting stale news.
  static DateTime expectedPaperContentDate({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final cursor = dateOnly(now).subtract(const Duration(days: 1));
    return isTestDay(cursor)
        ? cursor
        : cursor.subtract(const Duration(days: 1));
  }

  /// Recent newspaper-pack dates to prefetch (walks back past Sundays).
  static List<DateTime> recentTestContentDates({
    int count = 3,
    DateTime? referenceIst,
  }) {
    final now = referenceIst ?? nowIst();
    final dates = <DateTime>[];
    var cursor = dateOnly(now).subtract(const Duration(days: 1));
    for (var i = 0; i < 14 && dates.length < count; i++) {
      if (isTestDay(cursor)) dates.add(cursor);
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return dates;
  }

  /// [expectedPaperContentDate] once its quiz has opened — the paper to serve
  /// right now. Null on Sunday, between midnight and [openHourIst], and on any
  /// day the expected paper never opened.
  static DateTime? paperQuizContentDate({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    if (isSunday(dateOnly(now))) return null;
    final expected = expectedPaperContentDate(referenceIst: now);
    return isPublishedForDate(expected, referenceIst: now) ? expected : null;
  }

  /// Paper before [expectedPaperContentDate] — the board whose champion just
  /// locked.
  ///
  /// Keeps walking back past unpublished days: an archive board is allowed to
  /// be old, unlike the paper being offered as today's.
  static DateTime? previousPaperQuizContentDate({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    var cursor = expectedPaperContentDate(
      referenceIst: now,
    ).subtract(const Duration(days: 1));
    for (var i = 0; i < 9; i++) {
      if (isTestDay(cursor) && isPublishedForDate(cursor, referenceIst: now)) {
        return cursor;
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return null;
  }

  /// Quiz mornings the date strip can center, oldest first.
  ///
  /// Each entry is the morning a paper opens (today included, even before
  /// 6 AM). Sundays are left out. Nothing after [referenceIst], and nothing
  /// whose news date is before [minDate].
  static List<DateTime> selectableQuizMornings({
    required DateTime minDate,
    DateTime? referenceIst,
  }) {
    final today = dateOnly(referenceIst ?? nowIst());
    final found = <DateTime>[];
    var cursor = today;
    for (var i = 0; i < 800 && !cursor.isBefore(dateOnly(minDate)); i++) {
      if (!isSunday(cursor)) {
        final content = calendarTapContentDate(cursor);
        if (content != null && isOnOrAfterMinDate(content, minDate)) {
          found.add(cursor);
        }
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return found.reversed.toList();
  }

  /// Calendar morning the [contentDate] paper opens.
  ///
  /// The next day, or Monday when the news is Saturday's.
  static DateTime quizMorningDate(DateTime contentDate) =>
      dateOnly(opensAtForDate(contentDate));

  /// True when [contentDate] is the paper an aspirant reads on [referenceIst].
  static bool isTodaysPaper(DateTime contentDate, {DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    if (isSunday(dateOnly(now))) return false;
    return dateOnly(quizMorningDate(contentDate)) == dateOnly(now);
  }

  /// Next moment a fresh paper quiz opens. Sunday is never an open.
  static DateTime nextOpensAt({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    var day = dateOnly(now);
    for (var i = 0; i < 9; i++) {
      if (!isSunday(day)) {
        final at = DateTime(day.year, day.month, day.day, openHourIst);
        final content = calendarTapContentDate(day, referenceIst: now);
        if (content != null && now.isBefore(at) && isTestDay(content)) {
          return at;
        }
      }
      day = day.add(const Duration(days: 1));
    }
    return DateTime(day.year, day.month, day.day, openHourIst);
  }

  static Duration timeUntilNextOpen({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final diff = nextOpensAt(referenceIst: now).difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// `HH:MM` when ≥ 1 min left; otherwise `Ss` seconds.
  static String formatCountdown(Duration remaining) {
    if (remaining.inSeconds <= 0) return '00:00';
    if (remaining.inMinutes < 1) return '${remaining.inSeconds}s';
    final h = remaining.inHours;
    final m = remaining.inMinutes.remainder(60);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  /// Live timer pill — always `HH:MM:SS`.
  static String formatCountdownHms(Duration remaining) {
    final d = remaining.isNegative ? Duration.zero : remaining;
    final h = d.inHours.toString().padLeft(2, '0');
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String monthStartIso(int year, int month) =>
      formatIsoDate(DateTime(year, month, 1));

  static String monthEndIso(int year, int month) {
    final last = DateTime(year, month + 1, 0);
    return formatIsoDate(last);
  }

  /// Whether [istDate] is on or after [minDateInclusive] (date-only compare).
  static bool isOnOrAfterMinDate(DateTime istDate, DateTime minDateInclusive) {
    return !dateOnly(istDate).isBefore(dateOnly(minDateInclusive));
  }

  static DateTime minMonthForDate(DateTime minDate) =>
      DateTime(minDate.year, minDate.month);

  static bool isMonthBefore(int year, int month, DateTime minMonth) {
    if (year < minMonth.year) return true;
    if (year == minMonth.year && month < minMonth.month) return true;
    return false;
  }

  static bool isMonthAfter(int year, int month, DateTime maxMonth) {
    if (year > maxMonth.year) return true;
    if (year == maxMonth.year && month > maxMonth.month) return true;
    return false;
  }
}
