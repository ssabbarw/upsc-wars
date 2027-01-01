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

  test('repairs sentence-ending year split before next statement', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following statements regarding parliamentary devices used '
      'in Indian legislatures:\n'
      '1. Zero Hour finds explicit mention in the Rules of Procedure.\n'
      '2. Zero Hour is an Indian parliamentary innovation that emerged in the year \n'
      '1962. 3. Unlike Zero Hour, Question Hour is governed by provisions laid '
      'down in the Rules of Procedure of Parliament.\n'
      '\n'
      'Which of the above statements is/are correct?',
    )!;
    expect(blocks, hasLength(3));
    expect((blocks[0] as StemParagraph).emphasized, isTrue);
    expect(_labels(blocks[1]), ['1.', '2.', '3.']);
    expect(_texts(blocks[1]), [
      'Zero Hour finds explicit mention in the Rules of Procedure.',
      'Zero Hour is an Indian parliamentary innovation that emerged in the year 1962.',
      'Unlike Zero Hour, Question Hour is governed by provisions laid down in '
          'the Rules of Procedure of Parliament.',
    ]);
    final closing = blocks[2] as StemParagraph;
    expect(closing.emphasized, isTrue);
    expect(closing.text, 'Which of the above statements is/are correct?');
  });

  test('repairs 1-2 digit sentence-ending number split before next statement', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following:\n'
      '1. First statement.\n'
      '2. Amended by Amendment No.\n'
      '42. 3. Third statement.\n'
      '\n'
      'Which is correct?',
    )!;
    expect(blocks, hasLength(3));
    expect(_labels(blocks[1]), ['1.', '2.', '3.']);
    expect(_texts(blocks[1]), [
      'First statement.',
      'Amended by Amendment No. 42.',
      'Third statement.',
    ]);
  });

  test('repairs solo year line split after statement', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following:\n'
      '1. First statement.\n'
      '2. Emerged in the year\n'
      '1962.\n'
      '3. Third statement.\n'
      '\n'
      'Which is correct?',
    )!;
    expect(blocks, hasLength(3));
    expect(_labels(blocks[1]), ['1.', '2.', '3.']);
    expect(_texts(blocks[1]), [
      'First statement.',
      'Emerged in the year 1962.',
      'Third statement.',
    ]);
  });

  test('repairs solo year line at end of final statement', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following:\n'
      '1. First statement.\n'
      '2. Emerged in the year\n'
      '1962.\n'
      '\n'
      'Which is correct?',
    )!;
    expect(blocks, hasLength(3));
    expect(_labels(blocks[1]), ['1.', '2.']);
    expect(_texts(blocks[1]), [
      'First statement.',
      'Emerged in the year 1962.',
    ]);
  });

  test('repairs prose year split after comma (DPCO 2013 case)', () {
    const raw =
        'The National Pharmaceutical Pricing Authority (NPPA) recently capped '
        'trade margins on 137 non-scheduled anti-cancer drugs under Paragraph '
        '19 of the Drugs (Prices Control) Order (DPCO),\n'
        '2013. Which of the following best describes the price-control regime '
        "applicable to 'non-scheduled' drugs under the DPCO?";
    final blocks = QuestionStemFormatter.format(raw)!;
    expect(blocks, hasLength(2));
    final context = blocks[0] as StemParagraph;
    final question = blocks[1] as StemParagraph;
    expect(context.emphasized, isFalse);
    expect(
      context.text,
      'The National Pharmaceutical Pricing Authority (NPPA) recently capped '
      'trade margins on 137 non-scheduled anti-cancer drugs under Paragraph '
      '19 of the Drugs (Prices Control) Order (DPCO), 2013.',
    );
    expect(question.emphasized, isTrue);
    expect(
      question.text,
      'Which of the following best describes the price-control regime '
      "applicable to 'non-scheduled' drugs under the DPCO?",
    );
  });

  test('bolds only the final question in multi-sentence prose', () {
    final blocks = QuestionStemFormatter.format(
      'Sentence one mentions Art. 368 and Dr. B. R. Ambedkar. '
      'Sentence two gives more context. '
      'Which of the following statements is correct?',
    )!;
    expect(blocks, hasLength(2));
    expect((blocks[0] as StemParagraph).emphasized, isFalse);
    expect(
      (blocks[0] as StemParagraph).text,
      'Sentence one mentions Art. 368 and Dr. B. R. Ambedkar. '
      'Sentence two gives more context.',
    );
    expect((blocks[1] as StemParagraph).emphasized, isTrue);
    expect(
      (blocks[1] as StemParagraph).text,
      'Which of the following statements is correct?',
    );
  });

  test('does not split single question containing abbreviations', () {
    expect(
      QuestionStemFormatter.format(
        'What did Dr. B. R. Ambedkar say about Article 32?',
      ),
      isNull,
    );
  });

  test('bolds only the final Hindi question after danda', () {
    final blocks = QuestionStemFormatter.format(
      'राष्ट्रीय औषधि मूल्य निर्धारण प्राधिकरण ने 2013 में आदेश लागू किया। '
      'निम्नलिखित में से कौन सा कथन सही है?',
    )!;
    expect(blocks, hasLength(2));
    expect((blocks[0] as StemParagraph).emphasized, isFalse);
    expect(
      (blocks[0] as StemParagraph).text,
      'राष्ट्रीय औषधि मूल्य निर्धारण प्राधिकरण ने 2013 में आदेश लागू किया।',
    );
    expect((blocks[1] as StemParagraph).emphasized, isTrue);
    expect(
      (blocks[1] as StemParagraph).text,
      'निम्नलिखित में से कौन सा कथन सही है?',
    );
  });

  test('repairs prose year split in lead-in followed by statement list', () {
    final blocks = QuestionStemFormatter.format(
      'With reference to the Customs Act,\n'
      '1962. Consider the following statements:\n'
      '1. First statement.\n'
      '2. Second statement.\n'
      'Which is correct?',
    )!;
    expect(
      (blocks[0] as StemParagraph).text,
      'With reference to the Customs Act, 1962. Consider the following statements:',
    );
    expect(_labels(blocks[1]), ['1.', '2.']);
  });

  test('does not merge list starting without colon after lead-in', () {
    final blocks = QuestionStemFormatter.format(
      'Consider the following statements\n'
      '1. First statement.\n'
      '2. Second statement.\n'
      'Which is correct?',
    )!;
    expect(blocks, hasLength(3));
    expect((blocks[0] as StemParagraph).text, 'Consider the following statements');
    expect(_labels(blocks[1]), ['1.', '2.']);
  });
}
