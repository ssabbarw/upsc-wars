import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../mini_games/shared/revision_games_theme.dart';

/// Two phone mockups showing the same question in English and Hindi.
///
/// Shown on the tablet language gate. Bilingual by design, so no ARB strings.
class OnboardingLanguageShowcase extends StatelessWidget {
  const OnboardingLanguageShowcase({super.key});

  /// Phone frame width / height.
  static const double _aspect = 0.49;
  static const double _gap = 28;
  static const double _labelH = 44;
  static const double _maxPhoneH = 620;
  static const double _minPhoneH = 200;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final byHeight = constraints.maxHeight - _labelH;
        final byWidth = (constraints.maxWidth - _gap) / 2 / _aspect;
        final phoneH = math.min(math.min(byHeight, byWidth), _maxPhoneH);
        if (phoneH < _minPhoneH) return const SizedBox.shrink();
        final phoneW = phoneH * _aspect;

        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LabeledPhone(
                    width: phoneW,
                    height: phoneH,
                    label: 'English',
                    code: 'EN',
                    content: _MockQuestion.english,
                  ),
                  const SizedBox(width: _gap),
                  _LabeledPhone(
                    width: phoneW,
                    height: phoneH,
                    label: 'हिन्दी',
                    code: 'HI',
                    content: _MockQuestion.hindi,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LabeledPhone extends StatelessWidget {
  const _LabeledPhone({
    required this.width,
    required this.height,
    required this.label,
    required this.code,
    required this.content,
  });

  final double width;
  final double height;
  final String label;
  final String code;
  final _MockQuestion content;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PhoneFrame(
          width: width,
          height: height,
          child: _MockQuestionScreen(q: content),
        ),
        SizedBox(
          height: OnboardingLanguageShowcase._labelH,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: RgColors.card,
                borderRadius: BorderRadius.circular(RgRadius.pill),
                border: Border.all(color: RgColors.border12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    code,
                    style: RgText.mono(size: 10, color: RgColors.tealDeep),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: RgText.body(size: 13, weight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dark bezel with a rounded screen. [child] is laid out at a fixed 300dp
/// design width and scaled to fit, so the mock UI looks identical at any size.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({
    required this.width,
    required this.height,
    required this.child,
  });

  static const double _designW = 300;

  final double width;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bezel = width * 0.035;
    final innerW = width - bezel * 2;
    final innerH = height - bezel * 2;
    final outerRadius = width * 0.15;
    final innerRadius = outerRadius - bezel;

    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(bezel),
      decoration: BoxDecoration(
        color: RgColors.ink,
        borderRadius: BorderRadius.circular(outerRadius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E000000),
            blurRadius: 28,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(innerRadius),
        child: ColoredBox(
          color: RgColors.pageBg,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: _designW,
              height: _designW * innerH / innerW,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _MockQuestion {
  const _MockQuestion({
    required this.eyebrow,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanationLabel,
    required this.explanation,
    required this.cta,
  });

  final String eyebrow;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanationLabel;
  final String explanation;
  final String cta;

  static const english = _MockQuestion(
    eyebrow: 'POLITY  ·  Q 3 OF 10',
    question:
        'Which Article of the Constitution of India abolishes '
        '"Untouchability" and forbids its practice in any form?',
    options: ['Article 14', 'Article 15', 'Article 17', 'Article 23'],
    correctIndex: 2,
    explanationLabel: 'EXPLANATION',
    explanation:
        'Article 17 abolishes untouchability. Enforcing any disability '
        'arising out of it is an offence punishable by law.',
    cta: 'Next',
  );

  static const hindi = _MockQuestion(
    eyebrow: 'राजव्यवस्था  ·  प्रश्न 3 / 10',
    question:
        'भारत के संविधान का कौन-सा अनुच्छेद "अस्पृश्यता" का अंत करता है '
        'और किसी भी रूप में इसके आचरण का निषेध करता है?',
    options: ['अनुच्छेद 14', 'अनुच्छेद 15', 'अनुच्छेद 17', 'अनुच्छेद 23'],
    correctIndex: 2,
    explanationLabel: 'व्याख्या',
    explanation:
        'अनुच्छेद 17 अस्पृश्यता का अंत करता है। इससे उपजी किसी भी '
        'निर्योग्यता को लागू करना कानून के तहत दंडनीय अपराध है।',
    cta: 'अगला',
  );
}

class _MockQuestionScreen extends StatelessWidget {
  const _MockQuestionScreen({required this.q});

  final _MockQuestion q;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StatusBar(),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.close_rounded, size: 18, color: RgColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  q.eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RgText.mono(
                    size: 9.5,
                    letterSpacingEm: 0.08,
                    color: RgColors.tealDeep,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: RgColors.card,
                  borderRadius: BorderRadius.circular(RgRadius.pill),
                  border: Border.all(color: RgColors.border),
                ),
                child: Text('00:42', style: RgText.mono(size: 9)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: const LinearProgressIndicator(
              value: 0.3,
              minHeight: 4,
              backgroundColor: RgColors.border,
              color: RgColors.tealDeep,
            ),
          ),
          const SizedBox(height: 18),
          // Hindi glyph metrics vary by device font; clip rather than overflow.
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      q.question,
                      style: RgText.display(
                        size: 16,
                        weight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < q.options.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _MockOption(
                        letter: String.fromCharCode(65 + i),
                        text: q.options[i],
                        correct: i == q.correctIndex,
                      ),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: RgColors.card,
                        borderRadius: BorderRadius.circular(RgRadius.md),
                        border: Border.all(color: RgColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            q.explanationLabel,
                            style: RgText.monoLbl(color: RgColors.tealDeep),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            q.explanation,
                            style: RgText.body(
                              size: 11.5,
                              height: 1.4,
                              color: RgColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: RgColors.tealDeep,
              borderRadius: BorderRadius.circular(RgRadius.md),
            ),
            child: Text(
              q.cta,
              style: RgText.body(
                size: 14,
                weight: FontWeight.w700,
                color: RgColors.onDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 22,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '9:41',
              style: RgText.body(size: 11, weight: FontWeight.w700),
            ),
          ),
          Container(
            width: 74,
            height: 22,
            decoration: BoxDecoration(
              color: RgColors.ink,
              borderRadius: BorderRadius.circular(RgRadius.pill),
            ),
          ),
          const Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.signal_cellular_alt_rounded,
                  size: 12,
                  color: RgColors.ink,
                ),
                SizedBox(width: 3),
                Icon(Icons.wifi_rounded, size: 12, color: RgColors.ink),
                SizedBox(width: 3),
                Icon(Icons.battery_full_rounded, size: 12, color: RgColors.ink),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MockOption extends StatelessWidget {
  const _MockOption({
    required this.letter,
    required this.text,
    required this.correct,
  });

  final String letter;
  final String text;
  final bool correct;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: correct ? RgColors.correctBg : RgColors.card,
        borderRadius: BorderRadius.circular(RgRadius.sm),
        border: Border.all(
          color: correct ? RgColors.tealDeep : RgColors.border12,
          width: correct ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: correct ? RgColors.tealDeep : RgColors.neutralFill,
              shape: BoxShape.circle,
            ),
            child: Text(
              letter,
              style: RgText.mono(
                size: 10,
                color: correct ? RgColors.onDark : RgColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: RgText.body(
                size: 13,
                weight: correct ? FontWeight.w700 : FontWeight.w500,
                color: correct ? RgColors.tealDeep : RgColors.ink,
              ),
            ),
          ),
          if (correct)
            const Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: RgColors.tealDeep,
            ),
        ],
      ),
    );
  }
}
