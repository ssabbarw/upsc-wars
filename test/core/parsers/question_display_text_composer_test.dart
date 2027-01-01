import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/parsers/question_display_text_composer.dart';
import 'package:upsc_wars/core/parsers/question_display_text_parser.dart';

void main() {
  test('stemOnly strips inline options when separate options exist', () {
    const raw =
        'According to Iran, which condition must the U.S. meet? (a) Withdraw troops (b) Lift sanctions (c) Recognize nuclear program (d) Close ports';
    final stem = QuestionDisplayTextParser.stemOnly(
      raw,
      hasSeparateOptions: true,
    );
    expect(stem, 'According to Iran, which condition must the U.S. meet?');
  });

  test('stemOnly keeps full text when options are not separate', () {
    const raw = 'Simple stem with (a) inline marker';
    final stem = QuestionDisplayTextParser.stemOnly(
      raw,
      hasSeparateOptions: false,
    );
    expect(stem, raw);
  });

  test('compose round-trips with parser', () {
    const raw = 'What is 2+2?\n\n(a) 3\n(b) 4\n(c) 5\n(d) 6';
    final parsed = QuestionDisplayTextParser.parse(raw);
    final composed = QuestionDisplayTextComposer.compose(
      stem: parsed.stem,
      optionA: parsed.optionA,
      optionB: parsed.optionB,
      optionC: parsed.optionC,
      optionD: parsed.optionD,
    );
    final again = QuestionDisplayTextParser.parse(composed);
    expect(again.stem, parsed.stem);
    expect(again.optionA, parsed.optionA);
    expect(again.optionB, parsed.optionB);
    expect(again.optionC, parsed.optionC);
    expect(again.optionD, parsed.optionD);
  });

  test('FinalExplanationParts split and join', () {
    const raw = 'Body text.\n\nValue Addition:\nExtra facts.';
    final parts = FinalExplanationParts.split(raw);
    expect(parts.body, 'Body text.');
    expect(parts.valueAddition, 'Extra facts.');
    final joined = FinalExplanationParts.join(
      body: parts.body,
      valueAddition: parts.valueAddition,
    );
    expect(joined, raw);
  });

  test('parse handles inline options on a single line (2025 PYQ footer)', () {
    const raw =
        'In how many of the above rows is the information correctly matched? '
        '(a) Only one (b) Only two (c) All the three (d) None';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(
      parsed.stem,
      'In how many of the above rows is the information correctly matched?',
    );
    expect(parsed.optionA, 'Only one');
    expect(parsed.optionB, 'Only two');
    expect(parsed.optionC, 'All the three');
    expect(parsed.optionD, 'None');
  });

  test('parse handles bold markers immediately before (a)', () {
    const raw =
        '**Which of the pairs given above is/are correctly matched?\n'
        '**(a) 1 and 2 only\n'
        '(b) 3 only\n'
        '(c) 3 and 4 only\n'
        '(d) 1, 2 and 4 only';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(
      parsed.stem,
      '**Which of the pairs given above is/are correctly matched?\n**',
    );
    expect(parsed.optionA, '1 and 2 only');
    expect(parsed.optionB, '3 only');
    expect(parsed.optionC, '3 and 4 only');
    expect(parsed.optionD, '1, 2 and 4 only');
  });

  test('parse does not split incomplete inline markers', () {
    const raw = 'Simple stem with (a) mention and (b) another';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(parsed.stem, raw);
    expect(parsed.optionA, isEmpty);
    expect(parsed.optionB, isEmpty);
    expect(parsed.optionC, isEmpty);
    expect(parsed.optionD, isEmpty);
  });

  test('parse skips earlier (a) mention inside stem before real options', () {
    const raw =
        'Assertion (a): Something is true. Which is correct? '
        '(a) One (b) Two (c) Three (d) Four';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(parsed.stem, 'Assertion (a): Something is true. Which is correct?');
    expect(parsed.optionA, 'One');
    expect(parsed.optionB, 'Two');
    expect(parsed.optionC, 'Three');
    expect(parsed.optionD, 'Four');
  });

  test('parse splits 2-column inline pairs even with stray empty markers', () {
    const raw =
        '1. With reference to investments, consider the following:\n'
        'I. Bonds II. Hedge Funds\n'
        'III. Stocks IV. Venture Capital\n'
        'How many of the above are treated as Alternative Investment Funds?\n\n'
        '(a) Only one (b) Only two\n'
        '(b) \n'
        '(c) Only three (d) All the four\n'
        '(d) ';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(
      parsed.stem,
      '1. With reference to investments, consider the following:\n'
      'I. Bonds II. Hedge Funds\n'
      'III. Stocks IV. Venture Capital\n'
      'How many of the above are treated as Alternative Investment Funds?',
    );
    expect(parsed.optionA, 'Only one');
    expect(parsed.optionB, 'Only two');
    expect(parsed.optionC, 'Only three');
    expect(parsed.optionD, 'All the four');
  });

  test('parse splits 2-column inline option pairs', () {
    const raw =
        'How many of the above are treated as Alternative Investment Funds?\n'
        '(a) Only one (b) Only two\n'
        '(c) Only three (d) All the four';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(
      parsed.stem,
      'How many of the above are treated as Alternative Investment Funds?',
    );
    expect(parsed.optionA, 'Only one');
    expect(parsed.optionB, 'Only two');
    expect(parsed.optionC, 'Only three');
    expect(parsed.optionD, 'All the four');
  });

  test('parse recovers inline pairs with Option B / Option D placeholders', () {
    const raw =
        'How many of the above are treated as Alternative Investment Funds?\n\n'
        '(a) Only one (b) Only two\n'
        '(b) Option B\n'
        '(c) Only three (d) All the four\n'
        '(d) Option D';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(
      parsed.stem,
      'How many of the above are treated as Alternative Investment Funds?',
    );
    expect(parsed.optionA, 'Only one');
    expect(parsed.optionB, 'Only two');
    expect(parsed.optionC, 'Only three');
    expect(parsed.optionD, 'All the four');
  });

  test('parse keeps literal Option B when not paired with inline marker', () {
    const raw =
        'Which choice is best?\n'
        '(a) Option A\n'
        '(b) Option B\n'
        '(c) Option C\n'
        '(d) Option D';
    final parsed = QuestionDisplayTextParser.parse(raw);
    expect(parsed.optionA, 'Option A');
    expect(parsed.optionB, 'Option B');
    expect(parsed.optionC, 'Option C');
    expect(parsed.optionD, 'Option D');
  });
}
