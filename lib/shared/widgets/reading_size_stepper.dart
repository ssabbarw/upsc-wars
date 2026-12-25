import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/reading_font_scale.dart';
import '../../l10n/l10n.dart';

/// Five discrete reading-size steps: Small → Extra large.
class ReadingSizeStepper extends StatelessWidget {
  const ReadingSizeStepper({
    super.key,
    required this.index,
    required this.onChanged,
  });

  final int index;
  final ValueChanged<int> onChanged;

  static const _letterSizes = <double>[13, 15, 17, 20, 23];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final last = ReadingFontScale.steps.length - 1;
    final selected = index.clamp(0, last);

    return Column(
      children: [
        SizedBox(
          height: 28,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    for (var i = 0; i < last; i++)
                      Expanded(
                        child: Container(
                          height: 3,
                          color: i < selected
                              ? AppColors.purple
                              : (isDark
                                    ? AppColors.borderDark
                                    : AppColors.borderLight),
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i <= last; i++)
                    Expanded(
                      child: Center(
                        child: _StepDot(
                          selected: i == selected,
                          filled: i <= selected,
                          onTap: () => _select(i),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i <= last; i++)
              Expanded(
                child: _StepChoice(
                  letterSize: _letterSizes[i],
                  label: readingSizeStepLabel(context, i),
                  selected: i == selected,
                  onTap: () => _select(i),
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _select(int next) {
    if (next == index) return;
    onChanged(next);
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.selected,
    required this.filled,
    required this.onTap,
  });

  final bool selected;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = selected ? 16.0 : 12.0;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled
                  ? AppColors.purple
                  : (isDark
                        ? AppColors.surfaceTertiaryDark
                        : AppColors.surfacePrimaryLight),
              border: Border.all(
                color: filled
                    ? AppColors.purple
                    : (isDark ? AppColors.borderDark : AppColors.gray200),
                width: selected ? 0 : 1.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepChoice extends StatelessWidget {
  const _StepChoice({
    required this.letterSize,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final double letterSize;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = selected
        ? (isDark ? AppColors.purpleBgDark : AppColors.purpleBg)
        : AppColors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
            child: Column(
              children: [
                SizedBox(
                  height: 26,
                  child: Center(
                    child: Text(
                      'A',
                      style: AppTextStyles.label().copyWith(
                        fontSize: letterSize,
                        height: 1,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected
                            ? (isDark
                                  ? AppColors.purpleTextDark
                                  : AppColors.purpleText)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption().copyWith(
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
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

String readingSizeStepLabel(BuildContext context, int index) {
  final l10n = context.l10n;
  return switch (index) {
    0 => l10n.readingSizeSmall,
    1 => l10n.readingSizeDefault,
    2 => l10n.readingSizeMedium,
    3 => l10n.readingSizeLarge,
    _ => l10n.readingSizeExtraLarge,
  };
}
