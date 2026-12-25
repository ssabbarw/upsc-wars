/**
 * Monday weekly revision — questions most people got wrong last week.
 *
 * Reads existing `question_stats/{uuid}` counters. Does not write per-answer
 * rows. Publishes `daily_ca_weekly/{mondayIso}`.
 */
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const admin = require("firebase-admin");
const {
  istParts,
  isMondayIso,
  usesWeeklyRevision,
  weeklyRevisionSourceDates,
} = require("./schedule");

const LIVE = "daily_mcqs";
const WEEKLY = "daily_ca_weekly";
const STATS = "question_stats";
const WEEKLY_SIZE = 10;
const MIN_QUESTIONS = 5;
const MAX_PER_DAY = 3;

function db() {
  return admin.firestore();
}

function liveDocRef(iso) {
  const [y, m, d] = iso.split("-");
  return db().collection(LIVE).doc(y).collection(m).doc(d);
}

function questionList(raw) {
  if (Array.isArray(raw)) return raw.filter((q) => q && typeof q === "object");
  if (raw && typeof raw === "object") {
    return Object.keys(raw)
      .sort((a, b) => Number(a) - Number(b))
      .map((k) => raw[k])
      .filter((q) => q && typeof q === "object");
  }
  return [];
}

function wrongRate(stats) {
  const attempts = Number(stats.total_attempts) || 0;
  const incorrect = Number(stats.incorrect_count) || 0;
  if (attempts <= 0) return { attempts: 0, rate: -1 };
  return { attempts, rate: incorrect / attempts };
}

async function loadDayQuestions(iso) {
  const snap = await liveDocRef(iso).get();
  if (!snap.exists) return [];
  return questionList((snap.data() || {}).questions).map((q) => ({
    ...q,
    _sourceDate: iso,
  }));
}

async function loadStats(uuids) {
  const out = new Map();
  const unique = [...new Set(uuids.filter(Boolean))];
  for (let i = 0; i < unique.length; i += 100) {
    const chunk = unique.slice(i, i + 100);
    const refs = chunk.map((id) => db().collection(STATS).doc(id));
    const snaps = await db().getAll(...refs);
    snaps.forEach((snap, idx) => {
      out.set(chunk[idx], snap.exists ? snap.data() || {} : {});
    });
  }
  return out;
}

function pickHardest(candidates) {
  const ranked = [...candidates].sort((a, b) => {
    if (b.rate !== a.rate) return b.rate - a.rate;
    if (b.attempts !== a.attempts) return b.attempts - a.attempts;
    return String(a.uuid).localeCompare(String(b.uuid));
  });

  const picked = [];
  const perDay = {};
  const seen = new Set();

  function take(item, cap) {
    if (picked.length >= WEEKLY_SIZE) return;
    if (seen.has(item.uuid)) return;
    const n = perDay[item.sourceDate] || 0;
    if (n >= cap) return;
    seen.add(item.uuid);
    perDay[item.sourceDate] = n + 1;
    picked.push(item);
  }

  // First pass: spread across days, hardest first.
  for (const item of ranked) take(item, 1);
  for (const item of ranked) take(item, MAX_PER_DAY);
  for (const item of ranked) take(item, WEEKLY_SIZE);
  return picked;
}

async function buildWeeklyRevision(mondayIso, { force = false } = {}) {
  if (!usesWeeklyRevision(mondayIso) || !isMondayIso(mondayIso)) {
    return { skipped: true, reason: "not_weekly_monday", monday: mondayIso };
  }

  const weeklyRef = db().collection(WEEKLY).doc(mondayIso);
  const existing = await weeklyRef.get();
  if (existing.exists && !force) {
    const count = questionList((existing.data() || {}).questions).length;
    if (count >= MIN_QUESTIONS) {
      return { skipped: true, reason: "already_published", monday: mondayIso, count };
    }
  }

  const sourceDates = weeklyRevisionSourceDates(mondayIso);
  const dayQuestions = (
    await Promise.all(sourceDates.map((iso) => loadDayQuestions(iso)))
  ).flat();
  if (dayQuestions.length < MIN_QUESTIONS) {
    return {
      skipped: true,
      reason: "fewer_than_5",
      monday: mondayIso,
      available: dayQuestions.length,
    };
  }

  const statsByUuid = await loadStats(dayQuestions.map((q) => q.uuid));
  const candidates = dayQuestions
    .filter((q) => q && q.uuid)
    .map((q) => {
      const stats = statsByUuid.get(String(q.uuid)) || {};
      const { attempts, rate } = wrongRate(stats);
      return {
        uuid: String(q.uuid),
        sourceDate: q._sourceDate,
        question: q,
        attempts,
        rate,
      };
    });

  const picked = pickHardest(candidates);
  if (picked.length < MIN_QUESTIONS) {
    return {
      skipped: true,
      reason: "pick_too_small",
      monday: mondayIso,
      count: picked.length,
    };
  }

  const questions = picked.map((item, index) => {
    const q = { ...item.question };
    delete q._sourceDate;
    const meta = { ...(q.meta || {}) };
    meta.weekly_order = index + 1;
    meta.source_date = meta.source_date || item.sourceDate;
    q.meta = meta;
    return q;
  });

  await weeklyRef.set({
    metadata: {
      monday: mondayIso,
      paper_id: `weekly-${mondayIso}`,
      question_count: questions.length,
      source_dates: sourceDates,
      selection: "most_wrong",
      published_at: new Date().toISOString(),
    },
    questions,
    picks: picked.map((item) => ({
      uuid: item.uuid,
      source_date: item.sourceDate,
      attempts: item.attempts,
      wrong_rate: item.rate < 0 ? null : Number(item.rate.toFixed(4)),
    })),
  });

  return {
    ok: true,
    monday: mondayIso,
    count: questions.length,
    source_dates: sourceDates,
  };
}

exports.buildWeeklyRevision = buildWeeklyRevision;

exports.publishDailyCaWeekly = onSchedule(
  {
    schedule: "30 5 * * 1",
    timeZone: "Asia/Kolkata",
    region: "asia-south1",
    timeoutSeconds: 180,
  },
  async () => {
    const monday = istParts().iso;
    try {
      const result = await buildWeeklyRevision(monday);
      console.log("publishDailyCaWeekly", monday, result);
      return result;
    } catch (e) {
      console.error("publishDailyCaWeekly", monday, e);
      return { monday, failed: true, error: String(e && e.message ? e.message : e) };
    }
  },
);

exports.adminPublishDailyCaWeekly = onCall(
  { region: "asia-south1", timeoutSeconds: 180 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in required.");
    }
    const email = String(request.auth.token.email || "")
      .trim()
      .toLowerCase();
    const allowed = new Set([
      "sachinsabbarwal@gmail.com",
      "upscwars@gmail.com",
      "tinyminyapps@gmail.com",
      "upscmcqpractice@gmail.com",
    ]);
    if (!allowed.has(email)) {
      throw new HttpsError("permission-denied", "Admin only.");
    }
    const monday =
      String((request.data && request.data.date) || "").trim() || istParts().iso;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(monday)) {
      throw new HttpsError("invalid-argument", "date must be YYYY-MM-DD.");
    }
    const force = Boolean(request.data && request.data.force);
    return buildWeeklyRevision(monday, { force });
  },
);
