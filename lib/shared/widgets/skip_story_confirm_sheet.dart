import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/layout/system_insets.dart';
import '../../core/providers/app_language_helpers.dart';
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

const _founderAvatarAsset = 'assets/images/dev_pic.jpeg';
const _founderName = 'Sachin Sabbarwal';

typedef _SkipStoryCopy = ({
  String title,
  String body,
  String helpLine,
  String watch,
  String skip,
});

_SkipStoryCopy _copyFor({required bool isHindi}) {
  if (isHindi) {
    return (
      title: 'UPSC Wars की सोच जानिए',
      body:
          'मैं एक ex-UPSC aspirant हूँ। साथी aspirants की सच्ची मदद करने '
          'की सोच के साथ मैंने यह ऐप बनाया है।',
      helpLine: 'जानिए UPSC Wars आपकी मदद कैसे करेगा।',
      watch: 'समझते हैं',
      skip: 'फिर कभी',
    );
  }
  return (
    title: 'Know the vision behind UPSC Wars',
    body:
        'I’m an ex-UPSC aspirant. I built this app with a vision to '
        'genuinely help fellow aspirants.',
    helpLine: 'Understand how UPSC Wars will help you.',
    watch: 'Let’s go',
    skip: 'Later sometime',
  );
}

class _SkipStoryConfirmSheet extends ConsumerWidget {
  const _SkipStoryConfirmSheet({required this.duration});

  final String duration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final copy = _copyFor(isHindi: watchAppLanguage(ref) == 'hi');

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
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.primary.withValues(
                          alpha: isDark ? 0.22 : 0.12,
                        ),
                      ),
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.35),
                          width: 2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Transform.scale(
                        scale: 1.12,
                        child: Image.asset(
                          _founderAvatarAsset,
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.person_rounded,
                            color: AppColors.primary,
                            size: 34,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _founderName,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.label().copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  copy.title,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.h2().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  copy.body,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  copy.helpLine,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.label().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(SkipStoryChoice.watch),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      copy.watch,
                      style: AppTextStyles.label().copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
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
                    copy.skip,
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
