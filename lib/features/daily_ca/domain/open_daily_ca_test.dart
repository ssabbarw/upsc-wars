import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/constants/question_source_constants.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/test_config_bottom_sheet.dart';
import '../data/daily_ca_firestore.dart';
import '../data/daily_ca_load_error.dart';
import '../data/daily_ca_repository.dart';
import '../providers/daily_ca_providers.dart';
import '../../../l10n/l10n.dart';

/// Loads one day's current-affairs MCQs and opens the test config sheet.
///
/// [isRevise] keeps the session off the first-score rank and labels analytics
/// as a reattempt. The mode sheet is the same as the first attempt.
Future<void> openDailyCaTest({
  required BuildContext context,
  required WidgetRef ref,
  required String isoDate,
  required bool isRevise,
  VoidCallback? onFinished,
}) async {
  final firestorePath = DailyCaFirestore.pathForDate(isoDate);
  try {
    final repo = ref.read(dailyCaRepositoryProvider);
    final uuids = await repo.ensureCachedForDate(isoDate);
    if (!context.mounted) return;
    if (uuids.isEmpty) {
      throw DailyCaNotAvailableException(isoDate, firestorePath: firestorePath);
    }

    final analyticsKey = isRevise
        ? QuestionSourceConstants.analyticsDailyCurrentAffairsRevise
        : QuestionSourceConstants.analyticsDailyCurrentAffairs;

    final newsDay = DateFormat(
      'd MMM',
      Localizations.localeOf(context).toString(),
    ).format(DateTime.parse(isoDate));
    final label = context.l10n.dcaBasedOnNews(newsDay);

    await showTestConfigBottomSheet(
      context: context,
      args: TestConfigSheetArgs(
        subject: QuestionSourceConstants.dailyCaSessionSubject,
        topic: isoDate,
        subjectDisplayName: 'Daily Current Affairs',
        topicDisplayName: label,
        availableQuestionCount: uuids.length,
        topicCountWhenSubjectOnly: 1,
        lockedQuestionCount: uuids.length,
        specificQuestionUuids: uuids,
        startButtonLabel: context.l10n.testStartTest,
        analyticsFeatureKey: analyticsKey,
        onSessionCreated: (sessionId) async {
          unawaited(
            Analytics.track(
              ref,
              DailyCaAttemptedEvent(
                dateId: isoDate,
                mode: isRevise ? 'revise' : 'first',
              ),
            ),
          );
          await context.push('/test/$sessionId');
          if (!context.mounted) return;
          ref.invalidate(dailyCaDayCompletedProvider(isoDate));
          onFinished?.call();
        },
      ),
    );
  } catch (e, st) {
    final message = dailyCaLoadErrorMessage(e);
    developer.log(
      'Daily CA load failed for $isoDate ($firestorePath): $message',
      name: 'openDailyCaTest',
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
}
