import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

class QuestionBankLoadingScreen extends HookConsumerWidget {
  const QuestionBankLoadingScreen({super.key});

  static const _logoSize = 148.0;
  static const _ringSize = 188.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppColors.primaryDeep,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: _ringSize,
              height: _ringSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: _ringSize,
                    height: _ringSize,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: AppColors.correctTextDark,
                    ),
                  ),
                  Image(
                    image: AssetImage('assets/images/splash_logo.png'),
                    width: _logoSize,
                    height: _logoSize,
                    filterQuality: FilterQuality.high,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Welcome,\nPlease wait while we set up everything',
              textAlign: TextAlign.center,
              style: AppTextStyles.body().copyWith(
                color: AppColors.correctTextDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
