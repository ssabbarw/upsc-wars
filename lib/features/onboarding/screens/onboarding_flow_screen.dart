import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/activation_milestones.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/screen_flow_analytics.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/home_page_video_provider.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../shared/utils/explainer_video_cache.dart';
import '../../home/domain/demo_session_warmup.dart';
import '../../mini_games/shared/revision_games_theme.dart';
import '../widgets/onboarding_language_gate.dart';
import '../widgets/onboarding_load_screen.dart';
import '../widgets/onboarding_question_depth_page.dart';
import '../widgets/onboarding_scale.dart';
import '../widgets/onboarding_thesis_page.dart';

/// Horizontal pager step id for [OnboardingStepDurationEvent].
String _onboardingStepIdForIndex(int i) {
  return switch (i) {
    0 => 'thesis',
    1 => 'depth',
    _ => 'unknown',
  };
}

/// First-run onboarding: thesis → question depth.
/// Language first (bilingual), then the intro pages in that language.
class OnboardingFlowScreen extends HookConsumerWidget {
  const OnboardingFlowScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final languageReady = useState(false);
    final loadingAfterLanguage = useState(false);
    final isHindi = useState(false);

    if (loadingAfterLanguage.value) {
      return _OnboardingPostLanguageLoader(
        isHindi: isHindi.value,
        onVideoFlow: () async {
          final prefs = await ref.read(prefsServiceProvider.future);
          prefs.patternInterruptOnboardingSeen = true;
          prefs.postOnboardingHomeStepPending = true;
          ref.invalidate(prefsServiceProvider);
          if (!context.mounted) return;
          context.go('/');
        },
        onFullOnboarding: () {
          if (context.mounted) {
            loadingAfterLanguage.value = false;
            languageReady.value = true;
          }
        },
      );
    }

    if (!languageReady.value) {
      return OnboardingLanguageGate(
        onChosen: () => unawaited(() async {
          final prefs = await ref.read(prefsServiceProvider.future);
          isHindi.value = normalizeAppLanguage(prefs.language) == 'hi';
          loadingAfterLanguage.value = true;
        }()),
      );
    }
    return const _OnboardingPagesScreen();
  }
}

/// Shows the loader for 1.5s while the video and demo session start loading.
class _OnboardingPostLanguageLoader extends HookConsumerWidget {
  const _OnboardingPostLanguageLoader({
    required this.isHindi,
    required this.onVideoFlow,
    required this.onFullOnboarding,
  });

  final bool isHindi;
  final Future<void> Function() onVideoFlow;
  final VoidCallback onFullOnboarding;

  static const _minVisible = Duration(milliseconds: 1500);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useEffect(() {
      unawaited(() async {
        final started = DateTime.now();
        final container = ProviderScope.containerOf(context, listen: false);
        DemoSessionWarmup.start(() => DemoSessionWarmup.loadSession(container));

        final videoPayload = await ref.read(
          homePageVideoPayloadProvider.future,
        );
        if (videoPayload != null) {
          unawaited(
            logActivationMilestoneOnce(
              ref,
              ActivationMilestones.onboardingFlowCompleted,
            ),
          );
          final prefs = await ref.read(prefsServiceProvider.future);
          final url = videoPayload.primaryVideo.effectiveStreamUrl(
            isHindi: normalizeAppLanguage(prefs.language) == 'hi',
          );
          unawaited(ExplainerVideoCache.prewarm(url));
        }

        final elapsed = DateTime.now().difference(started);
        if (elapsed < _minVisible) {
          await Future<void>.delayed(_minVisible - elapsed);
        }
        if (!context.mounted) return;
        if (videoPayload != null) {
          await onVideoFlow();
        } else {
          onFullOnboarding();
        }
      }());
      return null;
    }, const []);

    return OnboardingLoadScreen(isHindi: isHindi);
  }
}

class _OnboardingPagesScreen extends HookConsumerWidget {
  const _OnboardingPagesScreen();

  static const int _pageCount = 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageController = usePageController();
    final page = useState(0);
    final pageEnteredAt = useRef(DateTime.now());
    final onboardingFlowStartedAt = useRef(DateTime.now());
    final onboardingFlowCompleted = useRef(false);
    final highestPageIndex = useRef(0);
    final lastPageIndex = useRef(0);

    final bottom = MediaQuery.paddingOf(context).bottom;
    final hPad = onb(context, 16);
    final showSkip = page.value < _pageCount - 1;

    Future<void> completeFlow({required String actionId}) async {
      ScreenFlow.logAction(
        ref,
        screenName: ScreenFlow.onboarding,
        actionId: actionId,
      );
      await _complete(
        ref,
        context,
        actionId: actionId,
        markFlowCompleted: () {
          onboardingFlowCompleted.value = true;
        },
        lastStepIndex: page.value,
        lastStepStartedAt: pageEnteredAt.value,
        onboardingFlowStartedAt: onboardingFlowStartedAt.value,
      );
    }

    void goToPage(int i) {
      pageController.animateToPage(
        i,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }

    useEffect(() {
      unawaited(Analytics.track(ref, const OnboardingFlowOpenedEvent()));
      final container = ProviderScope.containerOf(context, listen: false);
      DemoSessionWarmup.start(() => DemoSessionWarmup.loadSession(container));
      return null;
    }, const []);

    useEffect(() {
      return () {
        if (onboardingFlowCompleted.value) return;
        final ms = DateTime.now()
            .difference(onboardingFlowStartedAt.value)
            .inMilliseconds;
        if (ms < 0) return;
        unawaited(
          Analytics.track(
            ref,
            OnboardingExitedIncompleteEvent(
              highestStep: _onboardingStepIdForIndex(highestPageIndex.value),
              lastStep: _onboardingStepIdForIndex(lastPageIndex.value),
              elapsedMs: ms,
              reachedLastStep: highestPageIndex.value == _pageCount - 1,
            ),
          ),
        );
      };
    }, const []);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: RgColors.pageBg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isTablet ? 560 : double.infinity,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  onb(context, 10),
                  hPad,
                  bottom + onb(context, 10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopChrome(
                      index: page.value,
                      count: _pageCount,
                      showSkip: showSkip,
                      onSkip: () {
                        unawaited(completeFlow(actionId: 'onboarding_skipped'));
                      },
                    ),
                    SizedBox(height: onb(context, 14)),
                    Expanded(
                      child: PageView(
                        controller: pageController,
                        physics: const BouncingScrollPhysics(),
                        onPageChanged: (i) {
                          final from = page.value;

                          final ms = DateTime.now()
                              .difference(pageEnteredAt.value)
                              .inMilliseconds;
                          if (ms >= 0) {
                            unawaited(
                              Analytics.track(
                                ref,
                                OnboardingStepDurationEvent(
                                  step: _onboardingStepIdForIndex(from),
                                  durationMs: ms,
                                ),
                              ),
                            );
                          }
                          pageEnteredAt.value = DateTime.now();
                          page.value = i;
                          lastPageIndex.value = i;
                          if (i > highestPageIndex.value) {
                            highestPageIndex.value = i;
                          }
                        },
                        children: [
                          OnboardingThesisPage(
                            onContinue: () {
                              ScreenFlow.logAction(
                                ref,
                                screenName: ScreenFlow.onboarding,
                                actionId: 'thesis_continued',
                              );
                              goToPage(1);
                            },
                          ),
                          OnboardingQuestionDepthPage(
                            onContinue: () {
                              unawaited(
                                completeFlow(actionId: 'depth_get_started'),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _complete(
  WidgetRef ref,
  BuildContext context, {
  required String actionId,
  required void Function() markFlowCompleted,
  required int lastStepIndex,
  required DateTime lastStepStartedAt,
  required DateTime onboardingFlowStartedAt,
}) async {
  markFlowCompleted();
  final ms = DateTime.now().difference(lastStepStartedAt).inMilliseconds;
  if (ms >= 0) {
    unawaited(
      Analytics.track(
        ref,
        OnboardingStepDurationEvent(
          step: _onboardingStepIdForIndex(lastStepIndex),
          durationMs: ms,
        ),
      ),
    );
  }
  final totalMs = DateTime.now()
      .difference(onboardingFlowStartedAt)
      .inMilliseconds;
  if (totalMs >= 0) {
    unawaited(
      Analytics.track(
        ref,
        OnboardingFlowCompletedEvent(totalDurationMs: totalMs),
      ),
    );
  }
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
}

class _TopChrome extends StatelessWidget {
  const _TopChrome({
    required this.index,
    required this.count,
    required this.showSkip,
    required this.onSkip,
  });

  final int index;
  final int count;
  final bool showSkip;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: List.generate(count, (i) {
              final on = i == index;
              final passed = i < index;
              return Padding(
                padding: EdgeInsets.only(right: onb(context, 5)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: onb(context, 6),
                  width: on
                      ? onb(context, 18)
                      : passed
                      ? onb(context, 10)
                      : onb(context, 6),
                  decoration: BoxDecoration(
                    color: on
                        ? RgColors.ink
                        : passed
                        ? RgColors.ink.withValues(alpha: 0.35)
                        : RgColors.border,
                    borderRadius: BorderRadius.circular(onb(context, 4)),
                  ),
                ),
              );
            }),
          ),
        ),
        if (showSkip)
          TextButton(
            onPressed: onSkip,
            style: TextButton.styleFrom(
              foregroundColor: RgColors.muted,
              padding: EdgeInsets.symmetric(horizontal: onb(context, 8)),
              minimumSize: Size(onb(context, 44), onb(context, 32)),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'SKIP',
              style: RgText.mono(
                size: onb(context, 10),
                letterSpacingEm: 0.05,
                color: RgColors.muted,
              ),
            ),
          ),
      ],
    );
  }
}
