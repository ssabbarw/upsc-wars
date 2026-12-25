import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/prefs_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../home/domain/daily_streak_service.dart';
import '../domain/daily_ca_schedule.dart';
import '../domain/daily_ca_streak_week.dart';
import '../../../l10n/l10n.dart';

/// Home streak for this week. Pre-cutover Sundays are rest days.
class DailyCaStreakCard extends ConsumerWidget {
  const DailyCaStreakCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final prefs = ref.watch(prefsServiceProvider).asData?.value;
    final now = DailyCaSchedule.nowIst();
    final streak = prefs == null
        ? 0
        : DailyStreakService.visibleStreak(prefs: prefs, now: now);
    final closed =
        prefs != null && DailyStreakService.closedToday(prefs: prefs, now: now);
    final active = prefs == null
        ? const <String>{}
        : DailyCaStreakWeek.activeDates(
            streak: streak,
            lastActiveIso: prefs.lastActiveDate,
            graceIsos: prefs.streakGraceUsedDates,
          );

    final title = streak <= 0
        ? context.l10n.dcaStreakStartTitle
        : context.l10n.dcaStreakCount(streak);
    final restDay = !DailyCaSchedule.isQuizMorning(
      DailyCaSchedule.dateOnly(now),
    );
    final body = restDay && !closed
        ? context.l10n.dcaNoPaperToday
        : streak <= 0
        ? context.l10n.dcaStreakStartBody
        : closed
        ? context.l10n.dcaStreakKept
        : context.l10n.dcaStreakExtend(streak + 1);

    final monday = DailyCaStreakWeek.mondayOf(now);
    final todayIso = DailyCaStreakWeek.iso(now);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('🔥', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 6),
            Text(
              context.l10n.dcaStreakHeading,
              style: AppTextStyles.label().copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: AppTextStyles.label().copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: _WeekDot(
                          day: monday.add(Duration(days: i)),
                          todayIso: todayIso,
                          active: active,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WeekDot extends StatelessWidget {
  const _WeekDot({
    required this.day,
    required this.todayIso,
    required this.active,
  });

  final DateTime day;
  final String todayIso;
  final Set<String> active;

  @override
  Widget build(BuildContext context) {
    final iso = DailyCaStreakWeek.iso(day);
    final sunday = !DailyCaSchedule.isQuizMorning(day);
    final today = iso == todayIso;
    final future = iso.compareTo(todayIso) > 0;
    final done = !sunday && active.contains(iso) && !future;
    final label = DateFormat('EEE').format(day);
    final scheme = Theme.of(context).colorScheme;

    final Widget mark;
    if (sunday) {
      mark = const Opacity(
        opacity: 0.35,
        child: Text('🔥', style: TextStyle(fontSize: 14)),
      );
    } else if (done) {
      mark = Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
      );
    } else if (today) {
      mark = Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.primary, width: 1.5),
        ),
        child: const Text('🔥', style: TextStyle(fontSize: 13)),
      );
    } else {
      mark = Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: scheme.outlineVariant),
        ),
      );
    }

    return Column(
      children: [
        mark,
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption().copyWith(
            fontSize: 10,
            color: scheme.onSurfaceVariant,
            fontWeight: today ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
