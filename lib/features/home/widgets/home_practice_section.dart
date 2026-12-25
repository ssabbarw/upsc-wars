import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/prelims_countdown.dart';
import '../../../core/constants/subject_constants.dart';
import '../../../core/presentation/session_subject_label.dart';
import '../../../core/providers/prelims_date_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/reveal_selected_in_row.dart';
import '../../../shared/widgets/subject_icon.dart';
import '../../../shared/widgets/topic_icon.dart';
import '../../practice_tests/domain/practice_scope.dart';
import '../../practice_tests/domain/practice_topic_visual.dart';
import '../../practice_tests/providers/practice_catalog_provider.dart';
import '../../practice_tests/widgets/practice_test_tile.dart';
import '../providers/home_practice_providers.dart';

/// "Continue where you left off" — the newest unfinished test, one tap away.
class HomeContinueCard extends ConsumerWidget {
  const HomeContinueCard({
    super.key,
    required this.borderColor,
    this.prominent = false,
    this.height,
    this.onNaturalHeight,
  });

  final Color borderColor;

  /// Tall card with a Resume button that fills its parent's height (tablet
  /// landscape, beside the Daily CA hero). Default is the slim list row.
  final bool prominent;

  /// When set, the prominent card uses this height.
  final double? height;

  /// Natural prominent-card height, before any matched-height stretch.
  final ValueChanged<double>? onNaturalHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hit = ref.watch(homeContinueSessionProvider).asData?.value;
    if (hit == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final s = hit.session;
    final fraction = hit.total <= 0
        ? 0.0
        : (hit.done / hit.total).clamp(0.0, 1.0);

    Future<void> open() async {
      await context.push('/test/${s.id}');
      ref.invalidate(homeContinueSessionProvider);
      ref.invalidate(practiceCatalogProvider);
    }

    final label = continueSessionLabel(s.subject, s.topic, s.practiceTestId);

    if (prominent) {
      final fillHeight = height != null;
      final card = Container(
        height: height,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: borderColor, width: 0.5),
        ),
        child: Column(
          mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.l10n.homeContinueTitle.toUpperCase(),
              style: AppTextStyles.caption().copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Icon(
                    Icons.menu_book_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.h3().copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              context.l10n.homeContinueProgress(hit.done, hit.total),
              style: AppTextStyles.caption().copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerLow,
                color: AppColors.primary,
              ),
            ),
            if (fillHeight) const Spacer(),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: 44,
              child: OutlinedButton(
                onPressed: () => unawaited(open()),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.play_arrow_rounded, size: 20),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      context.l10n.commonResume,
                      style: AppTextStyles.label().copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    const Icon(Icons.arrow_forward_rounded, size: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
      if (onNaturalHeight == null || fillHeight) return card;
      return _MeasureContinueHeight(onChange: onNaturalHeight!, child: card);
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () async {
            await context.push('/test/${s.id}');
            ref.invalidate(homeContinueSessionProvider);
            ref.invalidate(practiceCatalogProvider);
          },
          child: Ink(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: borderColor, width: 0.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.homeContinueTitle,
                        style: AppTextStyles.caption().copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        continueSessionLabel(
                          s.subject,
                          s.topic,
                          s.practiceTestId,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.label().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              child: LinearProgressIndicator(
                                value: fraction,
                                minHeight: 4,
                                backgroundColor: scheme.surfaceContainerLow,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            context.l10n.homeContinueProgress(
                              hit.done,
                              hit.total,
                            ),
                            style: AppTextStyles.caption().copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `Polity · Test 3`, `Parliament · Test 2`, or the subject label.
@visibleForTesting
String continueSessionLabel(
  String subject,
  String? topic,
  String? practiceTestId,
) {
  final subjectLabel = displayNameForSessionSubject(subject);
  final id = practiceTestId;
  if (id == null || id.isEmpty) return subjectLabel;
  final parts = id.split('/');
  if (parts.length < 3) return subjectLabel;
  final digits = RegExp(r'(\d+)$').firstMatch(parts.last)?.group(1);
  final number = digits == null ? null : int.tryParse(digits);
  final scope = parts.sublist(1, parts.length - 1).join('/');
  final name = scope.startsWith('topic:')
      ? scope.split(':').skip(2).join(':')
      : subjectLabel;
  return number == null
      ? name
      : '$name · ${appL10n.practiceTestNumber(number)}';
}

/// Practice on Home: subject pills, then that subject's topics with how many
/// tests are done. A card opens the next unfinished test directly.
class HomePracticeSection extends HookConsumerWidget {
  const HomePracticeSection({super.key, required this.borderColor});

  final Color borderColor;

  static const _fallbackSubject = 'Polity';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final prelims =
        ref.watch(prelimsDateProvider).value ?? PrelimsCountdown.prelimsDate;
    final picked = useState<String?>(null);
    final last = ref.watch(homeLastPracticedSubjectProvider).asData?.value;
    final known = SubjectConstants.ordered.map((d) => d.slug).toSet();
    final subject =
        picked.value ??
        (last != null && known.contains(last) ? last : _fallbackSubject);
    final catalog = ref.watch(practiceCatalogProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedDef =
        SubjectConstants.bySlug(subject) ?? SubjectConstants.ordered.first;
    final accent = selectedDef.accentColor;
    final panelFill = Color.lerp(scheme.surface, accent, isDark ? 0.16 : 0.09)!;
    final subjectProgress = catalog.asData?.value.progressFor(
      PracticeScope.subject(subject),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.practiceSectionTitle,
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          context.l10n.homePracticeSubtitle(prelims.year),
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _SubjectPills(
          selected: subject,
          borderColor: borderColor,
          notchColor: panelFill,
          onSelected: (slug) => picked.value = slug,
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          decoration: BoxDecoration(
            color: panelFill,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    SubjectIcon(
                      subjectSlug: subject,
                      color: accent,
                      fallbackIcon: selectedDef.materialIcon,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        selectedDef.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.label().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (subjectProgress != null &&
                        subjectProgress.testsTotal > 0) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        context.l10n.practiceTestsProgress(
                          subjectProgress.testsDone,
                          subjectProgress.testsTotal,
                        ),
                        style: AppTextStyles.caption().copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const Spacer(),
                    TextButton(
                      onPressed: () => context.push(
                        '/subject/${Uri.encodeComponent(subject)}/topics',
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: accent,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.l10n.homeSeeAllTopics,
                            style: AppTextStyles.labelSm().copyWith(
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: _TopicCard.height,
                child: catalog.when(
                  loading: () => const _TopicRowSkeleton(),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () =>
                          ref.invalidate(practiceStructureProvider),
                      child: Text(context.l10n.commonRetry),
                    ),
                  ),
                  data: (data) => _TopicRow(
                    key: ValueKey(subject),
                    subject: subject,
                    catalog: data,
                    borderColor: borderColor,
                    accent: accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Simple subject pill row. The selected pill auto-reveals into view, is
/// filled with its subject's colour, and points a small notch into the
/// tinted topic panel directly below so the two read as one unit.
class _SubjectPills extends HookWidget {
  const _SubjectPills({
    required this.selected,
    required this.borderColor,
    required this.notchColor,
    required this.onSelected,
  });

  static const double _notchHeight = 8;

  final String selected;
  final Color borderColor;

  /// Panel colour; the notch under the selected pill points into the panel.
  final Color notchColor;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reveal = useRevealSelectedInRow(selected);
    return SingleChildScrollView(
      controller: reveal.controller,
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      clipBehavior: Clip.none,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final def in SubjectConstants.ordered) ...[
            if (def != SubjectConstants.ordered.first)
              const SizedBox(width: AppSpacing.sm),
            Column(
              key: reveal.keyFor(def.slug),
              mainAxisSize: MainAxisSize.min,
              children: [
                _pill(context, scheme, def),
                SizedBox(
                  height: _notchHeight,
                  width: _notchHeight * 2,
                  child: def.slug == selected
                      ? CustomPaint(painter: _NotchPainter(notchColor))
                      : null,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _pill(
    BuildContext context,
    ColorScheme scheme,
    SubjectDefinition def,
  ) {
    final isSelected = def.slug == selected;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isSelected
        ? AppColors.onPrimary
        : isDark
        ? Color.lerp(def.accentColor, AppColors.onPrimary, 0.35)!
        : def.accentColor;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: () => onSelected(def.slug),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          width: 96,
          height: 92,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs + 2,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: isSelected ? def.accentColor : scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: isSelected ? def.accentColor : borderColor,
              width: isSelected ? 1 : 0.5,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.onPrimary.withValues(alpha: 0.18)
                      : def.accentColor.withValues(alpha: isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: SubjectIcon(
                  subjectSlug: def.slug,
                  color: iconColor,
                  fallbackIcon: def.materialIcon,
                  size: 32,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                def.displayName,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption().copyWith(
                  color: isSelected ? AppColors.onPrimary : scheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotchPainter extends CustomPainter {
  const _NotchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_NotchPainter old) => old.color != color;
}

/// Test to open on tap: an unfinished one already started, else the first
/// not done. Null when every test is done.
PracticeTest? nextPracticeTest(List<PracticeTest> tests) {
  for (final t in tests) {
    if (!t.isDone && t.inProgressSessionId != null) return t;
  }
  for (final t in tests) {
    if (!t.isDone) return t;
  }
  return null;
}

class _TopicRow extends ConsumerWidget {
  const _TopicRow({
    super.key,
    required this.subject,
    required this.catalog,
    required this.borderColor,
    required this.accent,
  });

  final String subject;
  final PracticeCatalog catalog;
  final Color borderColor;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topics = catalog.topicTests[subject] ?? const {};
    final progress = catalog.topicProgress[subject] ?? const {};
    String nameOf(String t) => catalog.topicDisplayNames[t] ?? t;

    // Started-but-unfinished first, then untouched, then finished.
    int rank(String topic) {
      final p = progress[topic] ?? PracticeScopeProgress.empty;
      if (p.testsTotal > 0 && p.testsDone >= p.testsTotal) return 2;
      if (p.testsDone > 0) return 0;
      return 1;
    }

    final ordered = topics.keys.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        return nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
      });

    final subjectScope = PracticeScope.subject(subject);
    final subjectLabel =
        SubjectConstants.bySlug(subject)?.displayName ?? subject;

    final cards = <Widget>[
      _TopicCard(
        title: context.l10n.homeSubjectAllTests(subjectLabel),
        subject: subject,
        topicKey: null,
        progress: catalog.progressFor(subjectScope),
        next: nextPracticeTest(catalog.testsFor(subjectScope)),
        borderColor: borderColor,
        accent: accent,
        onOpen: (test) => openPracticeTest(
          context,
          ref,
          subject: subject,
          topic: null,
          title: subjectLabel,
          test: test,
          quickStart: true,
        ),
        onAllDone: () =>
            context.push('/subject/${Uri.encodeComponent(subject)}/tests'),
      ),
      for (final topic in ordered)
        _TopicCard(
          title: nameOf(topic),
          subject: subject,
          topicKey: topic,
          progress: progress[topic] ?? PracticeScopeProgress.empty,
          next: nextPracticeTest(topics[topic]!),
          borderColor: borderColor,
          accent: accent,
          onOpen: (test) => openPracticeTest(
            context,
            ref,
            subject: subject,
            topic: topic,
            title: nameOf(topic),
            test: test,
            quickStart: true,
          ),
          onAllDone: () => context.push(
            '/subject/${Uri.encodeComponent(subject)}/topic/${Uri.encodeComponent(topic)}/tests',
          ),
        ),
    ];

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: cards.length,
      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
      itemBuilder: (_, i) => cards[i],
    );
  }
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({
    required this.title,
    required this.subject,
    required this.topicKey,
    required this.progress,
    required this.next,
    required this.borderColor,
    required this.accent,
    required this.onOpen,
    required this.onAllDone,
  });

  static const double height = 196;
  static const double width = 184;

  final String title;
  final String subject;
  final String? topicKey;
  final PracticeScopeProgress progress;
  final PracticeTest? next;
  final Color borderColor;
  final Color accent;
  final Future<void> Function(PracticeTest test) onOpen;
  final VoidCallback onAllDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final fraction = progress.testsTotal <= 0
        ? 0.0
        : (progress.testsDone / progress.testsTotal).clamp(0.0, 1.0);
    final test = next;
    final action = test == null
        ? l10n.homeTopicAllDone
        : test.inProgressSessionId != null
        ? l10n.homeTopicResume(test.number)
        : l10n.homeTopicNextTest(test.number);
    final iconColor = isDark
        ? Color.lerp(accent, AppColors.onPrimary, 0.35)!
        : accent;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () {
          if (test == null) {
            onAllDone();
          } else {
            unawaited(onOpen(test));
          }
        },
        child: Ink(
          width: width,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: borderColor, width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 76,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withValues(alpha: isDark ? 0.22 : 0.11),
                      accent.withValues(alpha: isDark ? 0.10 : 0.04),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: topicKey == null
                    ? SubjectIcon(
                        subjectSlug: subject,
                        color: iconColor,
                        size: 56,
                      )
                    : TopicIcon(
                        topicKey: topicKey!,
                        color: iconColor,
                        fallbackIcon: practiceTopicVisual(
                          topicKey!,
                          isDark: isDark,
                        ).icon,
                        size: 56,
                      ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label().copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 4,
                        backgroundColor: isDark
                            ? AppColors.gray800
                            : AppColors.gray50,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        Text(
                          l10n.practiceTestsProgress(
                            progress.testsDone,
                            progress.testsTotal,
                          ),
                          maxLines: 1,
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Flexible(
                          child: Text(
                            action,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.labelSm().copyWith(
                              color: test == null ? AppColors.correct : accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          test == null
                              ? Icons.check_rounded
                              : Icons.arrow_forward_rounded,
                          size: 14,
                          color: test == null ? AppColors.correct : accent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicRowSkeleton extends StatelessWidget {
  const _TopicRowSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: 3,
      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
      itemBuilder: (_, _) => Container(
        width: _TopicCard.width,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
    );
  }
}

class _MeasureContinueHeight extends StatefulWidget {
  const _MeasureContinueHeight({required this.onChange, required this.child});

  final ValueChanged<double> onChange;
  final Widget child;

  @override
  State<_MeasureContinueHeight> createState() => _MeasureContinueHeightState();
}

class _MeasureContinueHeightState extends State<_MeasureContinueHeight> {
  double? _oldHeight;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = context.size?.height;
      if (height == null || height <= 0 || height == _oldHeight) return;
      _oldHeight = height;
      widget.onChange(height);
    });
    return widget.child;
  }
}
