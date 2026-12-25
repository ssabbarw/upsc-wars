import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../domain/practice_scope.dart';

/// Compact grid card for one numbered practice test.
class PracticeTestCard extends StatelessWidget {
  const PracticeTestCard({
    super.key,
    required this.test,
    required this.highlighted,
    required this.borderColor,
    required this.accent,
    required this.onOpen,
  });

  final PracticeTest test;
  final bool highlighted;
  final Color borderColor;
  final Color accent;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final done = test.isDone;
    final inProgress = !done && test.inProgressSessionId != null;
    final score = test.lastCompleted?.score;
    final total = test.lastCompleted?.questionCount ?? test.questionCount;

    final fill = highlighted
        ? accent.withValues(alpha: isDark ? 0.18 : 0.10)
        : scheme.surface;
    final outline = highlighted
        ? accent
        : done
        ? AppColors.correct.withValues(alpha: isDark ? 0.45 : 0.35)
        : borderColor;

    final statusLabel = done
        ? (score == null ? l10n.practiceLastScore : '$score / $total')
        : inProgress
        ? l10n.commonResume
        : l10n.practiceQuestionCount(test.questionCount);

    final statusColor = done
        ? (isDark ? AppColors.correctTextDark : AppColors.correctText)
        : (highlighted || inProgress)
        ? accent
        : scheme.onSurfaceVariant;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: outline, width: highlighted ? 1.2 : 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: done
                          ? (isDark
                                ? AppColors.correctBgDark
                                : AppColors.correctBg)
                          : accent.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: done
                        ? Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: isDark
                                ? AppColors.correctTextDark
                                : AppColors.correct,
                          )
                        : Text(
                            '${test.number}',
                            style: AppTextStyles.label().copyWith(
                              color: isDark
                                  ? Color.lerp(
                                      accent,
                                      AppColors.onPrimary,
                                      0.35,
                                    )!
                                  : accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  const Spacer(),
                  Icon(
                    done
                        ? Icons.replay_rounded
                        : inProgress
                        ? Icons.play_circle_outline_rounded
                        : Icons.chevron_right_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                l10n.practiceTestNumber(test.number),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label().copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption().copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
