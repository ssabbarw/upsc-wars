import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/subject_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/subject_icon.dart';
import '../domain/practice_scope.dart';
import '../providers/practice_catalog_provider.dart';
import '../providers/practice_subject_insights_provider.dart';
import '../widgets/practice_test_list_body.dart';

/// Subject practice home: season snapshot, then that subject's tests.
class PracticeSubjectScreen extends ConsumerWidget {
  const PracticeSubjectScreen({super.key, required this.subject});

  final String subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(practiceCatalogProvider);
    final insights = ref.watch(practiceSubjectInsightsProvider(subject));
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subjectDef = SubjectConstants.bySlug(subject);
    final title = subjectDef?.displayName ?? subject;
    final accent = subjectDef?.accentColor ?? AppColors.primary;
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
              child: SubjectIcon(
                subjectSlug: subject,
                color: iconColor,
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
          final scope = PracticeScope.subject(subject);
          return PracticeTestListBody(
            subject: subject,
            title: title,
            tests: data.testsFor(scope),
            progress: data.progressFor(scope),
            insights: insights,
            accent: accent,
            insightsPath: '/subject/${Uri.encodeComponent(subject)}/insights',
          );
        },
      ),
    );
  }
}
