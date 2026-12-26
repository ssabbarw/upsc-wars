import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/shared/widgets/selectable_copy_search_text.dart';

List<String> _bits(String text, QuestionTextEmphasis mode) {
  return [
    for (final r in questionEmphasisRanges(text, mode))
      text.substring(r.start, r.end),
  ];
}

void main() {
  test('quotes are bold; possessives are not', () {
    expect(
      _bits(
        "Candidates should remember the 'forever chemical' nature.",
        QuestionTextEmphasis.quotes,
      ),
      ["'forever chemical'"],
    );
    expect(
      _bits(
        "India's larger share of cultivable land",
        QuestionTextEmphasis.quotes,
      ),
      isEmpty,
    );
    expect(_bits('The answer is "None".', QuestionTextEmphasis.quotes), [
      '"None"',
    ]);
  });

  test('explanation bolds statement and option leads plus verdicts', () {
    const text =
        '• Statement 1 — Incorrect: The Law Member had no voting rights.\n'
        '• Option (a): Correct. Article 5 was a one-time provision.';
    final bits = _bits(text, QuestionTextEmphasis.explanation);
    expect(bits, contains('• Statement 1 — Incorrect:'));
    expect(bits, contains('• Option (a): Correct'));
  });

  test('Option a and Statement 1 are bold mid-sentence', () {
    final bits = _bits(
      'Statement 1 is incorrect, so Option (a) can be eliminated.',
      QuestionTextEmphasis.explanation,
    );
    expect(bits, contains('Statement 1'));
    expect(bits, contains('incorrect'));
    expect(bits, contains('Option (a)'));
  });

  test('incorrect is not split into correct', () {
    final bits = _bits(
      'This statement is incorrect.',
      QuestionTextEmphasis.explanation,
    );
    expect(bits, ['incorrect']);
  });

  test('elimination bolds the number and Evaluate/Eliminate lead-in', () {
    final bits = _bits(
      '1. Evaluate Statement 1: the claim is false.\n'
      '2. Eliminate (a): it describes automatic growth.',
      QuestionTextEmphasis.elimination,
    );
    expect(bits.any((b) => b.startsWith('1.')), isTrue);
    expect(bits.any((b) => b.contains('Evaluate Statement 1')), isTrue);
    expect(bits.any((b) => b.startsWith('2.')), isTrue);
    expect(bits.any((b) => b.contains('Eliminate (a)')), isTrue);
  });

  test('Hindi कथन and गलत are bold in explanations', () {
    final bits = _bits(
      '• कथन 1 — गलत: धारा 4 स्वचालित नहीं है।',
      QuestionTextEmphasis.explanation,
    );
    expect(bits.any((b) => b.contains('कथन 1')), isTrue);
    expect(bits.any((b) => b.contains('गलत')), isTrue);
  });

  test('real explanation leads render bold without changing plain text', () {
    const explanation =
        '• Statement 1 — Incorrect: The Law Member had no voting rights.\n'
        '• Option (b): Correct. Article 5 was a one-time provision.\n'
        "The claim of 'full voting rights from the outset' is false.";
    const base = TextStyle(fontSize: 13, fontWeight: FontWeight.w400);
    final spans = highlightedInlineSpans(
      explanation,
      base,
      const [],
      defaultTextHighlightColor,
      emphasis: QuestionTextEmphasis.explanation,
    ).cast<TextSpan>().toList();

    expect(spans.map((s) => s.text).join(), explanation);

    final bold = spans
        .where((s) => s.style?.fontWeight == FontWeight.w700)
        .map((s) => s.text)
        .join('|');
    expect(bold, contains('Statement 1'));
    expect(bold, contains('Incorrect'));
    expect(bold, contains('Option (b)'));
    expect(bold, contains('Correct'));
    expect(bold, contains("'full voting rights from the outset'"));
  });

  test('broken bold markers are repaired', () {
    expect(
      displayPlainText('**Option (a) is correct ** because Statement 1 holds.'),
      'Option (a) is correct because Statement 1 holds.',
    );
    expect(
      displayPlainText('**Key value addition: **Sterilization matters.'),
      'Key value addition: Sterilization matters.',
    );
    expect(
      normalizeQuestionDisplayText('**- **The East-West Corridor'),
      '• The East-West Corridor',
    );
  });

  test('short section titles are bold', () {
    final bits = _bits(
      'Irrigation Coverage\n'
      'Irrigation plays a crucial role.\n'
      'सही क्रम:\n'
      'पहला संशोधन 1992 में आया।',
      QuestionTextEmphasis.explanation,
    );
    expect(bits, contains('Irrigation Coverage'));
    expect(bits, contains('सही क्रम:'));
  });

  test('Statement-I and Hindi elimination leads are bold', () {
    expect(
      _bits('Statement-II is incorrect.', QuestionTextEmphasis.explanation),
      contains('Statement-II'),
    );
    final elim = _bits(
      '1. कथन 1 का मूल्यांकन करें: दावा गलत है।\n'
      '2. विकल्प (a) को हटाएं: यह स्वचालित वृद्धि बताता है।',
      QuestionTextEmphasis.elimination,
    );
    expect(elim.any((b) => b.contains('कथन 1 का मूल्यांकन करें')), isTrue);
    expect(elim.any((b) => b.contains('विकल्प (a) को हटाएं')), isTrue);
  });
}
