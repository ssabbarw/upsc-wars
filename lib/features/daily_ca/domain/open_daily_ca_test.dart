import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/constants/question_source_constants.dart';
import '../../../core/domain/entities/session_config.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/theme/app_text_styles.dart';
import '../data/daily_ca_firestore.dart';
import '../data/daily_ca_load_error.dart';
import '../data/daily_ca_repository.dart';
import '../domain/daily_ca_schedule.dart';
import '../providers/daily_ca_providers.dart';

/// Opens one day's paper straight at question 1 in untimed learning mode.
///
/// The count is fixed by the paper, so there is nothing to choose. [isRevise]
/// keeps the session off the first-score rank and labels analytics as a
/// reattempt.
Future<void> startDailyCaTest({
  required BuildContext context,
  required WidgetRef ref,
  required String isoDate,
  required bool isRevise,
  required String source,
  VoidCallback? onFinished,
}) async {
  String firestorePath = isoDate;
  try {
    if (DailyCaSchedule.isWeeklyPaperId(isoDate)) {
      final monday = DailyCaSchedule.mondayFromWeeklyPaperId(isoDate);
      final mondayIso = monday == null
          ? isoDate
          : DailyCaSchedule.formatIsoDate(monday);
      firestorePath = '${DailyCaFirestore.weeklyCollection}/$mondayIso';
    } else {
      firestorePath = DailyCaFirestore.pathForDate(isoDate);
    }
    final repo = ref.read(dailyCaRepositoryProvider);
    final uuids = await repo.ensureCachedForDate(isoDate);
    if (uuids.isEmpty) {
      throw DailyCaNotAvailableException(isoDate, firestorePath: firestorePath);
    }
    final uc = await ref.read(createSessionUseCaseProvider.future);
    final lang = await ref.read(appLanguageProvider.future);
    final sessionId = await uc.execute(
      SessionConfig(
        subject: QuestionSourceConstants.dailyCaSessionSubject,
        topic: isoDate,
        mode: 'learning',
        questionCount: uuids.length,
        isTimed: false,
        language: lang,
        specificQuestionUuids: uuids,
        analyticsFeatureKey: isRevise
            ? QuestionSourceConstants.analyticsDailyCurrentAffairsRevise
            : QuestionSourceConstants.analyticsDailyCurrentAffairs,
      ),
    );
    unawaited(
      Analytics.track(
        ref,
        DailyCaAttemptedEvent(
          dateId: isoDate,
          mode: isRevise ? 'revise' : 'first',
          source: source,
        ),
      ),
    );
    if (!context.mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    await context.push('/test/$sessionId');
    container.invalidate(dailyCaDayCompletedProvider(isoDate));
    container.invalidate(dailyCaLatestAttemptProvider);
    container.read(dailyCaCompletionEpochProvider.notifier).bump();
    if (!context.mounted) return;
    onFinished?.call();
  } catch (e, st) {
    if (!context.mounted) return;
    _reportLoadFailure(context, isoDate, firestorePath, e, st);
  }
}

void _reportLoadFailure(
  BuildContext context,
  String isoDate,
  String firestorePath,
  Object e,
  StackTrace st,
) {
  final message = dailyCaLoadErrorMessage(e);
  developer.log(
    'Daily CA load failed for $isoDate ($firestorePath): $message',
    name: 'startDailyCaTest',
    stackTrace: st,
  );

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        dailyCaUserFacingErrorMessage(e),
        style: AppTextStyles.bodySm(),
      ),
    ),
  );
}
