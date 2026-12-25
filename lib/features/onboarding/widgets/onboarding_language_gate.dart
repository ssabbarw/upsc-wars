import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/app_language_helpers.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/free_app_flash_line.dart';
import '../../mini_games/shared/revision_games_theme.dart';
import 'onboarding_language_showcase.dart';

/// First screen of onboarding. Deliberately bilingual (it is shown before the
/// user has picked a language), so it does not use ARB strings.
///
/// One choice drives the whole app: menus, questions and explanations.
/// Tablets also get two phone mockups of the same question in both languages:
/// below the picker in portrait, to its left in landscape.
class OnboardingLanguageGate extends ConsumerWidget {
  const OnboardingLanguageGate({super.key, required this.onChosen});

  final VoidCallback onChosen;

  Future<void> _pick(BuildContext context, WidgetRef ref, String lang) async {
    await HapticFeedback.selectionClick();
    if (!context.mounted) return;
    await switchAppLanguage(context, ref, lang);
    onChosen();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTablet =
        MediaQuery.sizeOf(context).shortestSide >= AppBreakpoints.tablet;
    void onPick(String lang) => _pick(context, ref, lang);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: RgColors.pageBg,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: isTablet
                    ? _TabletLayout(onPick: onPick)
                    : _PhoneLayout(onPick: onPick),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: FreeAppFlashLine(alternateLanguages: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhoneLayout extends StatelessWidget {
  const _PhoneLayout({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          _LanguagePicker(isTablet: false, onPick: onPick),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}

class _TabletLayout extends StatelessWidget {
  const _TabletLayout({required this.onPick});

  static const double _pad = 40;
  static const double _pickerMaxW = 460;

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = constraints.maxWidth > constraints.maxHeight;
        final picker = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _pickerMaxW),
          child: _LanguagePicker(isTablet: true, onPick: onPick),
        );

        if (landscape) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(_pad, _pad, _pad, AppSpacing.md),
            child: Row(
              children: [
                const Expanded(flex: 11, child: OnboardingLanguageShowcase()),
                const SizedBox(width: _pad),
                Expanded(
                  flex: 9,
                  child: Center(child: SingleChildScrollView(child: picker)),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            _pad,
            _pad * 1.5,
            _pad,
            AppSpacing.md,
          ),
          child: Column(
            children: [
              Center(child: picker),
              const SizedBox(height: _pad * 1.25),
              const Expanded(child: OnboardingLanguageShowcase()),
            ],
          ),
        );
      },
    );
  }
}

class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker({required this.isTablet, required this.onPick});

  final bool isTablet;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          Icons.translate_rounded,
          size: isTablet ? 52 : 44,
          color: AppColors.primaryDark,
        ),
        SizedBox(height: isTablet ? AppSpacing.xl : AppSpacing.lg),
        Text(
          'Choose your language',
          textAlign: TextAlign.center,
          style: AppTextStyles.h1().copyWith(
            fontSize: isTablet ? 28 : null,
            fontWeight: FontWeight.w800,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'अपनी भाषा चुनिए',
          textAlign: TextAlign.center,
          style: AppTextStyles.h2().copyWith(
            fontSize: isTablet ? 22 : null,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'App, questions and explanations will all use it.\n'
          'ऐप, सवाल और explanation सब इसी भाषा में होंगे।',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySm().copyWith(
            fontSize: isTablet ? 15 : null,
            color: Colors.black54,
            height: 1.4,
          ),
        ),
        SizedBox(height: isTablet ? AppSpacing.xxl : AppSpacing.xl),
        _LanguageButton(
          title: 'English',
          subtitle: 'Continue in English',
          isTablet: isTablet,
          onTap: () => onPick('en'),
        ),
        SizedBox(height: isTablet ? AppSpacing.lg : AppSpacing.md),
        _LanguageButton(
          title: 'हिन्दी',
          subtitle: 'हिन्दी में जारी रखें',
          isTablet: isTablet,
          onTap: () => onPick('hi'),
        ),
        SizedBox(height: isTablet ? AppSpacing.lg : AppSpacing.md),
        Text(
          'You can change this anytime in Settings.\n'
          'आप इसे कभी भी Settings में बदल सकते हैं।',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption().copyWith(
            fontSize: isTablet ? 13 : null,
            color: Colors.black45,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _LanguageButton extends StatelessWidget {
  const _LanguageButton({
    required this.title,
    required this.subtitle,
    required this.isTablet,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isTablet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pad = isTablet ? AppSpacing.xl : AppSpacing.lg;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.h2().copyWith(
                        fontSize: isTablet ? 20 : null,
                        fontWeight: FontWeight.w800,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTextStyles.bodySm().copyWith(
                        fontSize: isTablet ? 15 : null,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: Colors.black45),
            ],
          ),
        ),
      ),
    );
  }
}
