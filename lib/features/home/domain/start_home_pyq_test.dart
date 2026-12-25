import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/pyq_constants.dart';
import '../../../core/domain/entities/session_config.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../history/screens/question_list_review_screen.dart';
import '../providers/home_pyq_hero_provider.dart';

/// Opens the first 10 questions from 2025 in review, with solutions visible.
Future<void> startHomePyqTest({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  String? sessionId;
  try {
    final uuids = await ref.read(homePyqHeroPackUuidsProvider.future);
    if (uuids.isEmpty) {
      throw StateError('No 2025 PYQ questions for the Home review');
    }
    final create = await ref.read(createSessionUseCaseProvider.future);
    final load = await ref.read(loadSessionUseCaseProvider.future);
    final repo = await ref.read(testEngineRepositoryProvider.future);
    final lang = await ref.read(appLanguageProvider.future);
    sessionId = await create.execute(
      SessionConfig(
        subject: PyqConstants.subjectSlugForYear(homePyqHeroYear),
        topic: homePyqHeroTopic,
        mode: 'learning',
        questionCount: uuids.length,
        isTimed: false,
        language: lang,
        specificQuestionUuids: uuids,
        analyticsFeatureKey: 'pyq_home_hero',
      ),
    );
    final active = await load.execute(sessionId);
    await repo.discardSession(sessionId);
    sessionId = null;
    if (!context.mounted) return;
    await markHomePyqHeroOpened(ref);
    if (!context.mounted) return;
    await context.push(
      '/question-review',
      extra: QuestionListReviewArgs(
        questions: active.questions,
        title: context.l10n.homePyqHeroReviewTitle,
        progressRight: context.l10n.homePyqHeroReviewProgress,
        solutionsOnly: true,
      ),
    );
    ref.invalidate(homePyqHeroDoneProvider);
  } catch (_) {
    if (sessionId != null) {
      try {
        final repo = await ref.read(testEngineRepositoryProvider.future);
        await repo.discardSession(sessionId);
      } catch (_) {}
    }
    if (!context.mounted) return;
    AppToast.showText(context, context.l10n.tcWentWrong);
  }
}
