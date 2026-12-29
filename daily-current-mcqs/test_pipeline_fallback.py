"""Pipeline tests for the leave-day fallback when every source URL is down."""

from __future__ import annotations

import os
import sys
import unittest
from datetime import date
from unittest.mock import patch

ROOT = os.path.dirname(os.path.abspath(__file__))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)
os.chdir(ROOT)

from pipeline import run


def _live_question(i: int) -> dict:
    return {
        "uuid": f"live-{i}",
        "meta": {"gs_subject": "Economy", "topic": f"Topic {i}"},
        "shared": {"question_type": "direct", "correct_option": "b"},
        "en": {
            "display_text": f"Question {i}?\n(a) A\n(b) B\n(c) C\n(d) D",
            "final_explanation": "Because B.",
        },
        "hi": {"display_text": f"प्रश्न {i}"},
        "_source_date": "2026-12-24",
    }


class PipelineFallbackTest(unittest.TestCase):
    def test_unreachable_urls_write_fallback_draft(self):
        failed = [
            {"name": "InsightsIAS", "url": "https://example.com/a"},
            {"name": "PWOnlyIAS", "url": "https://example.com/b"},
            {"name": "ForumIAS", "url": "https://example.com/c"},
        ]
        pool = [_live_question(i) for i in range(12)]
        written = {}

        def _write(date_str, document):
            written["date"] = date_str
            written["document"] = document

        with patch("pipeline.validate_urls", return_value=([], failed)), \
             patch("pipeline.build_urls", return_value=failed), \
             patch(
                 "pipeline.load_recent_live_questions",
                 return_value=(pool, ["2026-12-24", "2026-12-23"]),
             ), \
             patch("pipeline.write_draft", side_effect=_write), \
             patch("pipeline.notify_admin_fcm"), \
             patch("pipeline.PipelineReport.send_summary") as send_summary:
            result = run(date(2026, 12, 25), local=False)

        self.assertTrue(result["ok"])
        self.assertEqual(result["reason"], "leave_day_fallback")
        self.assertEqual(result["question_count"], 10)
        self.assertEqual(written["date"], "2026-12-25")
        document = written["document"]
        self.assertTrue(document["fallback"])
        self.assertEqual(len(document["questions"]), 10)
        self.assertTrue(all(q["meta"]["fallback"] for q in document["questions"]))
        send_summary.assert_called_once()

    def test_unreachable_urls_still_fail_without_enough_recent_questions(self):
        failed = [{"name": "InsightsIAS", "url": "https://example.com/a"}]
        pool = [_live_question(i) for i in range(3)]

        with patch("pipeline.validate_urls", return_value=([], failed)), \
             patch("pipeline.build_urls", return_value=failed), \
             patch(
                 "pipeline.load_recent_live_questions",
                 return_value=(pool, ["2026-12-24"]),
             ), \
             patch("pipeline.write_draft") as write_draft, \
             patch("pipeline.notify_admin_fcm"), \
             patch("pipeline.PipelineReport.send_summary"):
            result = run(date(2026, 12, 25), local=False)

        self.assertFalse(result["ok"])
        self.assertEqual(result["reason"], "urls_unreachable")
        write_draft.assert_not_called()


    def test_sunday_writes_fallback_draft_without_fetching_urls(self):
        pool = [_live_question(i) for i in range(12)]
        written = {}

        def _write(date_str, document):
            written["date"] = date_str
            written["document"] = document

        with patch("pipeline.validate_urls") as validate_urls, \
             patch(
                 "pipeline.load_recent_live_questions",
                 return_value=(pool, ["2026-12-26", "2026-12-25"]),
             ), \
             patch("pipeline.write_draft", side_effect=_write), \
             patch("pipeline.notify_admin_fcm"), \
             patch("pipeline.PipelineReport.send_summary") as send_summary:
            result = run(date(2026, 12, 27), local=False)

        validate_urls.assert_not_called()
        self.assertTrue(result["ok"])
        self.assertEqual(result["reason"], "sunday_fallback")
        self.assertEqual(written["date"], "2026-12-27")
        self.assertTrue(written["document"]["metadata"]["fallback"])
        self.assertEqual(written["document"]["metadata"]["fallback_reason"], "sunday")
        self.assertIn("Sunday", written["document"]["metadata"]["fallback_note"])
        send_summary.assert_called_once()


if __name__ == "__main__":
    unittest.main()
