import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../domain/start_home_pyq_test.dart';

/// Home hero: one tap opens the first 10 solved 2025 PYQs in review.
class PyqHomeHeroCard extends HookConsumerWidget {
  const PyqHomeHeroCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.primaryDeep : AppColors.primaryDark;
    final ctaBg = isDark ? AppColors.infoBgDark : AppColors.infoText;
    final muted = AppColors.onPrimary.withValues(alpha: 0.78);
    final launching = useState(false);

    Future<void> start() async {
      if (launching.value) return;
      launching.value = true;
      try {
        await startHomePyqTest(context: context, ref: ref);
      } finally {
        if (context.mounted) launching.value = false;
      }
    }

    final titleStyle = AppTextStyles.h1().copyWith(
      color: AppColors.onPrimary,
      fontWeight: FontWeight.w800,
      fontSize: 22,
      height: 1.2,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final fill = constraints.hasBoundedHeight;
        return Container(
          width: double.infinity,
          height: fill ? constraints.maxHeight : null,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Column(
            mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 22,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.homePyqHeroEyebrow,
                    style: AppTextStyles.caption().copyWith(
                      color: AppColors.summaryOrange,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _PyqHeroTitle(title: l10n.homePyqHeroTitle, style: titleStyle),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.homePyqHeroBody,
                style: AppTextStyles.bodySm().copyWith(
                  color: muted,
                  height: 1.45,
                ),
              ),
              if (fill)
                const Spacer()
              else
                const SizedBox(height: AppSpacing.lg),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: launching.value ? null : () => unawaited(start()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ctaBg,
                    foregroundColor: AppColors.onPrimary,
                    disabledBackgroundColor: ctaBg.withValues(alpha: 0.6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  child: launching.value
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.onPrimary,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                l10n.homePyqHeroCta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.label().copyWith(
                                  color: AppColors.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            const Icon(Icons.arrow_forward_rounded, size: 16),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.homePyqHeroFooter,
                textAlign: TextAlign.center,
                style: AppTextStyles.caption().copyWith(color: muted),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PyqHeroTitle extends StatelessWidget {
  const _PyqHeroTitle({required this.title, required this.style});

  final String title;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    const phrase = 'pyq';
    final index = title.toLowerCase().indexOf(phrase);
    if (index < 0) return Text(title, style: style);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: title.substring(0, index)),
          TextSpan(
            text: title.substring(index, index + phrase.length),
            style: style.copyWith(color: AppColors.summaryOrange),
          ),
          TextSpan(text: title.substring(index + phrase.length)),
        ],
      ),
    );
  }
}
