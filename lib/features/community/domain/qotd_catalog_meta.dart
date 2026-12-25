import '../../../core/constants/question_source_constants.dart';
import '../../../core/presentation/session_subject_label.dart';
import '../../../core/presentation/topic_label.dart';

final _pyqYearSlug = RegExp(r'^upsc_pyq_(\d{4})$');

const _placeholderCatalogLabels = {'default', 'unknown', 'pyq', 'null', 'none'};

/// True when [raw] is a real catalog label, not a pipeline placeholder.
bool qotdCatalogLabelIsUseful(String raw) {
  final t = raw.trim().toLowerCase();
  if (t.isEmpty) return false;
  return !_placeholderCatalogLabels.contains(t);
}

bool _isPyqQuestion({required String subject, required String sourceKind}) {
  if (sourceKind == QuestionSourceConstants.kindPyq) return true;
  return _pyqYearSlug.hasMatch(subject.trim());
}

int? _pyqYear({required String subject, int? sourceYear}) {
  if (sourceYear != null && sourceYear > 0) return sourceYear;
  final match = _pyqYearSlug.firstMatch(subject.trim());
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}

String _gsSubjectLabel(String gsSubject) {
  return displayNameForSessionSubject(
    QuestionSourceConstants.normalizeGsSubject(gsSubject),
  );
}

/// Human-readable Subject / Topic line for a QOTD card.
///
/// PYQ rows store the year pack in [subject] (`upsc_pyq_2025`) and often a
/// placeholder in [topic] / [gsSubject] (`default`). Prefer the real GS
/// subject when it is known.
String qotdCatalogMetaLine({
  required String subject,
  required String topic,
  required String gsSubject,
  required String sourceKind,
  int? sourceYear,
  required String language,
}) {
  final isPyq = _isPyqQuestion(subject: subject, sourceKind: sourceKind);
  final gsUseful = qotdCatalogLabelIsUseful(gsSubject);
  final year = _pyqYear(subject: subject, sourceYear: sourceYear);

  final subjectLabel = isPyq && gsUseful
      ? _gsSubjectLabel(gsSubject)
      : displayNameForSessionSubject(subject);

  String? secondary;
  final topicTrim = topic.trim();
  final topicUseful =
      qotdCatalogLabelIsUseful(topicTrim) &&
      topicTrim.toLowerCase() != subjectLabel.toLowerCase() &&
      topicTrim.toLowerCase() != gsSubject.trim().toLowerCase() &&
      topicTrim.toLowerCase() != subject.trim().toLowerCase();

  if (topicUseful) {
    secondary = 'Topic · ${localizedTopicName(topicTrim, language: language)}';
  } else if (isPyq && gsUseful) {
    secondary = year != null ? 'Prelims PYQ · $year' : 'Prelims PYQ';
  }

  if (secondary == null || secondary.isEmpty) {
    return 'Subject · $subjectLabel';
  }
  return 'Subject · $subjectLabel   $secondary';
}
