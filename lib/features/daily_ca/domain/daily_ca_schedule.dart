/// IST scheduling rules for daily current-affairs tests.
///
/// A day's questions open the **next** morning at [openHourIst]. Tapping the
/// 16th shows the test and the ranks from the 15th.
///
/// Before [sundayPapersFrom]: Sunday has no test, and Saturday's news waits
/// through Sunday and opens Monday morning.
///
/// From [sundayPapersFrom]: Sunday serves Saturday's news. Monday serves the
/// weekly revision paper (`weekly-YYYY-MM-DD`) built from last week's hardest
/// questions.
abstract final class DailyCaSchedule {
  DailyCaSchedule._();

  /// Hour (IST) when the previous day's paper quiz opens.
  static const openHourIst = 6;

  static const istOffset = Duration(hours: 5, minutes: 30);

  /// First Sunday that serves Saturday's news. Earlier Sundays stay empty.
  static final DateTime sundayPapersFrom = DateTime(2026, 12, 27);

  /// First Monday that serves the weekly revision paper.
  static final DateTime weeklyRevisionFrom = DateTime(2026, 12, 28);

  static const weeklyPaperPrefix = 'weekly-';

  /// Fallback when Remote Config is unavailable or invalid.
  /// First public Daily CA paper date — calendars never go earlier.
  static final DateTime defaultCalendarMinDate = DateTime(2026, 8, 18);

  static String get defaultCalendarMinDateIso =>
      formatIsoDate(defaultCalendarMinDate);

  static final _isoDatePattern = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$');
  static final _weeklyPaperPattern = RegExp(r'^weekly-(\d{4}-\d{2}-\d{2})$');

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

  static bool isMonday(DateTime istDate) => istDate.weekday == DateTime.monday;

  /// Sunday has no newspaper pack. Saturday is a normal news day.
  static bool isTestDay(DateTime istDate) => !isSunday(istDate);

  /// Quiz mornings that offer a Daily CA paper.
  ///
  /// Sundays before [sundayPapersFrom] stay rest days. From that Sunday on,
  /// every morning is a quiz morning (Sunday = Saturday news, Monday = weekly).
  static bool isQuizMorning(DateTime istDate) {
    final day = dateOnly(istDate);
    if (!isSunday(day)) return true;
    return !day.isBefore(sundayPapersFrom);
  }

  static bool usesSundayPapers(DateTime quizMorning) =>
      !dateOnly(quizMorning).isBefore(sundayPapersFrom);

  static bool usesWeeklyRevision(DateTime quizMorning) =>
      isMonday(quizMorning) &&
      !dateOnly(quizMorning).isBefore(weeklyRevisionFrom);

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

  static String weeklyPaperId(DateTime monday) =>
      '$weeklyPaperPrefix${formatIsoDate(dateOnly(monday))}';

  static bool isWeeklyPaperId(String paperId) =>
      _weeklyPaperPattern.hasMatch(paperId.trim());

  static DateTime? mondayFromWeeklyPaperId(String paperId) {
    final match = _weeklyPaperPattern.firstMatch(paperId.trim());
    if (match == null) return null;
    return parseIsoDate(match.group(1)!);
  }

  /// Paper id for a news date, or the weekly id when [contentDate] is a
  /// Monday weekly-revision marker.
  static String paperIdForContentDate(DateTime contentDate) {
    final day = dateOnly(contentDate);
    if (usesWeeklyRevision(day)) return weeklyPaperId(day);
    return formatIsoDate(day);
  }

  /// When [contentDate]'s questions open, at [openHourIst].
  ///
  /// The next morning. Before [sundayPapersFrom], Saturday's news skips Sunday
  /// and opens Monday.
  static DateTime opensAtForDate(DateTime contentDate) {
    final day = dateOnly(contentDate);
    if (usesWeeklyRevision(day)) {
      return DateTime(day.year, day.month, day.day, openHourIst);
    }
    var next = day.add(const Duration(days: 1));
    if (isSunday(next) && next.isBefore(sundayPapersFrom)) {
      next = next.add(const Duration(days: 1));
    }
    return DateTime(next.year, next.month, next.day, openHourIst);
  }

  /// Whether the quiz for news dated [istDate] is attemptable at [referenceIst].
  static bool isPublishedForDate(DateTime istDate, {DateTime? referenceIst}) {
    if (!isTestDay(istDate)) return false;
    final now = referenceIst ?? nowIst();
    return !now.isBefore(opensAtForDate(istDate));
  }

  static bool isWeeklyPaperPublished(
    DateTime monday, {
    DateTime? referenceIst,
  }) {
    if (!usesWeeklyRevision(monday)) return false;
    final now = referenceIst ?? nowIst();
    final opens = DateTime(monday.year, monday.month, monday.day, openHourIst);
    return !now.isBefore(opens);
  }

  /// History calendar cells that should open the day sheet.
  static bool isCalendarDaySelectable(
    DateTime istDate, {
    required DateTime minDate,
    DateTime? referenceIst,
  }) {
    final now = referenceIst ?? nowIst();
    final day = dateOnly(istDate);
    if (isSunday(day) && day.isBefore(sundayPapersFrom)) return true;
    final paperId = paperIdForQuizMorning(day, referenceIst: now);
    if (paperId == null) return false;
    if (isWeeklyPaperId(paperId)) {
      final monday = mondayFromWeeklyPaperId(paperId);
      if (monday == null || !isOnOrAfterMinDate(monday, minDate)) return false;
    } else {
      final content = parseIsoDate(paperId);
      if (!isOnOrAfterMinDate(content, minDate)) return false;
    }
    final today = dateOnly(now);
    if (day.isAfter(today)) return false;
    if (day == today) return true;
    if (isWeeklyPaperId(paperId)) {
      return isWeeklyPaperPublished(
        mondayFromWeeklyPaperId(paperId)!,
        referenceIst: now,
      );
    }
    return isPublishedForDate(parseIsoDate(paperId), referenceIst: now);
  }

  /// News date a tap on [tappedDate] should open.
  ///
  /// The 16th opens the 15th. Before [sundayPapersFrom], Monday opens Saturday
  /// and Sunday has no paper. From [sundayPapersFrom], Sunday opens Saturday.
  /// From [weeklyRevisionFrom], Monday returns that Monday as the weekly marker.
  static DateTime? calendarTapContentDate(
    DateTime tappedDate, {
    DateTime? referenceIst,
  }) {
    final day = dateOnly(tappedDate);
    if (isSunday(day)) {
      if (day.isBefore(sundayPapersFrom)) return null;
      final saturday = day.subtract(const Duration(days: 1));
      return isTestDay(saturday) ? saturday : null;
    }
    if (usesWeeklyRevision(day)) return day;
    var content = day.subtract(const Duration(days: 1));
    if (isSunday(content)) content = content.subtract(const Duration(days: 1));
    return isTestDay(content) ? content : null;
  }

  /// Paper id (`YYYY-MM-DD` or `weekly-YYYY-MM-DD`) for a quiz morning.
  static String? paperIdForQuizMorning(
    DateTime tappedDate, {
    DateTime? referenceIst,
  }) {
    final content = calendarTapContentDate(
      tappedDate,
      referenceIst: referenceIst,
    );
    if (content == null) return null;
    return paperIdForContentDate(content);
  }

  /// Whether [paperId] is the currently ranked live paper (today's quiz).
  static bool isRankedLiveDate(String isoDate, {DateTime? referenceIst}) {
    if (isWeeklyPaperId(isoDate)) return false;
    final current = paperQuizContentDate(referenceIst: referenceIst);
    if (current == null) return false;
    return formatIsoDate(current) == isoDate.trim();
  }

  /// Content day the current paper is drawn from, open yet or not.
  ///
  /// Daily news papers only. Monday weekly revision is [expectedPaperId].
  static DateTime expectedPaperContentDate({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final today = dateOnly(now);
    if (usesWeeklyRevision(today)) return today;
    final cursor = today.subtract(const Duration(days: 1));
    return isTestDay(cursor)
        ? cursor
        : cursor.subtract(const Duration(days: 1));
  }

  /// Paper id expected this morning, whether or not it has opened.
  static String expectedPaperId({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final today = dateOnly(now);
    if (usesWeeklyRevision(today)) return weeklyPaperId(today);
    return formatIsoDate(expectedPaperContentDate(referenceIst: now));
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

  /// [expectedPaperContentDate] once its quiz has opened — the daily paper to
  /// serve right now. Null on a weekly-revision Monday, between midnight and
  /// [openHourIst], on a pre-cutover Sunday, and on any day the expected paper
  /// never opened.
  static DateTime? paperQuizContentDate({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final today = dateOnly(now);
    if (usesWeeklyRevision(today)) return null;
    if (isSunday(today) && today.isBefore(sundayPapersFrom)) return null;
    final expected = expectedPaperContentDate(referenceIst: now);
    if (usesWeeklyRevision(expected)) return null;
    return isPublishedForDate(expected, referenceIst: now) ? expected : null;
  }

  /// Live paper id for this morning, including the Monday weekly revision.
  static String? paperQuizPaperId({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final today = dateOnly(now);
    if (usesWeeklyRevision(today)) {
      return isWeeklyPaperPublished(today, referenceIst: now)
          ? weeklyPaperId(today)
          : null;
    }
    final daily = paperQuizContentDate(referenceIst: now);
    return daily == null ? null : formatIsoDate(daily);
  }

  /// Paper before today's quiz — the board whose champion just locked.
  static DateTime? previousPaperQuizContentDate({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    var cursor = dateOnly(now).subtract(const Duration(days: 1));
    for (var i = 0; i < 9; i++) {
      if (isSunday(cursor) && cursor.isBefore(sundayPapersFrom)) {
        cursor = cursor.subtract(const Duration(days: 1));
        continue;
      }
      final content = calendarTapContentDate(cursor, referenceIst: now);
      if (content != null &&
          !usesWeeklyRevision(content) &&
          isPublishedForDate(content, referenceIst: now)) {
        return content;
      }
      if (content != null &&
          usesWeeklyRevision(content) &&
          isWeeklyPaperPublished(content, referenceIst: now)) {
        // Weekly revision is not a ranked daily board; keep walking to the
        // last daily paper (Saturday, opened Sunday).
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return null;
  }

  /// Quiz mornings the date strip can center, oldest first.
  static List<DateTime> selectableQuizMornings({
    required DateTime minDate,
    DateTime? referenceIst,
  }) {
    final today = dateOnly(referenceIst ?? nowIst());
    final found = <DateTime>[];
    var cursor = today;
    for (var i = 0; i < 800 && !cursor.isBefore(dateOnly(minDate)); i++) {
      if (isQuizMorning(cursor)) {
        final paperId = paperIdForQuizMorning(cursor);
        if (paperId != null) {
          if (isWeeklyPaperId(paperId)) {
            final monday = mondayFromWeeklyPaperId(paperId);
            if (monday != null && isOnOrAfterMinDate(monday, minDate)) {
              found.add(cursor);
            }
          } else if (isOnOrAfterMinDate(parseIsoDate(paperId), minDate)) {
            found.add(cursor);
          }
        }
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return found.reversed.toList();
  }

  /// Calendar morning the [contentDate] paper opens.
  static DateTime quizMorningDate(DateTime contentDate) {
    if (usesWeeklyRevision(contentDate)) return dateOnly(contentDate);
    return dateOnly(opensAtForDate(contentDate));
  }

  /// True when [contentDate] is the paper an aspirant reads on [referenceIst].
  static bool isTodaysPaper(DateTime contentDate, {DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    final liveId = paperQuizPaperId(referenceIst: now);
    if (liveId == null) return false;
    return paperIdForContentDate(contentDate) == liveId;
  }

  /// Next moment a fresh paper quiz opens.
  static DateTime nextOpensAt({DateTime? referenceIst}) {
    final now = referenceIst ?? nowIst();
    var day = dateOnly(now);
    for (var i = 0; i < 9; i++) {
      if (isQuizMorning(day)) {
        final at = DateTime(day.year, day.month, day.day, openHourIst);
        final paperId = paperIdForQuizMorning(day, referenceIst: now);
        if (paperId != null && now.isBefore(at)) {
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
