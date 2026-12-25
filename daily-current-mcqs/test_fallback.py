"""Unit tests for leave-day fallback question selection and success email copy."""

from __future__ import annotations

import os
import random
import sys
import unittest
from datetime import date, datetime
from unittest.mock import patch

ROOT = os.path.dirname(os.path.abspath(__file__))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)
os.chdir(ROOT)

from services.email_service import PipelineReport
from services.fallback import (
    collect_recent_questions,
    fallback_note,
    lookback_dates,
    pick_random_questions,
    question_list,
    to_draft_questions,
)


def _live_question(text: str, option: str = "a") -> dict:
    return {
        "uuid": f"uuid-{text}",
        "meta": {"gs_subject": "Polity", "topic": text, "source_date": "2026-12-20"},
        "shared": {"question_type": "direct", "correct_option": option},
        "en": {"display_text": text, "final_explanation": "Because."},
        "hi": {"display_text": f"HI {text}"},
    }


class FallbackHelpersTest(unittest.TestCase):
    def test_question_list_accepts_array_and_numeric_map(self):
        q1 = _live_question("One")
        q2 = _live_question("Two")
        self.assertEqual(question_list([q1, q2]), [q1, q2])
        self.assertEqual(question_list({"2": q2, "1": q1}), [q1, q2])

    def test_lookback_excludes_today_and_covers_seven_days(self):
        today = date(2026, 12, 25)
        days = lookback_dates(today)
        self.assertEqual(len(days), 7)
        self.assertEqual(days[0], date(2026, 12, 24))
        self.assertEqual(days[-1], date(2026, 12, 18))
        self.assertNotIn(today, days)

    def test_collect_skips_missing_days_and_dedupes(self):
        shared = _live_question("Same stem")
        pool, dates = collect_recent_questions([
            ("2026-12-24", {"questions": [shared, _live_question("Day 24")]}),
            ("2026-12-23", None),
            ("2026-12-22", {"questions": {"1": shared, "2": _live_question("Day 22")}}),
        ])
        texts = [q["en"]["display_text"] for q in pool]
        self.assertEqual(texts, ["Same stem", "Day 24", "Day 22"])
        self.assertEqual(dates, ["2026-12-24", "2026-12-22"])
        self.assertEqual(pool[0]["_source_date"], "2026-12-24")

    def test_pick_random_returns_ten_from_larger_pool(self):
        pool = [_live_question(f"Q{i}") for i in range(20)]
        picked = pick_random_questions(pool, count=10, rng=random.Random(7))
        self.assertEqual(len(picked), 10)
        self.assertEqual(len({q["en"]["display_text"] for q in picked}), 10)

    def test_to_draft_questions_marks_fallback_and_new_ids(self):
        picked = collect_recent_questions([
            ("2026-12-24", {"questions": [_live_question("Alpha")]}),
        ])[0]
        drafts = to_draft_questions(picked, date(2026, 12, 25))
        self.assertEqual(len(drafts), 1)
        draft = drafts[0]
        self.assertEqual(draft["draft_id"], "d1")
        self.assertFalse(draft["chosen"])
        self.assertTrue(draft["meta"]["fallback"])
        self.assertEqual(draft["meta"]["fallback_from_date"], "2026-12-24")
        self.assertEqual(draft["meta"]["current_affairs_date"], "2026-12-25")
        self.assertEqual(draft["hi"]["display_text"], "HI Alpha")
        self.assertNotEqual(draft["uuid"], picked[0]["uuid"])

    def test_fallback_note_mentions_leave_day_and_sources(self):
        note = fallback_note(
            question_count=10,
            source_dates=["2026-12-24", "2026-12-23"],
        )
        self.assertIn("unreachable", note)
        self.assertIn("last 7 days", note)
        self.assertIn("10 random questions", note)
        self.assertIn("2026-12-24", note)


class FallbackEmailTest(unittest.TestCase):
    def test_success_email_states_fallback(self):
        report = PipelineReport("2026-12-25")
        report.mark_success(
            question_count=10,
            questions_target=10,
            subjects=["Polity"],
            reachable_sources=[],
            failed_sources=["InsightsIAS", "PWOnlyIAS", "ForumIAS"],
            hindi_ok=True,
            fallback_note=fallback_note(
                question_count=10,
                source_dates=["2026-12-24"],
            ),
        )
        sent = {}

        def _capture(subject, body):
            sent["subject"] = subject
            sent["body"] = body

        start = datetime(2026, 12, 25, 20, 0, 0)
        end = datetime(2026, 12, 25, 20, 1, 0)
        with patch("services.email_service.send_email", side_effect=_capture):
            report.send_summary(start=start, end=end)

        self.assertIn("SUCCESS — 2026-12-25 (fallback: last 7 days)", sent["subject"])
        self.assertIn("All coaching source URLs were unreachable", sent["body"])
        self.assertIn("fallback test of 10 random questions from the last 7 days", sent["body"])
        self.assertIn("Questions:        10/10", sent["body"])


if __name__ == "__main__":
    unittest.main()
