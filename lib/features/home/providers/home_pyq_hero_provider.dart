import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/pyq_constants.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/providers/user_database_provider.dart';

/// First 10 questions from 2025, opened from the Home hero in review.
const homePyqHeroYear = '2025';
const homePyqHeroQuestionCount = 10;
const homePyqHeroTopic = 'pyq_mini:10';

class HomePyqHeroOpenedEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final homePyqHeroOpenedEpochProvider =
    NotifierProvider<HomePyqHeroOpenedEpoch, int>(HomePyqHeroOpenedEpoch.new);

/// True after the user has opened the Home PYQ explanations.
final homePyqHeroDoneProvider = FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(homePyqHeroOpenedEpochProvider);
  final prefs = await ref.watch(prefsServiceProvider.future);
  return prefs.homePyqHeroExplanationsOpened;
});

/// Record that the Home PYQ explanations were opened.
Future<void> markHomePyqHeroOpened(WidgetRef ref) async {
  final prefs = await ref.read(prefsServiceProvider.future);
  if (prefs.homePyqHeroExplanationsOpened) return;
  prefs.homePyqHeroExplanationsOpened = true;
  ref.read(homePyqHeroOpenedEpochProvider.notifier).bump();
}

final homePyqHeroPackUuidsProvider = FutureProvider.autoDispose<List<String>>((
  ref,
) async {
  final db = ref.watch(userDatabaseProvider);
  final questions = await db.questionsDao.getBySubjectPaperOrder(
    PyqConstants.subjectSlugForYear(homePyqHeroYear),
  );
  if (questions.isEmpty) return const [];
  final end = homePyqHeroQuestionCount > questions.length
      ? questions.length
      : homePyqHeroQuestionCount;
  return questions.take(end).map((q) => q.uuid).toList();
});
