import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../mini_games/shared/revision_games_theme.dart';

/// Brief post-language pause while the question bank and explainer video warm up.
class OnboardingLoadScreen extends StatelessWidget {
  const OnboardingLoadScreen({super.key, required this.isHindi});

  final bool isHindi;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: RgColors.pageBg,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: RgColors.tealDeep,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    isHindi
                        ? 'कृपया प्रतीक्षा करें,\nहम question bank लोड कर रहे हैं..'
                        : 'Please wait,\nLoading the question bank..',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body().copyWith(
                      color: RgColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
