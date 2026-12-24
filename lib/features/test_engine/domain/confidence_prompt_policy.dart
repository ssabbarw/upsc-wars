import 'package:upsc_wars/core/constants/question_source_constants.dart';
import 'package:upsc_wars/core/domain/entities/test_question.dart';
import 'package:upsc_wars/core/domain/entities/active_session.dart';
import 'package:upsc_wars/core/providers/prefs_provider.dart';

/// When to show the confidence sheet so we do not ask on every easy question forever.
abstract final class ConfidencePromptPolicy {
  static const int earlyLearnerMaxScoredAttempts = 125;

  static const _hardTypes = {
    'multi-statement-correct',
    'multi-statement-incorrect',
    'assertion-reason',
    'match-the-column',
    'two-statement-relationship',
    'quantitative-pairing',
  };

  static bool shouldPrompt({
    required PrefsService prefs,
    required TestQuestion question,
    required ActiveSession session,
    required int lifetimeScoredAttempts,
    required Set<String> weakTopicKeys,
  }) {
    // Current-affairs questions carry no static-bank subject/topic for
    // danger-zone analysis, so confidence data has no use there.
    if (question.sourceKind == QuestionSourceConstants.kindCurrentAffairs ||
        session.subject == QuestionSourceConstants.dailyCaSessionSubject ||
        session.topic == QuestionSourceConstants.subjectCaSessionTopic ||
        session.analyticsFeatureKey ==
            QuestionSourceConstants.analyticsDailyCurrentAffairs ||
        session.analyticsFeatureKey ==
            QuestionSourceConstants.analyticsDailyCurrentAffairsRevise) {
      return false;
    }

    if (!prefs.confidenceTrackingEnabled) return false;

    if (lifetimeScoredAttempts < earlyLearnerMaxScoredAttempts) return true;

    final subj = session.subject.toLowerCase();
    if (subj.contains('pyq')) return true;

    if (session.subject == 'revision' || session.subject == 'revision_quick') {
      return true;
    }

    final trapHeavy =
        (question.trapType != null && question.trapType!.trim().isNotEmpty) ||
        question.negativeFraming;
    if (trapHeavy) return true;

    final qt = question.questionType?.toLowerCase() ?? '';
    if (_hardTypes.contains(qt)) return true;

    final key = '${question.subject}||${question.topic}';
    if (weakTopicKeys.contains(key)) return true;

    return false;
  }
}
