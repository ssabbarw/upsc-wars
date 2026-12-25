import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/topic_icon.dart';
import '../domain/practice_scope.dart';
import '../domain/practice_topic_visual.dart';
import '../providers/practice_catalog_provider.dart';
import '../providers/practice_subject_insights_provider.dart';
import '../widgets/practice_test_list_body.dart';

/// Topic practice home: season snapshot, then that topic's tests.
class PracticeTopicScreen extends ConsumerWidget {
  const PracticeTopicScreen({
    super.key,
    required this.subject,
    required this.topic,
  });

  final String subject;
  final String topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(practiceCatalogProvider);
    final insights = ref.watch(
      practiceTopicInsightsProvider((subject: subject, topic: topic)),
    );
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = catalog.asData?.value.topicDisplayNames[topic] ?? topic;
    final visual = practiceTopicVisual(topic, isDark: isDark);
    final accent = visual.accent;
    final iconColor = isDark
        ? Color.lerp(accent, AppColors.onPrimary, 0.35)!
        : accent;

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              alignment: Alignment.center,
              child: TopicIcon(
                topicKey: topic,
                color: iconColor,
                fallbackIcon: visual.icon,
                size: 26,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
      ),
      body: catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(practiceStructureProvider),
            child: Text(context.l10n.commonRetry),
          ),
        ),
        data: (data) {
          final scope = PracticeScope.topic(subject, topic);
          final resolvedTitle = data.topicDisplayNames[topic] ?? topic;
          return PracticeTestListBody(
            subject: subject,
            topic: topic,
            title: resolvedTitle,
            tests: data.testsFor(scope),
            progress: data.progressFor(scope),
            insights: insights,
            accent: accent,
            insightsPath:
                '/subject/${Uri.encodeComponent(subject)}/topic/${Uri.encodeComponent(topic)}/insights',
          );
        },
      ),
    );
  }
}
