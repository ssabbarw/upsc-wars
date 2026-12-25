/**
 * IST Daily CA schedule. Keep in sync with Flutter [DailyCaSchedule].
 *
 * Before 2026-12-27: Sunday has no paper; Saturday's news opens Monday.
 * From 2026-12-27: Sunday serves Saturday's news.
 * From 2026-12-28: Monday serves the weekly revision paper.
 */

const SUNDAY_PAPERS_FROM = "2026-12-27";
const WEEKLY_REVISION_FROM = "2026-12-28";
const WEEKLY_PAPER_PREFIX = "weekly-";
const OPEN_HOUR_IST = 6;
const IST_OFFSET_MS = (5 * 60 + 30) * 60 * 1000;

function formatIsoDate(ist) {
  const y = ist.getUTCFullYear();
  const m = String(ist.getUTCMonth() + 1).padStart(2, "0");
  const d = String(ist.getUTCDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function istParts(utcDate = new Date()) {
  const shifted = new Date(utcDate.getTime() + IST_OFFSET_MS);
  return {
    year: shifted.getUTCFullYear(),
    month: shifted.getUTCMonth() + 1,
    day: shifted.getUTCDate(),
    hour: shifted.getUTCHours(),
    weekday: shifted.getUTCDay(),
    iso: formatIsoDate(shifted),
  };
}

function addDaysIso(iso, days) {
  const [y, m, d] = iso.split("-").map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + days));
  return `${dt.getUTCFullYear()}-${String(dt.getUTCMonth() + 1).padStart(2, "0")}-${String(dt.getUTCDate()).padStart(2, "0")}`;
}

function weekdayIso(iso) {
  const [y, m, d] = iso.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d)).getUTCDay();
}

function isSundayIso(iso) {
  return weekdayIso(iso) === 0;
}

function isMondayIso(iso) {
  return weekdayIso(iso) === 1;
}

function usesSundayPapers(iso) {
  return iso >= SUNDAY_PAPERS_FROM;
}

function usesWeeklyRevision(iso) {
  return isMondayIso(iso) && iso >= WEEKLY_REVISION_FROM;
}

function weeklyPaperId(mondayIso) {
  return `${WEEKLY_PAPER_PREFIX}${mondayIso}`;
}

function isWeeklyPaperId(paperId) {
  return /^weekly-\d{4}-\d{2}-\d{2}$/.test(String(paperId || "").trim());
}

/** Morning this news date's quiz opens. */
function opensOnIso(iso) {
  const next = addDaysIso(iso, 1);
  if (isSundayIso(next) && next < SUNDAY_PAPERS_FROM) {
    return addDaysIso(next, 1);
  }
  return next;
}

/** True once the paper quiz is open (6:00 AM IST on [opensOnIso]). */
function isLive(iso, parts = istParts()) {
  if (isSundayIso(iso)) return false;
  const opensIso = opensOnIso(iso);
  return parts.iso > opensIso || (parts.iso === opensIso && parts.hour >= OPEN_HOUR_IST);
}

function isWeeklyPaperLive(mondayIso, parts = istParts()) {
  if (!usesWeeklyRevision(mondayIso)) return false;
  return (
    parts.iso > mondayIso ||
    (parts.iso === mondayIso && parts.hour >= OPEN_HOUR_IST)
  );
}

/**
 * Daily news paper currently live. Null on weekly-revision Mondays, before
 * 6 AM, and on pre-cutover Sundays.
 */
function paperQuizContentIso(parts = istParts()) {
  if (usesWeeklyRevision(parts.iso)) return null;
  if (isSundayIso(parts.iso) && parts.iso < SUNDAY_PAPERS_FROM) return null;
  let cursor = addDaysIso(parts.iso, -1);
  if (isSundayIso(cursor)) cursor = addDaysIso(cursor, -1);
  if (isSundayIso(cursor) || !isLive(cursor, parts)) return null;
  return cursor;
}

/** Live paper id, including `weekly-YYYY-MM-DD` on revision Mondays. */
function paperQuizPaperId(parts = istParts()) {
  if (usesWeeklyRevision(parts.iso)) {
    return isWeeklyPaperLive(parts.iso, parts) ? weeklyPaperId(parts.iso) : null;
  }
  return paperQuizContentIso(parts);
}

/** News dates for the week a Monday revision covers: previous Mon–Sat. */
function weeklyRevisionSourceDates(mondayIso) {
  const dates = [];
  for (let i = 7; i >= 2; i--) {
    const iso = addDaysIso(mondayIso, -i);
    if (!isSundayIso(iso)) dates.push(iso);
  }
  return dates;
}

module.exports = {
  SUNDAY_PAPERS_FROM,
  WEEKLY_REVISION_FROM,
  WEEKLY_PAPER_PREFIX,
  OPEN_HOUR_IST,
  IST_OFFSET_MS,
  formatIsoDate,
  istParts,
  addDaysIso,
  isSundayIso,
  isMondayIso,
  usesSundayPapers,
  usesWeeklyRevision,
  weeklyPaperId,
  isWeeklyPaperId,
  opensOnIso,
  isLive,
  isWeeklyPaperLive,
  paperQuizContentIso,
  paperQuizPaperId,
  weeklyRevisionSourceDates,
};
