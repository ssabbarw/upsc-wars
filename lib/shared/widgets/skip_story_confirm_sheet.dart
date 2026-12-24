import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/layout/system_insets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import 'dismissible_modal_sheet.dart';

enum SkipStoryChoice { watch, hide }

/// Asked before hiding the "Understand UPSC Wars" video card from Home.
/// Null when the user backs out without choosing.
Future<SkipStoryChoice?> showSkipStoryConfirmSheet(
  BuildContext context, {
  String duration = '',
}) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<SkipStoryChoice>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        DismissOnScrimTap(child: _SkipStoryConfirmSheet(duration: duration)),
  );
}

class _SkipStoryConfirmSheet extends StatelessWidget {
  const _SkipStoryConfirmSheet({required this.duration});

  final String duration;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final length = duration.isNotEmpty ? 'just $duration' : 'under a minute';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sm,
        0,
        AppSpacing.sm,
        sheetBottomPadding(context, base: AppSpacing.sm),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.xxl,
              AppSpacing.xl,
              AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.6, end: 1),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.elasticOut,
                    builder: (context, s, child) =>
                        Transform.scale(scale: s, child: child),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.primary.withValues(
                          alpha: isDark ? 0.22 : 0.12,
                        ),
                      ),
                      child: const Icon(
                        Icons.auto_stories_rounded,
                        color: AppColors.primary,
                        size: 30,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Wait — there’s a story here',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.h2().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'We’d love to tell you the story behind why UPSC Wars '
                  'exists. It’s $length, and it’ll change how you use '
                  'the app.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Are you sure you want to skip it?',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.label().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(SkipStoryChoice.watch),
                    icon: const Icon(Icons.play_arrow_rounded, size: 24),
                    label: Text(
                      'Tell me the story',
                      style: AppTextStyles.label().copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop(SkipStoryChoice.hide),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onSurfaceVariant,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  child: Text(
                    'Skip anyway',
                    style: AppTextStyles.label().copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
