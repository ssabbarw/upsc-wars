import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/subject_constants.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/trap_descriptions_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../weak_areas/widgets/trap_info_button.dart';
import '../../weak_areas/widgets/trap_pattern_visual.dart';
import '../domain/subject_trap_stat.dart';
import '../open_insight_practice.dart';
import '../providers/practice_catalog_provider.dart';
import '../providers/practice_subject_insights_provider.dart';

/// Content traps behind Sure mistakes.
class PracticeConfidenceTrapsScreen extends ConsumerWidget {
  const PracticeConfidenceTrapsScreen({super.key, this.subject, this.topic});

  /// Null rolls traps up across every subject.
  final String? subject;
  final String? topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final catalog = ref.watch(practiceCatalogProvider);
    final allSubjects = subject == null;
    final displayName = allSubjects
        ? context.l10n.statsAllSubjects
        : topic == null
        ? (SubjectConstants.bySlug(subject!)?.displayName ?? subject!)
        : (catalog.asData?.value.topicDisplayNames[topic] ?? topic!);
    final insights = allSubjects
        ? ref.watch(practiceAllSubjectsInsightsProvider)
        : topic == null
        ? ref.watch(practiceSubjectInsightsProvider(subject!))
        : ref.watch(
            practiceTopicInsightsProvider((subject: subject!, topic: topic!)),
          );

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(context.l10n.practiceTrapsScreenTitle),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _showInfo(context),
          ),
        ],
      ),
      body: insights.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () {
              if (subject == null) {
                ref.invalidate(practiceAllSubjectsInsightsProvider);
              } else if (topic == null) {
                ref.invalidate(practiceSubjectInsightsProvider(subject!));
              } else {
                ref.invalidate(
                  practiceTopicInsightsProvider((
                    subject: subject!,
                    topic: topic!,
                  )),
                );
              }
            },
            child: Text(context.l10n.commonRetry),
          ),
        ),
        data: (value) {
          final patterns = value.sureTraps;
          final size = MediaQuery.sizeOf(context);
          final landscape =
              AppBreakpoints.isLandscapeTablet(size) &&
              size.width >= AppBreakpoints.largeTablet;
          final portraitTablet = AppBreakpoints.isPortraitTablet(size);
          if (landscape) {
            return _LandscapeTrapsBody(
              subject: subject,
              topic: topic,
              displayName: displayName,
              patterns: patterns,
            );
          }
          return _StackedTrapsBody(
            subject: subject,
            topic: topic,
            displayName: displayName,
            patterns: patterns,
            columns: portraitTablet ? 2 : 1,
            hPad: portraitTablet ? AppSpacing.xl : AppSpacing.lg,
          );
        },
      ),
    );
  }
}

void _showInfo(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      constraints: const BoxConstraints(maxWidth: 440),
      title: Text(ctx.l10n.practiceTrapsInfoTitle),
      content: Text(ctx.l10n.practiceTrapsInfoBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.l10n.commonGotIt),
        ),
      ],
    ),
  );
}

class _StackedTrapsBody extends StatelessWidget {
  const _StackedTrapsBody({
    required this.subject,
    required this.topic,
    required this.displayName,
    required this.patterns,
    required this.columns,
    required this.hPad,
  });

  final String? subject;
  final String? topic;
  final String displayName;
  final List<SubjectTrapStat> patterns;
  final int columns;
  final double hPad;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          hPad,
          AppSpacing.sm,
          hPad,
          AppSpacing.xxxl,
        ),
        children: [
          _TrapsBanner(displayName: displayName, count: patterns.length),
          const SizedBox(height: AppSpacing.lg),
          if (patterns.isEmpty)
            Text(
              context.l10n.practiceTrapsEmpty,
              style: AppTextStyles.bodySm().copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            )
          else
            ..._trapRows(
              subject: subject,
              topic: topic,
              patterns: patterns,
              columns: columns,
            ),
        ],
      ),
    );
  }
}

class _LandscapeTrapsBody extends StatelessWidget {
  const _LandscapeTrapsBody({
    required this.subject,
    required this.topic,
    required this.displayName,
    required this.patterns,
  });

  final String? subject;
  final String? topic;
  final String displayName;
  final List<SubjectTrapStat> patterns;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final railWidth = size.width >= 1100 ? 340.0 : 300.0;
    final railFill = isDark
        ? AppColors.warningBgDark.withValues(alpha: 0.55)
        : AppColors.warningBg;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final columns = size.width - railWidth >= 860 ? 2 : 1;

    return SafeArea(
      top: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: railWidth,
            child: ColoredBox(
              color: railFill,
              child: ListView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: [
                  _TrapsBanner(
                    displayName: displayName,
                    count: patterns.length,
                    embedded: true,
                  ),
                ],
              ),
            ),
          ),
          VerticalDivider(width: 1, thickness: 0.5, color: borderColor),
          Expanded(
            child: patterns.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      context.l10n.practiceTrapsEmpty,
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  )
                : ListView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.md,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    children: _trapRows(
                      subject: subject,
                      topic: topic,
                      patterns: patterns,
                      columns: columns,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

List<Widget> _trapRows({
  required String? subject,
  required String? topic,
  required List<SubjectTrapStat> patterns,
  required int columns,
}) {
  if (columns <= 1) {
    return [
      for (var i = 0; i < patterns.length; i++) ...[
        _TrapDetailCard(subject: subject, topic: topic, trap: patterns[i]),
        if (i < patterns.length - 1) const SizedBox(height: AppSpacing.md),
      ],
    ];
  }

  final rows = <Widget>[];
  for (var i = 0; i < patterns.length; i += columns) {
    if (i > 0) rows.add(const SizedBox(height: AppSpacing.md));
    rows.add(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) const SizedBox(width: AppSpacing.md),
            Expanded(
              child: i + c < patterns.length
                  ? _TrapDetailCard(
                      subject: subject,
                      topic: topic,
                      trap: patterns[i + c],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
  return rows;
}

class _TrapsBanner extends StatelessWidget {
  const _TrapsBanner({
    required this.displayName,
    required this.count,
    this.embedded = false,
  });

  final String displayName;
  final int count;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kickerColor = isDark ? AppColors.warningTextDark : AppColors.warning;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.track_changes_rounded, size: 22, color: kickerColor),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                context.l10n.practiceTrapsBannerKicker(displayName),
                style: AppTextStyles.caption().copyWith(
                  color: isDark
                      ? AppColors.warningTextDark
                      : AppColors.warningText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.l10n.practiceTrapsBannerTitle(count),
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          context.l10n.practiceTrapsBannerBody,
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurface,
            height: 1.4,
          ),
        ),
      ],
    );

    if (embedded) return body;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.warningBgDark.withValues(alpha: 0.55)
            : AppColors.warningBg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: body,
    );
  }
}

class _TrapDetailCard extends ConsumerWidget {
  const _TrapDetailCard({
    required this.subject,
    this.topic,
    required this.trap,
  });

  final String? subject;
  final String? topic;
  final SubjectTrapStat trap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final catalog = ref.watch(trapDescriptionsProvider).asData?.value;
    final language = watchAppLanguage(ref);
    final entry = catalog?[trap.trapType];
    final name = entry?.displayName ?? trap.title;
    final blurb = entry?.blurbFor(language) ?? '';
    final visual = TrapPatternVisual.of(trap.trapType);
    final fill = visual.accent.withValues(alpha: isDark ? 0.22 : 0.1);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                alignment: Alignment.center,
                child: Icon(visual.icon, size: 20, color: visual.accent),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              style: AppTextStyles.label().copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TrapInfoButton(
                            trapType: trap.trapType,
                            tooltip: name,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      context.l10n.practiceTrapsErrors(trap.wrong),
                      style: AppTextStyles.caption().copyWith(
                        color: visual.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (blurb.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              blurb,
              style: AppTextStyles.bodySm().copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(
            context.l10n.subjWeakPatternStat(
              trap.wrong,
              trap.attempted,
              trap.wrongPercent,
            ),
            style: AppTextStyles.caption().copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _TrapActions(subject: subject, topic: topic, trap: trap, title: name),
        ],
      ),
    );
  }
}

class _TrapActions extends StatelessWidget {
  const _TrapActions({
    required this.subject,
    required this.topic,
    required this.trap,
    required this.title,
  });

  final String? subject;
  final String? topic;
  final SubjectTrapStat trap;
  final String title;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 300;
        final revise = OutlinedButton(
          onPressed: () => showInsightDrillSheet(
            context,
            target: InsightDrillTarget.trap(
              subject: subject,
              topicKey: topic,
              trap: trap,
              title: title,
            ),
            intent: InsightDrillIntent.revise,
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(context.l10n.practiceReviseIncorrects),
          ),
        );
        final improve = FilledButton(
          onPressed: () => showInsightDrillSheet(
            context,
            target: InsightDrillTarget.trap(
              subject: subject,
              topicKey: topic,
              trap: trap,
              title: title,
            ),
            intent: InsightDrillIntent.improve,
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(context.l10n.practiceImproveScore),
          ),
        );
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              revise,
              const SizedBox(height: AppSpacing.sm),
              improve,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: revise),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: improve),
          ],
        );
      },
    );
  }
}
