"""
pipeline.py
Entry point. Orchestrates the full daily MCQ pipeline.

Steps:
    1. Build and validate source URLs
    2. Harvest distinct news topics (one search call)
    3. Generate 1 English MCQ per topic, 2–3 topics per call
    4. Transform → draft schema (GS subject + CA tags)
    5. Format EN display fields
    6. Write daily_ca_drafts/{YYYY-MM-DD} (no Hindi)
    7. Email + FCM the admin

If every source URL is unreachable (coaching leave day), skip harvest and
write a draft of 10 random questions from the last 7 published papers.

Sunday is skipped. Hindi runs later when the admin publishes 5–10 items.

Cron: Cloud Function `generateDailyCa` at 8:00 PM IST daily (pipeline no-ops on Sunday).

Run:
    python pipeline.py
    python pipeline.py --date 2026-06-05
    python pipeline.py --questions 5
    python pipeline.py --dry-run
    python pipeline.py --local --questions 6
    python preview.py --questions 6
"""

import config.bootstrap  # noqa: F401 — silence google EOL warnings on Python 3.9

import json
import logging
import argparse
from pathlib import Path

from datetime import date, datetime, timedelta
import config.settings as settings
from config.settings import (
    QUESTIONS_TARGET,
    QUESTIONS_MIN,
    QUESTIONS_MAX,
    MIN_QUESTIONS_TO_WRITE,
    PROMPT_VERSION,
    ADMIN_NOTIFY_EMAIL,
)
from services.url_builder   import build_urls, validate_urls
from services.llm           import generate_mcqs
from services.transformer   import transform_all_questions, build_draft_document
from services.formatter     import format_all_questions
from services.firestore     import write_draft, notify_admin_fcm
from services.email_service import PipelineReport
from services.fallback      import (
    FALLBACK_QUESTION_COUNT,
    LOOKBACK_DAYS,
    fallback_note,
    load_recent_live_questions,
    pick_random_questions,
    to_draft_questions,
)

logging.basicConfig(
    level   = logging.INFO,
    format  = "%(asctime)s %(levelname)s %(message)s",
    datefmt = "%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger(__name__)
PREVIEW_DIR = Path(__file__).resolve().parent / "preview"


def write_local_preview(document: dict) -> Path:
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    out = PREVIEW_DIR / "latest.json"
    out.write_text(
        json.dumps(document, indent=2, ensure_ascii=False, default=str),
        encoding="utf-8",
    )
    log.info(f"Local preview JSON → {out}")
    return out


def _notify_admin(
    date_str: str,
    question_count: int,
    failed: bool,
    fallback: bool = False,
):
    title = (
        f"CA draft failed — {date_str}"
        if failed
        else f"CA review ready — {date_str}"
    )
    if failed:
        body = "Generation failed. Check the pipeline email."
    elif fallback:
        body = (
            f"{question_count} fallback drafts ready from the last 7 days. "
            "Pick 5–10 and publish."
        )
    else:
        body = f"{question_count} English drafts ready. Pick 5–10 and publish."
    try:
        notify_admin_fcm(
            ADMIN_NOTIFY_EMAIL,
            title,
            body,
            {
                "kind": "daily_ca_review",
                "date": date_str,
            },
        )
    except Exception as e:
        log.warning(f"Admin FCM failed: {e}")


def _pipeline_result(
    date_str: str,
    *,
    ok: bool,
    skipped: bool = False,
    question_count: int = 0,
    error: str | None = None,
    reason: str | None = None,
) -> dict:
    return {
        "ok": ok,
        "skipped": skipped,
        "date": date_str,
        "question_count": question_count,
        "error": error,
        "reason": reason,
    }


def _run_leave_day_fallback(
    *,
    today: date,
    date_str: str,
    report: PipelineReport,
    failed_urls: list[dict],
    local: bool,
    is_weekend_pack: bool,
    fallback_reason: str = "urls_unreachable",
) -> dict:
    """
    No-news day (holiday, leave day, or Sunday):
    Write a draft of random questions from the last 7 published papers.
    """
    if fallback_reason == "sunday":
        log.info(
            "Sunday — building a fallback revision draft from "
            f"the last {LOOKBACK_DAYS} days"
        )
    else:
        log.warning(
            "All source URLs unreachable — building a fallback draft from "
            f"the last {LOOKBACK_DAYS} days"
        )
        report.add_warning(
            "All source URLs unreachable. Using last-7-days fallback questions."
        )

    try:
        pool, source_dates = load_recent_live_questions(today, days=LOOKBACK_DAYS)
    except Exception as e:
        report.add_error(
            f"Fallback failed ({fallback_reason}): {e}"
        )
        if not local:
            _notify_admin(date_str, 0, failed=True)
        return _pipeline_result(
            date_str,
            ok=False,
            error=f"Fallback failed ({fallback_reason}).",
            reason=fallback_reason,
        )

    picked = pick_random_questions(pool, count=FALLBACK_QUESTION_COUNT)
    transformed = to_draft_questions(picked, today)
    question_count = len(transformed)
    log.info(
        f"Fallback picked {question_count} questions from "
        f"{len(pool)} available across {source_dates or ['no papers']}"
    )

    if question_count < MIN_QUESTIONS_TO_WRITE:
        report.add_error(
            f"Fallback ({fallback_reason}) found only "
            f"{question_count} questions — below minimum {MIN_QUESTIONS_TO_WRITE}."
        )
        if not local:
            _notify_admin(date_str, question_count, failed=True)
        return _pipeline_result(
            date_str,
            ok=False,
            question_count=question_count,
            error=f"Fallback found only {question_count} questions.",
            reason=fallback_reason,
        )

    if question_count < FALLBACK_QUESTION_COUNT:
        report.add_warning(
            f"Fallback below target: {question_count}/{FALLBACK_QUESTION_COUNT} "
            "questions available from the last 7 days"
        )

    log.info("Formatting fallback English display fields...")
    transformed = format_all_questions(transformed)

    note = fallback_note(
        question_count=question_count,
        source_dates=source_dates,
        reason=fallback_reason,
    )
    raw_data = {
        "news_items_found": [],
        "topics_covered": [],
        "generated_at": datetime.now().isoformat(),
        "fallback": True,
        "fallback_reason": fallback_reason,
        "fallback_source_dates": source_dates,
    }
    document = build_draft_document(
        transformed_questions = transformed,
        raw_data              = raw_data,
        reachable_urls        = [],
        failed_urls           = failed_urls,
        target_date           = today,
        prompt_version        = PROMPT_VERSION,
        sonnet_model          = settings.MCQ_MODEL,
        is_weekend_pack       = is_weekend_pack,
    )
    document["selected_topics"] = []
    document["fallback"] = True
    document["fallback_reason"] = fallback_reason
    document["fallback_source_dates"] = source_dates
    document["hindi_available"] = all(
        isinstance(q.get("hi"), dict) and q.get("hi") for q in transformed
    )
    document["metadata"]["fallback"] = True
    document["metadata"]["fallback_reason"] = fallback_reason
    document["metadata"]["fallback_source_dates"] = source_dates
    document["metadata"]["fallback_note"] = note

    if local:
        write_local_preview(document)
        log.info(
            f"═══ Local fallback preview ready — {question_count} questions "
            "from the last 7 days. Run: python preview.py --serve-only"
        )
        return _pipeline_result(
            date_str, ok=True, question_count=question_count, reason="local_fallback"
        )

    try:
        write_draft(date_str, document)
        log.info("Fallback draft write complete")
    except Exception as e:
        report.add_error(f"Firestore draft write failed: {e}")
        _notify_admin(date_str, question_count, failed=True)
        return _pipeline_result(
            date_str,
            ok=False,
            question_count=question_count,
            error=f"Firestore draft write failed: {e}",
            reason="write_failed",
        )

    subjects = list(set(q["meta"].get("gs_subject", "") for q in transformed))
    report.mark_success(
        question_count    = question_count,
        questions_target  = FALLBACK_QUESTION_COUNT,
        subjects          = subjects,
        reachable_sources = [],
        failed_sources    = [u["name"] for u in failed_urls],
        hindi_ok          = bool(document["hindi_available"]),
        fallback_note     = note,
    )
    _notify_admin(date_str, question_count, failed=False, fallback=True)
    log.info(
        f"═══ Fallback draft ready — {question_count} questions from last 7 days ═══"
    )
    return _pipeline_result(
        date_str,
        ok=True,
        question_count=question_count,
        reason="sunday_fallback" if fallback_reason == "sunday" else "leave_day_fallback",
    )


def run(today: date = None, questions_target: int = None, local: bool = False):
    if today is None:
        today = date.today()

    date_str = today.strftime("%Y-%m-%d")
    outcome = _pipeline_result(date_str, ok=False)

    is_weekend_pack = False
    if questions_target is None:
        questions_target = QUESTIONS_TARGET

    start     = datetime.now()
    report    = PipelineReport(date_str)

    # Sunday: no news published — build a free revision draft from last 7 days.
    if today.weekday() == 6:
        try:
            outcome = _run_leave_day_fallback(
                today=today,
                date_str=date_str,
                report=report,
                failed_urls=[],
                local=local,
                is_weekend_pack=is_weekend_pack,
                fallback_reason="sunday",
            )
        finally:
            if not local:
                report.send_summary(start=start, end=datetime.now())
        return outcome

    log.info(
        f"═══ UPSC MCQ Pipeline starting — {date_str} "
        f"({questions_target} questions"
        f"{', weekend pack' if is_weekend_pack else ''}) ═══"
    )

    try:
        # ── Step 1: Build and validate URLs ───────────────────────────────────
        dates_for_urls = [today]
        if is_weekend_pack:
            dates_for_urls = [today - timedelta(days=1), today]

        all_urls = []
        seen = set()
        for d in dates_for_urls:
            for u in build_urls(d):
                if u["url"] in seen:
                    continue
                seen.add(u["url"])
                all_urls.append(u)

        reachable_urls, failed = validate_urls(all_urls)

        for u in failed:
            report.add_warning(f"URL unreachable — {u['name']}: {u['url']}")

        if not reachable_urls:
            outcome = _run_leave_day_fallback(
                today=today,
                date_str=date_str,
                report=report,
                failed_urls=failed,
                local=local,
                is_weekend_pack=is_weekend_pack,
            )
            return outcome

        # ── Step 2: Harvest topics, then 1 MCQ each ───────────────────────────
        try:
            raw_data = generate_mcqs(
                today_str        = today.strftime("%B %d, %Y"),
                reachable_urls   = reachable_urls,
                questions_target = questions_target,
            )
        except Exception as e:
            report.add_error(f"MCQ generation failed: {e}")
            if not local:
                _notify_admin(date_str, 0, failed=True)
            outcome = _pipeline_result(
                date_str,
                ok=False,
                error=f"MCQ generation failed: {e}",
                reason="generation_failed",
            )
            return outcome

        raw_questions  = raw_data.get("questions", [])
        log.info(f"Generated {len(raw_questions)} raw questions")

        # ── Step 3: Transform LLM output → Firestore schema ───────────────────
        month_str = today.strftime("%Y-%m")
        transformed = transform_all_questions(
            raw_questions         = raw_questions,
            current_affairs_date  = date_str,
            current_affairs_month = month_str,
        )
        question_count = len(transformed)
        log.info(f"{question_count} questions passed validation")

        skipped = len(raw_questions) - question_count
        if skipped > 0:
            report.add_warning(f"{skipped} questions failed validation and were skipped")

        # ── Quality gate ───────────────────────────────────────────────────────
        below_min = question_count < MIN_QUESTIONS_TO_WRITE
        if below_min and not local:
            report.add_error(
                f"Only {question_count} valid questions — below minimum "
                f"{MIN_QUESTIONS_TO_WRITE}. Nothing written to Firestore."
            )
            _notify_admin(date_str, question_count, failed=True)
            outcome = _pipeline_result(
                date_str,
                ok=False,
                question_count=question_count,
                error=(
                    f"Only {question_count} valid questions — below minimum "
                    f"{MIN_QUESTIONS_TO_WRITE}."
                ),
                reason="below_min",
            )
            return outcome
        if below_min and local:
            report.add_warning(
                f"Only {question_count} valid questions — writing local preview anyway."
            )

        if question_count < questions_target:
            report.add_warning(
                f"Below target: {question_count}/{questions_target} questions generated"
            )

        # ── Step 4: Format EN display fields (no Hindi until publish) ────────
        log.info("Formatting English display fields...")
        transformed = format_all_questions(transformed)

        document = build_draft_document(
            transformed_questions = transformed,
            raw_data              = raw_data,
            reachable_urls        = reachable_urls,
            failed_urls           = failed,
            target_date           = today,
            prompt_version        = PROMPT_VERSION,
            sonnet_model          = settings.MCQ_MODEL,
            is_weekend_pack       = is_weekend_pack,
        )
        document["selected_topics"] = raw_data.get("selected_topics") or []

        if local:
            write_local_preview(document)
            log.info(
                f"═══ Local preview ready — {question_count} English questions. "
                "Run: python preview.py --serve-only"
            )
            outcome = _pipeline_result(
                date_str, ok=True, question_count=question_count, reason="local"
            )
            return outcome

        try:
            write_draft(date_str, document)
            log.info("Draft write complete")
        except Exception as e:
            report.add_error(f"Firestore draft write failed: {e}")
            _notify_admin(date_str, question_count, failed=True)
            outcome = _pipeline_result(
                date_str,
                ok=False,
                question_count=question_count,
                error=f"Firestore draft write failed: {e}",
                reason="write_failed",
            )
            return outcome

        subjects = list(set(q["meta"].get("gs_subject", "") for q in transformed))
        report.mark_success(
            question_count   = question_count,
            questions_target = questions_target,
            subjects         = subjects,
            reachable_sources= [u["name"] for u in reachable_urls],
            failed_sources   = [u["name"] for u in failed],
            hindi_ok         = False,
        )
        _notify_admin(date_str, question_count, failed=False)
        log.info(f"═══ Draft ready — {question_count} English questions ═══")
        outcome = _pipeline_result(
            date_str, ok=True, question_count=question_count
        )

    except Exception as e:
        report.add_error(f"Unexpected pipeline error: {e}")
        log.exception("Pipeline crashed")
        if not local:
            _notify_admin(date_str, 0, failed=True)
        outcome = _pipeline_result(
            date_str, ok=False, error=str(e), reason="crashed"
        )

    finally:
        if not local:
            report.send_summary(start=start, end=datetime.now())

    return outcome


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="UPSC Daily MCQ Pipeline")
    parser.add_argument(
        "--date",
        type=str,
        default=None,
        help="Target date in YYYY-MM-DD format. Defaults to today.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate URLs only — no API calls, no Firestore write.",
    )
    parser.add_argument(
        "--questions",
        type=int,
        default=None,
        help=(
            f"Number of MCQs to generate ({QUESTIONS_MIN}-{QUESTIONS_MAX}). "
            f"Defaults to QUESTIONS_TARGET env ({QUESTIONS_TARGET})."
        ),
    )
    parser.add_argument(
        "--local",
        action="store_true",
        help="Generate to preview/latest.json — no Firestore, email, or FCM.",
    )
    args = parser.parse_args()

    if args.date:
        try:
            target = date.fromisoformat(args.date)
        except ValueError:
            print(f"Invalid date: {args.date}. Use YYYY-MM-DD.")
            exit(1)
    else:
        target = date.today()

    questions_target = args.questions
    if questions_target is not None and not QUESTIONS_MIN <= questions_target <= QUESTIONS_MAX:
        print(
            f"Invalid --questions value: {questions_target}. "
            f"Must be between {QUESTIONS_MIN} and {QUESTIONS_MAX}."
        )
        exit(1)

    if args.dry_run:
        log.info(f"Dry run for {target}")
        urls = build_urls(target)
        reachable, failed = validate_urls(urls)
        log.info(f"Reachable: {[u['name'] for u in reachable]}")
        log.info(f"Failed:    {[u['name'] for u in failed]}")
    else:
        run(target, questions_target=questions_target, local=args.local)