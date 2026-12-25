import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/subject_constants.dart';
import '../../../core/presentation/topic_label.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/trap_descriptions_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/subject_icon.dart';
import '../../../shared/widgets/topic_icon.dart';
import '../../weak_areas/widgets/trap_info_button.dart';
import '../../weak_areas/widgets/trap_pattern_visual.dart';
import '../domain/practice_scope.dart';
import '../domain/practice_subject_insights.dart';
import '../domain/practice_topic_visual.dart';
import '../open_insight_practice.dart';
import '../providers/practice_catalog_provider.dart';
import '../providers/practice_subject_insights_provider.dart';
import 'practice_snapshot_card.dart';

const _previewTrapCount = 3;

/// Accuracy, Sure / educated guess, traps, and confident / guess mistakes.
///
/// [primaryScroll] owns the scroll view (subject and topic screens, or one
/// subject on Stats). Set it false to drop this into a parent list, which
/// stacks confident mistakes and guess mistakes instead of using tabs.
class PracticeSubjectInsightsView extends ConsumerWidget {
  const PracticeSubjectInsightsView({
    super.key,
    required String subject,
    this.topic,
    this.primaryScroll = true,
  }) : subject = subject,
       allSubjects = false;

  /// One season view: ratings and traps across every subject, with confident
  /// mistakes and guesses listed by subject.
  const PracticeSubjectInsightsView.all({super.key, this.primaryScroll = true})
    : subject = null,
      topic = null,
      allSubjects = true;

  final String? subject;
  final String? topic;
  final bool primaryScroll;
  final bool allSubjects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(practiceCatalogProvider);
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

    void reloadInsights() {
      if (allSubjects) {
        ref.invalidate(practiceAllSubjectsInsightsProvider);
      } else if (topic == null) {
        ref.invalidate(practiceSubjectInsightsProvider(subject!));
      } else {
        ref.invalidate(
          practiceTopicInsightsProvider((subject: subject!, topic: topic!)),
        );
      }
    }

    Widget retry(VoidCallback onPressed) {
      return TextButton(
        onPressed: onPressed,
        child: Text(context.l10n.commonRetry),
      );
    }

    return catalog.when(
      loading: () => _InsightsBusy(expand: primaryScroll),
      error: (_, _) => _InsightsMessage(
        expand: primaryScroll,
        child: retry(() => ref.invalidate(practiceStructureProvider)),
      ),
      data: (data) {
        final progress = allSubjects
            ? _overallProgress(data)
            : topic == null
            ? (data.subjectProgress[subject!] ?? PracticeScopeProgress.empty)
            : (data.topicProgress[subject!]?[topic] ??
                  PracticeScopeProgress.empty);
        return insights.when(
          loading: () => _InsightsBusy(expand: primaryScroll),
          error: (_, _) => _InsightsMessage(
            expand: primaryScroll,
            child: retry(reloadInsights),
          ),
          data: (value) {
            final lead = _InsightsLead(
              subject: subject,
              topic: topic,
              allSubjects: allSubjects,
              displayName: displayName,
              progress: progress,
              insights: value,
            );
            final sureLead = allSubjects
                ? context.l10n.practiceSureSubjectsLead
                : context.l10n.practiceSureTopicsLead(displayName);
            final guessLead = allSubjects
                ? context.l10n.practiceGuessSubjectsLead
                : context.l10n.practiceGuessTopicsLead(displayName);
            final accurateGuessLead = allSubjects
                ? context.l10n.practiceAccurateGuessSubjectsLead
                : context.l10n.practiceAccurateGuessTopicsLead(displayName);
            final confidentlyAccurateLead = allSubjects
                ? context.l10n.practiceConfidentlyAccurateSubjectsLead
                : context.l10n.practiceConfidentlyAccurateTopicsLead(
                    displayName,
                  );
            final sureEmpty = allSubjects
                ? context.l10n.practiceSureSubjectsEmpty
                : context.l10n.practiceSureTopicsEmpty;
            final guessEmpty = allSubjects
                ? context.l10n.practiceGuessSubjectsEmpty
                : context.l10n.practiceGuessTopicsEmpty;
            final accurateGuessEmpty = allSubjects
                ? context.l10n.practiceAccurateGuessSubjectsEmpty
                : context.l10n.practiceAccurateGuessTopicsEmpty;
            final confidentlyAccurateEmpty = allSubjects
                ? context.l10n.practiceConfidentlyAccurateSubjectsEmpty
                : context.l10n.practiceConfidentlyAccurateTopicsEmpty;
            final sureMistakeTopics = [
              for (final t in value.sureTopics)
                if (t.wrong > 0) t,
            ];
            final guessMistakeTopics = [
              for (final t in value.guessTopics)
                if (t.wrong > 0) t,
            ];
            final accurateGuessTopics = value.accurateGuessTopics;
            final confidentlyAccurateTopics = value.confidentlyAccurateTopics;
            if (topic != null) {
              return _scrollOrColumn(
                primaryScroll: primaryScroll,
                children: [_paddedLead(context, lead)],
              );
            }
            if (!primaryScroll) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _paddedLead(context, lead),
                  _TopicList(
                    subject: subject,
                    sureLens: true,
                    subjectRows: allSubjects,
                    topics: sureMistakeTopics,
                    sectionTitle: context.l10n.practiceLensTabSure,
                    lead: sureLead,
                    empty: sureEmpty,
                    primaryScroll: false,
                  ),
                  _TopicList(
                    subject: subject,
                    sureLens: false,
                    subjectRows: allSubjects,
                    positive: true,
                    topics: accurateGuessTopics,
                    sectionTitle: context.l10n.practiceLensTabAccurateGuess,
                    lead: accurateGuessLead,
                    empty: accurateGuessEmpty,
                    primaryScroll: false,
                  ),
                  _TopicList(
                    subject: subject,
                    sureLens: false,
                    subjectRows: allSubjects,
                    topics: guessMistakeTopics,
                    sectionTitle: context.l10n.practiceLensTabGuess,
                    lead: guessLead,
                    empty: guessEmpty,
                    primaryScroll: false,
                  ),
                  _TopicList(
                    subject: subject,
                    sureLens: true,
                    subjectRows: allSubjects,
                    positive: true,
                    topics: confidentlyAccurateTopics,
                    sectionTitle:
                        context.l10n.practiceLensTabConfidentlyAccurate,
                    lead: confidentlyAccurateLead,
                    empty: confidentlyAccurateEmpty,
                    primaryScroll: false,
                  ),
                ],
              );
            }
            return DefaultTabController(
              length: 4,
              child: NestedScrollView(
                headerSliverBuilder: (context, _) => [
                  SliverToBoxAdapter(child: _paddedLead(context, lead)),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _TopicTabBarDelegate(
                      background: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerLowest,
                      tabBar: TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        padding: EdgeInsets.symmetric(
                          horizontal: _insightsHPad(context) - AppSpacing.sm,
                        ),
                        indicatorColor: AppColors.primary,
                        indicatorWeight: 2.5,
                        labelColor: Theme.of(context).colorScheme.onSurface,
                        unselectedLabelColor: Theme.of(
                          context,
                        ).colorScheme.onSurfaceVariant,
                        labelStyle: AppTextStyles.label().copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelStyle: AppTextStyles.label(),
                        dividerColor: Theme.of(
                          context,
                        ).colorScheme.outlineVariant.withValues(alpha: 0.35),
                        tabs: [
                          Tab(text: context.l10n.practiceLensTabSure),
                          Tab(text: context.l10n.practiceLensTabAccurateGuess),
                          Tab(text: context.l10n.practiceLensTabGuess),
                          Tab(
                            text:
                                context.l10n.practiceLensTabConfidentlyAccurate,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                body: TabBarView(
                  children: [
                    _TopicList(
                      subject: subject,
                      sureLens: true,
                      subjectRows: allSubjects,
                      topics: sureMistakeTopics,
                      lead: sureLead,
                      empty: sureEmpty,
                    ),
                    _TopicList(
                      subject: subject,
                      sureLens: false,
                      subjectRows: allSubjects,
                      positive: true,
                      topics: accurateGuessTopics,
                      lead: accurateGuessLead,
                      empty: accurateGuessEmpty,
                    ),
                    _TopicList(
                      subject: subject,
                      sureLens: false,
                      subjectRows: allSubjects,
                      topics: guessMistakeTopics,
                      lead: guessLead,
                      empty: guessEmpty,
                    ),
                    _TopicList(
                      subject: subject,
                      sureLens: true,
                      subjectRows: allSubjects,
                      positive: true,
                      topics: confidentlyAccurateTopics,
                      lead: confidentlyAccurateLead,
                      empty: confidentlyAccurateEmpty,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

bool _insightsTablet(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return AppBreakpoints.isPortraitTablet(size) ||
      (AppBreakpoints.isLandscapeTablet(size) &&
          size.width >= AppBreakpoints.largeTablet);
}

double _insightsHPad(BuildContext context) =>
    _insightsTablet(context) ? AppSpacing.xl : AppSpacing.lg;

Widget _paddedLead(BuildContext context, Widget child) {
  final hPad = _insightsHPad(context);
  return Padding(
    padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, AppSpacing.md),
    child: child,
  );
}

PracticeScopeProgress _overallProgress(PracticeCatalog data) {
  var pool = 0;
  var answered = 0;
  var correct = 0;
  var done = 0;
  var total = 0;
  for (final progress in data.subjectProgress.values) {
    pool += progress.poolSize;
    answered += progress.answered;
    correct += progress.correct;
    done += progress.testsDone;
    total += progress.testsTotal;
  }
  return PracticeScopeProgress(
    testsDone: done,
    testsTotal: total,
    poolSize: pool,
    answered: answered,
    correct: correct,
  );
}

Widget _scrollOrColumn({
  required bool primaryScroll,
  required List<Widget> children,
}) {
  if (!primaryScroll) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
  return ListView(
    padding: const EdgeInsets.only(bottom: AppSpacing.xxxl),
    children: children,
  );
}

class _InsightsBusy extends StatelessWidget {
  const _InsightsBusy({required this.expand});

  final bool expand;

  @override
  Widget build(BuildContext context) {
    return _InsightsMessage(
      expand: expand,
      child: const CircularProgressIndicator(),
    );
  }
}

class _InsightsMessage extends StatelessWidget {
  const _InsightsMessage({required this.expand, required this.child});

  final bool expand;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (expand) return Center(child: child);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Align(alignment: Alignment.center, heightFactor: 1, child: child),
    );
  }
}

class _InsightsLead extends StatelessWidget {
  const _InsightsLead({
    required this.subject,
    this.topic,
    this.allSubjects = false,
    required this.displayName,
    required this.progress,
    required this.insights,
  });

  final String? subject;
  final String? topic;
  final bool allSubjects;
  final String displayName;
  final PracticeScopeProgress progress;
  final PracticeSubjectInsights insights;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final guessVerdict = topic == null
        ? null
        : guessNetVerdict(
            correct: insights.educatedGuessCorrect,
            wrong: insights.educatedGuessWrong,
          );
    final wide = _insightsTablet(context);
    final snapshot = PracticeSnapshotCard(
      progress: progress,
      insights: AsyncValue.data(insights),
    );
    final sources = Text(
      allSubjects
          ? context.l10n.practiceStatsSourcesAll
          : context.l10n.practiceStatsSourcesNote(displayName),
      style: AppTextStyles.bodySm().copyWith(
        color: scheme.onSurfaceVariant,
        height: 1.4,
      ),
    );
    final traps = insights.sureTraps.isEmpty
        ? null
        : _TrapsPreview(
            subject: subject,
            topic: topic,
            allSubjects: allSubjects,
            traps: insights.sureTraps,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xs,
            bottom: AppSpacing.sm,
          ),
          child: Text(
            context.l10n.practiceOverallPerformance,
            style: AppTextStyles.label().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (wide && traps != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: snapshot),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: traps),
            ],
          )
        else ...[
          snapshot,
          const SizedBox(height: AppSpacing.md),
          sources,
          if (traps != null) ...[const SizedBox(height: AppSpacing.xl), traps],
        ],
        if (wide && traps != null) ...[
          const SizedBox(height: AppSpacing.md),
          sources,
        ],
        if (guessVerdict != null) ...[
          const SizedBox(height: AppSpacing.lg),
          _TopicGuessVerdictCard(
            subject: subject!,
            topic: topic!,
            title: displayName,
            verdict: guessVerdict,
          ),
        ],
      ],
    );
  }
}

class _TopicGuessVerdictCard extends StatelessWidget {
  const _TopicGuessVerdictCard({
    required this.subject,
    required this.topic,
    required this.title,
    required this.verdict,
  });

  final String subject;
  final String topic;
  final String title;
  final GuessNetVerdict verdict;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final negative = verdict == GuessNetVerdict.negative;
    final bg = negative
        ? (isDark ? AppColors.wrongBgDark : AppColors.wrongBg)
        : (isDark ? AppColors.correctBgDark : AppColors.correctBg);
    final accent = negative
        ? (isDark ? AppColors.wrongTextDark : AppColors.wrong)
        : (isDark ? AppColors.correctTextDark : AppColors.correct);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                negative
                    ? Icons.warning_amber_rounded
                    : Icons.trending_up_rounded,
                size: 22,
                color: accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  negative
                      ? context.l10n.practiceTopicGuessNegative
                      : context.l10n.practiceTopicGuessPositive,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurface,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: negative
                ? OutlinedButton(
                    onPressed: () => showInsightDrillSheet(
                      context,
                      target: InsightDrillTarget.topic(
                        subject: subject,
                        topicKey: topic,
                        title: title,
                        sureLens: false,
                      ),
                      intent: InsightDrillIntent.revise,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                    ),
                    child: Text(context.l10n.practiceReviseIncorrects),
                  )
                : FilledButton(
                    onPressed: () => showInsightDrillSheet(
                      context,
                      target: InsightDrillTarget.topic(
                        subject: subject,
                        topicKey: topic,
                        title: title,
                        sureLens: false,
                      ),
                      intent: InsightDrillIntent.improve,
                    ),
                    child: Text(context.l10n.practiceImproveScore),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TopicTabBarDelegate extends SliverPersistentHeaderDelegate {
  _TopicTabBarDelegate({required this.tabBar, required this.background});

  final TabBar tabBar;
  final Color background;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(color: background, child: tabBar);
  }

  @override
  bool shouldRebuild(covariant _TopicTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar || background != oldDelegate.background;
  }
}

class _TopicList extends ConsumerWidget {
  const _TopicList({
    required this.subject,
    required this.sureLens,
    required this.topics,
    required this.lead,
    required this.empty,
    this.subjectRows = false,
    this.positive = false,
    this.sectionTitle,
    this.primaryScroll = true,
  });

  final String? subject;
  final bool sureLens;
  final bool subjectRows;
  final bool positive;
  final List<LensTopic> topics;
  final String lead;
  final String empty;
  final String? sectionTitle;
  final bool primaryScroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final language = watchAppLanguage(ref);
    final hindi = ref.watch(topicHindiNamesProvider).asData?.value;
    String titleOf(LensTopic topic) => subjectRows
        ? topic.displayName
        : localizedTopicName(
            topic.topicKey,
            language: language,
            hindiNames: hindi,
          );
    final children = <Widget>[
      if (sectionTitle != null)
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xs,
            bottom: AppSpacing.sm,
          ),
          child: Text(
            sectionTitle!,
            style: AppTextStyles.label().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.xs,
          bottom: AppSpacing.md,
        ),
        child: Text(
          lead,
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ),
      if (topics.isEmpty)
        _EmptyNote(empty)
      else
        LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _topicCards(
                context: context,
                topics: topics,
                titleOf: titleOf,
                columns: _topicColumns(constraints.maxWidth),
              ),
            );
          },
        ),
    ];
    final hPad = _insightsHPad(context);
    final padding = EdgeInsets.fromLTRB(
      hPad,
      AppSpacing.md,
      hPad,
      primaryScroll ? AppSpacing.xxxl : AppSpacing.lg,
    );
    if (!primaryScroll) {
      return Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    return ListView(padding: padding, children: children);
  }

  List<Widget> _topicCards({
    required BuildContext context,
    required List<LensTopic> topics,
    required String Function(LensTopic topic) titleOf,
    required int columns,
  }) {
    Widget cardFor(int i) {
      return _TopicRow(
        topic: topics[i],
        title: titleOf(topics[i]),
        subjectRow: subjectRows,
        positive: positive,
        onOpen: subjectRows
            ? () => context.go(
                '/stats?subject=${Uri.encodeQueryComponent(topics[i].topicKey)}',
              )
            : null,
        onRevise: subjectRows || topics[i].wrong == 0
            ? null
            : () => showInsightDrillSheet(
                context,
                target: InsightDrillTarget.topic(
                  subject: subject!,
                  topicKey: topics[i].topicKey,
                  title: titleOf(topics[i]),
                  sureLens: sureLens,
                ),
                intent: InsightDrillIntent.revise,
              ),
        onImprove: subjectRows
            ? null
            : () => showInsightDrillSheet(
                context,
                target: InsightDrillTarget.topic(
                  subject: subject!,
                  topicKey: topics[i].topicKey,
                  title: titleOf(topics[i]),
                  sureLens: sureLens,
                ),
                intent: InsightDrillIntent.improve,
              ),
      );
    }

    if (columns <= 1) {
      return [
        for (var i = 0; i < topics.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          cardFor(i),
        ],
      ];
    }

    final rows = <Widget>[];
    for (var i = 0; i < topics.length; i += columns) {
      if (i > 0) rows.add(const SizedBox(height: AppSpacing.sm));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: i + c < topics.length
                      ? cardFor(i + c)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return rows;
  }
}

int _topicColumns(double width) {
  if (width >= 820) return 3;
  if (width >= 560) return 2;
  return 1;
}

class _TrapsPreview extends StatelessWidget {
  const _TrapsPreview({
    required this.subject,
    this.topic,
    this.allSubjects = false,
    required this.traps,
  });

  final String? subject;
  final String? topic;
  final bool allSubjects;
  final List<SubjectTrapStat> traps;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final preview = traps.take(_previewTrapCount).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.warningBgDark.withValues(alpha: 0.45)
            : AppColors.warningBg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.track_changes_rounded,
                size: 22,
                color: isDark ? AppColors.warningTextDark : AppColors.warning,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  context.l10n.practiceTrapsTitleSure(traps.length),
                  style: AppTextStyles.h3().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            allSubjects
                ? context.l10n.practiceTrapsLeadAll
                : context.l10n.practiceTrapsLeadSure(
                    topic == null
                        ? context.l10n.practiceTrapsScopeSubject
                        : context.l10n.practiceTrapsScopeTopic,
                  ),
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurface,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < preview.length; i++) ...[
            _TrapPreviewRow(trap: preview[i]),
            if (i < preview.length - 1) const SizedBox(height: AppSpacing.md),
          ],
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                if (allSubjects || subject == null) {
                  context.push('/stats/traps');
                  return;
                }
                final encodedSubject = Uri.encodeComponent(subject!);
                final path = topic == null
                    ? '/subject/$encodedSubject/insights/traps'
                    : '/subject/$encodedSubject/topic/${Uri.encodeComponent(topic!)}/insights/traps';
                context.push(path);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(context.l10n.practiceTrapsReview),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrapPreviewRow extends ConsumerWidget {
  const _TrapPreviewRow({required this.trap});

  final SubjectTrapStat trap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final catalog = ref.watch(trapDescriptionsProvider).asData?.value;
    final name = catalog?[trap.trapType]?.displayName ?? trap.title;
    final visual = TrapPatternVisual.of(trap.trapType);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: visual.accent.withValues(alpha: isDark ? 0.25 : 0.12),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          alignment: Alignment.center,
          child: Icon(visual.icon, size: 20, color: visual.accent),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: AppTextStyles.labelSm().copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TrapInfoButton(trapType: trap.trapType, tooltip: name),
                      ],
                    ),
                  ),
                  Text(
                    context.l10n.practiceTrapsErrors(trap.wrong),
                    style: AppTextStyles.caption().copyWith(
                      color: visual.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({
    required this.topic,
    required this.title,
    this.subjectRow = false,
    this.positive = false,
    this.onOpen,
    this.onRevise,
    this.onImprove,
  });

  final LensTopic topic;
  final String title;
  final bool subjectRow;
  final bool positive;
  final VoidCallback? onOpen;
  final VoidCallback? onRevise;
  final VoidCallback? onImprove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visual = subjectRow
        ? _subjectVisual(topic.topicKey)
        : practiceTopicVisual(topic.topicKey, isDark: isDark);
    final rateColor = positive
        ? (isDark ? AppColors.correctTextDark : AppColors.correctText)
        : (isDark ? AppColors.wrongTextDark : AppColors.wrongText);
    final rateBg = positive
        ? (isDark ? AppColors.correctBgDark : AppColors.correctBg)
        : (isDark ? AppColors.wrongBgDark : AppColors.wrongBg);
    final rateValue = ((positive ? topic.rightRate : topic.wrongRate) / 100)
        .clamp(0.0, 1.0);
    final rateLabel = positive
        ? context.l10n.practiceTopicRightPct(topic.rightRate.round())
        : context.l10n.practiceTopicWrongPct(topic.wrongRate.round());
    final buttonLabel = AppTextStyles.labelSm().copyWith(
      fontWeight: FontWeight.w700,
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.sm);
    const buttonSize = Size(0, 40);
    Widget buttonText(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
    final card = Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: visual.accent.withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: subjectRow
                    ? SubjectIcon(
                        subjectSlug: topic.topicKey,
                        color: visual.accent,
                        fallbackIcon: visual.icon,
                        size: 30,
                      )
                    : TopicIcon(
                        topicKey: topic.topicKey,
                        color: visual.accent,
                        fallbackIcon: visual.icon,
                        size: 30,
                      ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.practiceLensSplit(
                        topic.correct,
                        topic.wrong,
                      ),
                      style: AppTextStyles.caption().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: rateBg,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  rateLabel,
                  style: AppTextStyles.caption().copyWith(
                    color: rateColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (onOpen != null)
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: rateValue,
              minHeight: 6,
              backgroundColor: isDark ? AppColors.gray800 : AppColors.gray50,
              color: rateColor,
            ),
          ),
          if (onRevise != null || onImprove != null) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                if (onRevise != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onRevise,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.5),
                        ),
                        textStyle: buttonLabel,
                        padding: buttonPadding,
                        minimumSize: buttonSize,
                        shape: const StadiumBorder(),
                      ),
                      child: buttonText(context.l10n.practiceReviseIncorrects),
                    ),
                  ),
                if (onRevise != null && onImprove != null)
                  const SizedBox(width: AppSpacing.sm),
                if (onImprove != null)
                  Expanded(
                    child: FilledButton(
                      onPressed: onImprove,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        textStyle: buttonLabel,
                        padding: buttonPadding,
                        minimumSize: buttonSize,
                        shape: const StadiumBorder(),
                      ),
                      child: buttonText(context.l10n.practiceImproveScore),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
    if (onOpen == null) return card;
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: card,
      ),
    );
  }
}

PracticeTopicVisual _subjectVisual(String slug) {
  const accents = <Color>[
    AppColors.info,
    AppColors.warning,
    AppColors.gold,
    AppColors.primary,
    AppColors.correct,
    AppColors.wrong,
    AppColors.purple,
  ];
  final index = SubjectConstants.ordered.indexWhere((s) => s.slug == slug);
  final accent =
      accents[(index < 0 ? slug.hashCode.abs() : index) % accents.length];
  return PracticeTopicVisual(
    icon: SubjectConstants.bySlug(slug)?.materialIcon ?? Icons.school_outlined,
    accent: accent,
  );
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
      child: Text(
        text,
        style: AppTextStyles.bodySm().copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.4,
        ),
      ),
    );
  }
}
