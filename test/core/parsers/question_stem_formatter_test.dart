import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/core/parsers/question_stem_formatter.dart';

List<String> _labels(StemBlock b) =>
    (b as StemList).items.map((i) => i.label).toList();

List<String> _texts(StemBlock b) =>
    (b as StemList).items.map((i) => i.text).toList();

void main() {
  test('plain stem without a list returns null', () {
    expect(
      QuestionStemFormatter.format('Who was the first Governor-General?'),
      isNull,
    );
    expect(
      QuestionStemFormatter.isShortStem('Who was the first Governor-General?'),
      isTrue,
    );
  });

  test('single-newline numeric statements with closing prompt', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following statements regarding the SHANTI Act, 2025:\n'
      '1. It repealed the Atomic Energy Act.\n'
      '2. It retains a flat cap.\n'
      '3. Recourse is contingent upon a contract.\n'
      '\n'
      'Which of the above statements is/are correct?',
    )!;
    expect(blocks, hasLength(3));
    expect((blocks[0] as StemParagraph).emphasized, isTrue);
    expect(_labels(blocks[1]), ['1.', '2.', '3.']);
    expect(_texts(blocks[1]).first, 'It repealed the Atomic Energy Act.');
    final closing = blocks[2] as StemParagraph;
    expect(closing.emphasized, isTrue);
    expect(closing.text, 'Which of the above statements is/are correct?');
  });

  test('closing prompt directly after last statement ends the list', () {
    final blocks = QuestionStemFormatter.format(
      'Consider:\n1. A\n2. B\nWhich is correct?',
    )!;
    expect(_texts(blocks[1]), ['A', 'B']);
    expect((blocks[2] as StemParagraph).emphasized, isTrue);
  });

  test('question number prefix is not treated as a statement', () {
    final blocks = QuestionStemFormatter.format(
      '1. With reference to investments, consider the following:\n'
      'I. Bonds II. Hedge Funds\n'
      'III. Stocks IV. Venture Capital\n'
      'How many of the above are treated as AIFs?',
    )!;
    expect(
      (blocks[0] as StemParagraph).text,
      '1. With reference to investments, consider the following:',
    );
    expect(_labels(blocks[1]), ['I.', 'II.', 'III.', 'IV.']);
    expect(_texts(blocks[1]), [
      'Bonds',
      'Hedge Funds',
      'Stocks',
      'Venture Capital',
    ]);
  });

  test('question number followed by numeric statements', () {
    final blocks = QuestionStemFormatter.format(
      '5. Consider the following:\n1. A\n2. B',
    )!;
    expect((blocks[0] as StemParagraph).text, '5. Consider the following:');
    expect(_texts(blocks[1]), ['A', 'B']);
  });

  test('Statement I: label on its own line', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following statements:\n\n'
      'Statement I:\nBondholders are at lower risk.\n\n'
      'Statement II:\nBondholders are lenders.\n\n'
      'Which one of the following is correct?',
    )!;
    final list = blocks[1] as StemList;
    expect(list.style, StemListStyle.statement);
    expect(_labels(list), ['Statement I', 'Statement II']);
    expect(_texts(list), [
      'Bondholders are at lower risk.',
      'Bondholders are lenders.',
    ]);
    expect((blocks[2] as StemParagraph).emphasized, isTrue);
  });

  test('bold markers in lead-in are preserved', () {
    final blocks = QuestionStemFormatter.format(
      '**Consider the following statements:**\n\n1. A\n2. B\n\n'
      '**Which of the statements given above is/are correct?**',
    )!;
    expect(
      (blocks[0] as StemParagraph).text,
      '**Consider the following statements:**',
    );
    expect(_texts(blocks[1]), ['A', 'B']);
  });

  test('lone numbered line stays a paragraph', () {
    expect(QuestionStemFormatter.format('1. Only one line here'), isNull);
  });

  test('multi-line stem without a list gets a bold first line', () {
    final blocks = QuestionStemFormatter.format(
      'With reference to the Indian economy, consider the following:\n'
      'Bank rate, repo rate and SLR\n'
      'Which of the above can be used to control inflation?',
    )!;
    expect(blocks, hasLength(2));
    final lead = blocks[0] as StemParagraph;
    expect(lead.emphasized, isTrue);
    expect(
      lead.text,
      'With reference to the Indian economy, consider the following:',
    );
    final rest = blocks[1] as StemParagraph;
    expect(rest.emphasized, isFalse);
    expect(
      rest.text,
      'Bank rate, repo rate and SLR\n'
      'Which of the above can be used to control inflation?',
    );
  });
}
