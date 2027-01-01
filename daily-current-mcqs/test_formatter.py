import unittest

from services.formatter import format_display_text


class FormatDisplayTextNumberTests(unittest.TestCase):
    def test_preserves_year_at_end_of_statement(self):
        raw = (
            "Consider the following statements regarding parliamentary devices "
            "used in Indian legislatures:\n"
            "1. Zero Hour finds explicit mention in the Rules of Procedure.\n"
            "2. Zero Hour is an Indian parliamentary innovation that emerged in the year 1962.\n"
            "3. Unlike Zero Hour, Question Hour is governed by provisions laid down in the Rules.\n"
            "\n"
            "Which of the above statements is/are correct?\n\n"
            "(a) 1 and 2 only\n"
            "(b) 2 and 3 only\n"
            "(c) 1 and 3 only\n"
            "(d) 1, 2 and 3"
        )
        self.assertEqual(format_display_text(raw, "statement-based"), raw)

    def test_splits_inline_statements_without_breaking_years(self):
        raw = (
            "Consider the following: "
            "1. Adopted in 1950. "
            "2. Emerged in the year 1962. "
            "3. Governed by rules. "
            "Which of the above is correct? "
            "(a) 1 only (b) 2 and 3 only (c) 1 and 3 only (d) 1, 2 and 3"
        )
        expected = (
            "Consider the following:\n"
            "1. Adopted in 1950.\n"
            "2. Emerged in the year 1962.\n"
            "3. Governed by rules.\n\n"
            "Which of the above is correct?\n\n"
            "(a) 1 only\n"
            "(b) 2 and 3 only\n"
            "(c) 1 and 3 only\n"
            "(d) 1, 2 and 3"
        )
        self.assertEqual(format_display_text(raw, "statement-based"), expected)

    def test_rejoins_previously_broken_year_inline(self):
        raw = (
            "Consider the following:\n"
            "1. First statement.\n"
            "2. Zero Hour emerged in the year \n"
            "1962. 3. Third statement.\n\n"
            "Which of the above is correct?\n\n"
            "(a) 1 only\n(b) 2 only\n(c) 3 only\n(d) All"
        )
        expected = (
            "Consider the following:\n"
            "1. First statement.\n"
            "2. Zero Hour emerged in the year 1962.\n"
            "3. Third statement.\n\n"
            "Which of the above is correct?\n\n"
            "(a) 1 only\n(b) 2 only\n(c) 3 only\n(d) All"
        )
        self.assertEqual(format_display_text(raw, "statement-based"), expected)

    def test_rejoins_previously_broken_short_number_inline(self):
        raw = (
            "Consider the following:\n"
            "1. First statement.\n"
            "2. Amended by Amendment No.\n"
            "42. 3. Third statement.\n\n"
            "Which of the above is correct?"
        )
        expected = (
            "Consider the following:\n"
            "1. First statement.\n"
            "2. Amended by Amendment No. 42.\n"
            "3. Third statement.\n\n"
            "Which of the above is correct?"
        )
        self.assertEqual(format_display_text(raw, "statement-based"), expected)

    def test_rejoins_previously_broken_solo_year_line(self):
        raw = (
            "Consider the following:\n"
            "1. First statement.\n"
            "2. Emerged in the year\n"
            "1962.\n"
            "3. Third statement."
        )
        expected = (
            "Consider the following:\n"
            "1. First statement.\n"
            "2. Emerged in the year 1962.\n"
            "3. Third statement."
        )
        self.assertEqual(format_display_text(raw, "statement-based"), expected)

    def test_preserves_multidigit_line_start_number(self):
        raw = (
            "Consider:\n"
            "1. First.\n"
            "12. Twelfth item."
        )
        self.assertEqual(format_display_text(raw, "direct"), raw)

    def test_hindi_inline_statements_with_year(self):
        raw = (
            "निम्नलिखित कथनों पर विचार करें: "
            "1. शून्य काल 1962 में उभरा। "
            "2. प्रश्नकाल नियमों में उल्लिखित है।"
        )
        expected = (
            "निम्नलिखित कथनों पर विचार करें:\n"
            "1. शून्य काल 1962 में उभरा।\n"
            "2. प्रश्नकाल नियमों में उल्लिखित है।"
        )
        self.assertEqual(format_display_text(raw, "statement-based"), expected)

    def test_rejoins_prose_year_split_after_comma(self):
        raw = (
            "The National Pharmaceutical Pricing Authority (NPPA) recently capped "
            "trade margins on 137 non-scheduled anti-cancer drugs under Paragraph 19 "
            "of the Drugs (Prices Control) Order (DPCO),\n"
            "2013. Which of the following best describes the price-control regime?\n\n"
            "(a) A\n(b) B\n(c) C\n(d) D"
        )
        expected = (
            "The National Pharmaceutical Pricing Authority (NPPA) recently capped "
            "trade margins on 137 non-scheduled anti-cancer drugs under Paragraph 19 "
            "of the Drugs (Prices Control) Order (DPCO), 2013. Which of the following "
            "best describes the price-control regime?\n\n"
            "(a) A\n(b) B\n(c) C\n(d) D"
        )
        self.assertEqual(format_display_text(raw, "direct"), expected)

    def test_does_not_merge_list_without_colon(self):
        raw = (
            "Consider the following statements\n"
            "1. First statement.\n"
            "2. Second statement.\n"
            "Which is correct?"
        )
        self.assertEqual(format_display_text(raw, "statement-based"), raw)


if __name__ == "__main__":
    unittest.main()
