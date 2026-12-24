import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/activation_milestones.dart';
import '../../../core/providers/prefs_provider.dart';
import '../widgets/onboarding_language_gate.dart';

/// First-run onboarding: single language-choice screen, then straight to Home.
class OnboardingFlowScreen extends ConsumerWidget {
  const OnboardingFlowScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OnboardingLanguageGate(
      onChosen: () => unawaited(() async {
        unawaited(
          logActivationMilestoneOnce(
            ref,
            ActivationMilestones.onboardingFlowCompleted,
          ),
        );
        final prefs = await ref.read(prefsServiceProvider.future);
        prefs.patternInterruptOnboardingSeen = true;
        prefs.postOnboardingHomeStepPending = true;
        ref.invalidate(prefsServiceProvider);
        if (!context.mounted) return;
        context.go('/');
      }()),
    );
  }
}
