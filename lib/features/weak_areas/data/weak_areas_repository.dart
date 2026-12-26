import 'package:upsc_wars/core/database/user_db.dart';
import 'package:upsc_wars/core/domain/entities/trap_pattern_group.dart';
import 'package:upsc_wars/core/domain/entities/weak_concept_group.dart';
import 'package:upsc_wars/core/parsers/question_display_text_parser.dart';

const _negativeFramingTrapType = 'negative-framing';

/// One incorrectly answered question, used to group weak topics and traps.
class WrongQuestionRef {
  const WrongQuestionRef({
    required this.questionUuid,
    required this.subject,
    required this.topic,
    required this.subTopic,
    required this.questionStem,
    required this.wrongCount,
    this.trapType,
    this.negativeFraming = false,
  });

  final String questionUuid;
  final String subject;
  final String topic;
  final String subTopic;
  final String questionStem;
  final int wrongCount;
  final String? trapType;
  final bool negativeFraming;
}

/// Weak-area and Danger Zone groupings from incorrect MCQ attempts.
class WeakAreasRepository {
  const WeakAreasRepository({required UserDatabase userDb}) : _userDb = userDb;

  final UserDatabase _userDb;

  Future<List<WrongQuestionRef>> getWrongQuestions() async {
    final rows = await _userDb
        .customSelect(
          '''
          SELECT
            a.question_uuid AS quid,
            COUNT(*) AS wrongs,
            q.subject AS subject,
            q.topic AS topic,
            q.sub_topic AS sub_topic,
            q.en_display_text AS stem,
            q.trap_type AS trap_type,
            q.negative_framing AS negative_framing
          FROM attempts a
          INNER JOIN questions q ON q.uuid = a.question_uuid
          WHERE a.status = 'wrong'
            AND a.attempted_at IS NOT NULL
          GROUP BY a.question_uuid
          ''',
          readsFrom: {_userDb.sessionQuestions, _userDb.questions},
        )
        .get();

    return [
      for (final row in rows)
        WrongQuestionRef(
          questionUuid: row.read<String>('quid'),
          subject: row.read<String>('subject'),
          topic: row.read<String>('topic'),
          subTopic: row.read<String>('sub_topic'),
          questionStem: QuestionDisplayTextParser.parse(
            row.read<String?>('stem') ?? '',
          ).stem,
          wrongCount: row.read<int>('wrongs'),
          trapType: row.read<String?>('trap_type'),
          negativeFraming: (row.read<int?>('negative_framing') ?? 0) != 0,
        ),
    ];
  }

  Future<List<WeakSubTopicGroup>> getWeakSubTopicGroups() async {
    final rows = await getWrongQuestions();
    final map =
        <
          String,
          ({String subject, String subTopic, int failures, List<String> uuids})
        >{};
    for (final r in rows) {
      final key = '${r.subject}|${r.subTopic}';
      final existing = map[key];
      if (existing == null) {
        map[key] = (
          subject: r.subject,
          subTopic: r.subTopic,
          failures: r.wrongCount,
          uuids: [r.questionUuid],
        );
      } else {
        map[key] = (
          subject: existing.subject,
          subTopic: existing.subTopic,
          failures: existing.failures + r.wrongCount,
          uuids: [...existing.uuids, r.questionUuid],
        );
      }
    }
    final groups =
        map.entries
            .map(
              (e) => WeakSubTopicGroup(
                subject: e.value.subject,
                subTopic: e.value.subTopic,
                failureCount: e.value.failures,
                questionUuids: e.value.uuids,
              ),
            )
            .toList()
          ..sort((a, b) {
            final bySubject = a.subject.toLowerCase().compareTo(
              b.subject.toLowerCase(),
            );
            if (bySubject != 0) return bySubject;
            return b.failureCount.compareTo(a.failureCount);
          });
    return groups;
  }

  Future<List<TrapPatternGroup>> getWeakTrapGroups() async {
    final rows = await getWrongQuestions();
    final map = <String, List<String>>{};
    for (final r in rows) {
      final trap = r.trapType;
      if (trap != null) {
        map.putIfAbsent(trap, () => []).add(r.questionUuid);
      }
      if (r.negativeFraming) {
        map.putIfAbsent(_negativeFramingTrapType, () => []).add(r.questionUuid);
      }
    }
    return map.entries
        .map(
          (e) => TrapPatternGroup(
            trapType: e.key,
            questionCount: e.value.length,
            questionUuids: e.value,
          ),
        )
        .toList()
      ..sort((a, b) => b.questionCount.compareTo(a.questionCount));
  }
}
