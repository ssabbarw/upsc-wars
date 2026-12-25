import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/subject_constants.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/subject_icon.dart';
import '../../../shared/widgets/topic_icon.dart';
import '../domain/practice_scope.dart';
import '../domain/practice_subject_insights.dart';
import '../domain/practice_topic_visual.dart';
import 'practice_snapshot_card.dart';
import 'practice_test_card.dart';
import 'practice_test_tile.dart';

/// Index of the test to start next: a resume first, else the first unfinished.
int practiceNextTestIndex(List<PracticeTest> tests) {
  final resume = tests.indexWhere(
    (t) => !t.isDone && t.inProgressSessionId != null,
  );
  if (resume >= 0) return resume;
  return tests.indexWhere((t) => !t.isDone);
}

/// Snapshot + numbered tests. Landscape tablets split into a left rail and a
/// scrolling test grid; phones and portrait tablets scroll the snapshot with
/// the test-card grid.
class PracticeTestListBody extends ConsumerWidget {
  const PracticeTestListBody({
    super.key,
    required this.subject,
    required this.title,
    required this.tests,
    required this.progress,
    required this.insights,
    required this.accent,
    required this.insightsPath,
    this.topic,
  });

  final String subject;
  final String? topic;
  final String title;
  final List<PracticeTest> tests;
  final PracticeScopeProgress progress;
  final AsyncValue<PracticeSubjectInsights> insights;
  final Color accent;
  final String insightsPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final child = landscape
        ? _LandscapeTestList(
            subject: subject,
            topic: topic,
            title: title,
            tests: tests,
            progress: progress,
            insights: insights,
            accent: accent,
            insightsPath: insightsPath,
          )
        : _PortraitTestList(
            subject: subject,
            topic: topic,
            title: title,
            tests: tests,
            progress: progress,
            insights: insights,
            accent: accent,
            insightsPath: insightsPath,
          );
    return SafeArea(top: false, child: child);
  }
}

class _PortraitTestList extends ConsumerWidget {
  const _PortraitTestList({
    required this.subject,
    required this.topic,
    required this.title,
    required this.tests,
    required this.progress,
    required this.insights,
    required this.accent,
    required this.insightsPath,
  });

  final String subject;
  final String? topic;
  final String title;
  final List<PracticeTest> tests;
  final PracticeScopeProgress progress;
  final AsyncValue<PracticeSubjectInsights> insights;
  final Color accent;
  final String insightsPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final nextIndex = practiceNextTestIndex(tests);
    final hPad = MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet
        ? AppSpacing.xl
        : AppSpacing.lg;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              hPad,
              AppSpacing.sm,
              hPad,
              AppSpacing.md,
            ),
            child: PracticeSnapshotCard(
              progress: progress,
              insights: insights,
              ctaLabel: context.l10n.practiceSnapshotSee,
              onCta: progress.answered == 0
                  ? null
                  : () => context.push(insightsPath),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, AppSpacing.md),
            child: Text(
              context.l10n.practiceTopicStatsNote(title),
              style: AppTextStyles.bodySm().copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              hPad,
              AppSpacing.xs,
              hPad,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Text(
                  context.l10n.practiceTabTests.toUpperCase(),
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                if (progress.testsTotal > 0)
                  Text(
                    context.l10n.practiceTestsProgress(
                      progress.testsDone,
                      progress.testsTotal,
                    ),
                    style: AppTextStyles.labelSm().copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (tests.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, AppSpacing.xxl),
              child: Text(
                context.l10n.practiceNoTests,
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, AppSpacing.xxl),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                mainAxisExtent: 128,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisSpacing: AppSpacing.sm,
              ),
              delegate: SliverChildBuilderDelegate((context, i) {
                final test = tests[i];
                return PracticeTestCard(
                  test: test,
                  highlighted: i == nextIndex,
                  borderColor: borderColor,
                  accent: accent,
                  onOpen: () => openPracticeTest(
                    context,
                    ref,
                    subject: subject,
                    topic: topic,
                    title: title,
                    test: test,
                  ),
                );
              }, childCount: tests.length),
            ),
          ),
      ],
    );
  }
}

class _LandscapeTestList extends ConsumerWidget {
  const _LandscapeTestList({
    required this.subject,
    required this.topic,
    required this.title,
    required this.tests,
    required this.progress,
    required this.insights,
    required this.accent,
    required this.insightsPath,
  });

  final String subject;
  final String? topic;
  final String title;
  final List<PracticeTest> tests;
  final PracticeScopeProgress progress;
  final AsyncValue<PracticeSubjectInsights> insights;
  final Color accent;
  final String insightsPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final nextIndex = practiceNextTestIndex(tests);
    final next = nextIndex >= 0 ? tests[nextIndex] : null;
    final railWidth = MediaQuery.sizeOf(context).width >= 1100 ? 380.0 : 340.0;
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      accent,
      isDark ? 0.10 : 0.05,
    )!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: railWidth,
          child: ColoredBox(
            color: railFill,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    children: [
                      _RailScopeMark(
                        subject: subject,
                        topic: topic,
                        title: title,
                        accent: accent,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      PracticeSnapshotCard(
                        progress: progress,
                        insights: insights,
                        stackedHeader: true,
                        ctaLabel: context.l10n.practiceSnapshotSee,
                        onCta: progress.answered == 0
                            ? null
                            : () => context.push(insightsPath),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        context.l10n.practiceTopicStatsNote(title),
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  child: _NextTestPanel(
                    next: next,
                    accent: accent,
                    borderColor: borderColor,
                    onOpen: next == null
                        ? null
                        : () => openPracticeTest(
                            context,
                            ref,
                            subject: subject,
                            topic: topic,
                            title: title,
                            test: next,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        VerticalDivider(width: 1, thickness: 0.5, color: borderColor),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.md,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Text(
                      context.l10n.practiceTabTests.toUpperCase(),
                      style: AppTextStyles.caption().copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    if (progress.testsTotal > 0)
                      Text(
                        context.l10n.practiceTestsProgress(
                          progress.testsDone,
                          progress.testsTotal,
                        ),
                        style: AppTextStyles.labelSm().copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: tests.isEmpty
                    ? Center(
                        child: Text(
                          context.l10n.practiceNoTests,
                          style: AppTextStyles.bodySm().copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : GridView.builder(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.xl,
                          0,
                          AppSpacing.xl,
                          AppSpacing.xxl,
                        ),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 236,
                              mainAxisExtent: 136,
                              crossAxisSpacing: AppSpacing.md,
                              mainAxisSpacing: AppSpacing.md,
                            ),
                        itemCount: tests.length,
                        itemBuilder: (context, i) {
                          final test = tests[i];
                          return PracticeTestCard(
                            test: test,
                            highlighted: i == nextIndex,
                            borderColor: borderColor,
                            accent: accent,
                            onOpen: () => openPracticeTest(
                              context,
                              ref,
                              subject: subject,
                              topic: topic,
                              title: title,
                              test: test,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RailScopeMark extends StatelessWidget {
  const _RailScopeMark({
    required this.subject,
    required this.topic,
    required this.title,
    required this.accent,
  });

  final String subject;
  final String? topic;
  final String title;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? Color.lerp(accent, AppColors.onPrimary, 0.35)!
        : accent;
    final topicKey = topic;
    final fallback = topicKey == null
        ? (SubjectConstants.bySlug(subject)?.materialIcon ??
              Icons.school_outlined)
        : practiceTopicVisual(topicKey, isDark: isDark).icon;

    return Column(
      children: [
        Container(
          height: 168,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: isDark ? 0.24 : 0.14),
                accent.withValues(alpha: isDark ? 0.10 : 0.04),
              ],
            ),
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          alignment: Alignment.center,
          child: topicKey == null
              ? SubjectIcon(
                  subjectSlug: subject,
                  color: iconColor,
                  fallbackIcon: fallback,
                  size: 120,
                )
              : TopicIcon(
                  topicKey: topicKey,
                  color: iconColor,
                  fallbackIcon: fallback,
                  size: 120,
                ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _NextTestPanel extends StatelessWidget {
  const _NextTestPanel({
    required this.next,
    required this.accent,
    required this.borderColor,
    required this.onOpen,
  });

  final PracticeTest? next;
  final Color accent;
  final Color borderColor;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final test = next;
    final done = test == null;
    final resume = test != null && test.inProgressSessionId != null;
    final label = done
        ? context.l10n.homeTopicAllDone
        : resume
        ? context.l10n.homeTopicResume(test.number)
        : context.l10n.homeTopicNextTest(test.number);

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: done ? borderColor : accent,
              width: done ? 0.5 : 1.2,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: done
                      ? (isDark ? AppColors.correctBgDark : AppColors.correctBg)
                      : accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  done
                      ? Icons.check_rounded
                      : resume
                      ? Icons.play_arrow_rounded
                      : Icons.arrow_forward_rounded,
                  color: done
                      ? (isDark ? AppColors.correctTextDark : AppColors.correct)
                      : accent,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTextStyles.label().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (test != null)
                      Text(
                        context.l10n.practiceQuestionCount(test.questionCount),
                        style: AppTextStyles.caption().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (!done)
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
