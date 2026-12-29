"""
services/fallback.py

Leave-day fallback: when coaching sources post nothing, reuse published
questions from the last 7 days.
"""

from __future__ import annotations

import copy
import json
import logging
import random
from datetime import date, timedelta

from services.firestore import read_document_or_none
from services.transformer import current_affairs_uuid

log = logging.getLogger(__name__)

LOOKBACK_DAYS = 7
FALLBACK_QUESTION_COUNT = 10


def question_list(raw) -> list[dict]:
    """Normalize Firestore questions stored as a list or a numeric map."""
    if isinstance(raw, list):
        return [q for q in raw if isinstance(q, dict)]
    if isinstance(raw, dict):
        def _sort_key(key):
            text = str(key)
            return (0, int(text)) if text.isdigit() else (1, text)

        return [
            raw[k]
            for k in sorted(raw.keys(), key=_sort_key)
            if isinstance(raw[k], dict)
        ]
    return []


def question_fingerprint(q: dict) -> str:
    en = q.get("en") if isinstance(q.get("en"), dict) else {}
    shared = q.get("shared") if isinstance(q.get("shared"), dict) else {}
    payload = {
        "display_text": str(en.get("display_text") or "").strip(),
        "table_data": en.get("table_data"),
        "correct_option": str(shared.get("correct_option") or "").strip().lower(),
    }
    return json.dumps(payload, sort_keys=True, default=str)


def is_usable_question(q: dict) -> bool:
    if not isinstance(q, dict):
        return False
    shared = q.get("shared") if isinstance(q.get("shared"), dict) else {}
    en = q.get("en") if isinstance(q.get("en"), dict) else {}
    if not str(shared.get("correct_option") or "").strip():
        return False
    display = str(en.get("display_text") or "").strip()
    table = en.get("table_data")
    return bool(display or table)


def collect_recent_questions(
    day_docs: list[tuple[str, dict | None]],
) -> tuple[list[dict], list[str]]:
    """
    Flatten published day documents into a de-duplicated question pool.

    Each item is tagged with `_source_date` (YYYY-MM-DD).
    """
    pool: list[dict] = []
    source_dates: list[str] = []
    seen: set[str] = set()

    for iso, document in day_docs:
        if not document:
            continue
        questions = question_list(document.get("questions"))
        added = 0
        for q in questions:
            if not is_usable_question(q):
                continue
            fp = question_fingerprint(q)
            if fp in seen:
                continue
            seen.add(fp)
            item = copy.deepcopy(q)
            item["_source_date"] = iso
            pool.append(item)
            added += 1
        if added:
            source_dates.append(iso)

    return pool, source_dates


def pick_random_questions(
    pool: list[dict],
    count: int = FALLBACK_QUESTION_COUNT,
    rng: random.Random | None = None,
) -> list[dict]:
    """Return up to `count` random questions from the pool."""
    if count <= 0 or not pool:
        return []
    picker = rng or random.Random()
    if len(pool) <= count:
        picked = list(pool)
        picker.shuffle(picked)
        return picked
    return picker.sample(pool, count)


def to_draft_questions(picked: list[dict], today: date) -> list[dict]:
    """Convert live questions into today's English draft schema."""
    date_str = today.strftime("%Y-%m-%d")
    month_str = today.strftime("%Y-%m")
    drafts = []
    for i, q in enumerate(picked, start=1):
        source_date = str(q.get("_source_date") or "")
        meta = copy.deepcopy(q.get("meta") or {})
        if not isinstance(meta, dict):
            meta = {}
        meta["fallback"] = True
        meta["fallback_from_date"] = source_date or meta.get("source_date") or ""
        meta["pool_order"] = i
        meta["current_affairs_date"] = date_str
        meta["current_affairs_month"] = month_str
        meta["source_kind"] = "current_affairs"
        drafts.append({
            "draft_id": f"d{i}",
            "chosen": False,
            "uuid": current_affairs_uuid(date_str, i),
            "meta": meta,
            "shared": copy.deepcopy(q.get("shared") or {}),
            "en": copy.deepcopy(q.get("en") or {}),
            "hi": copy.deepcopy(q.get("hi") or {}),
        })
    return drafts


def lookback_dates(today: date, days: int = LOOKBACK_DAYS) -> list[date]:
    """Previous `days` calendar dates, newest first. Excludes today."""
    return [today - timedelta(days=offset) for offset in range(1, days + 1)]


def load_recent_live_questions(
    today: date,
    days: int = LOOKBACK_DAYS,
) -> tuple[list[dict], list[str]]:
    """Read published daily_mcqs papers from the last `days` days."""
    day_docs: list[tuple[str, dict | None]] = []
    for d in lookback_dates(today, days):
        iso = d.strftime("%Y-%m-%d")
        try:
            document = read_document_or_none(d)
        except Exception as e:
            log.warning(f"Could not read daily_mcqs for {iso}: {e}")
            document = None
        day_docs.append((iso, document))
        if document:
            log.info(f"Loaded live paper {iso}")
        else:
            log.info(f"No live paper for {iso}")
    return collect_recent_questions(day_docs)


def fallback_note(
    *,
    question_count: int,
    source_dates: list[str],
    lookback_days: int = LOOKBACK_DAYS,
    reason: str = "urls_unreachable",
) -> str:
    dates = ", ".join(source_dates) if source_dates else "none"
    if reason == "sunday":
        return (
            f"Sunday has no news pack. This draft is a revision test of "
            f"{question_count} random questions from the last {lookback_days} "
            f"days (source papers: {dates})."
        )
    return (
        f"All coaching source URLs were unreachable, likely a leave day with "
        f"no news posted. This draft is a fallback test of {question_count} "
        f"random questions from the last {lookback_days} days "
        f"(source papers: {dates})."
    )
