import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/config/feature_flags.dart';
import '../../../core/debug/upsc_wars_trace.dart';
import '../../../core/services/battle_messaging_service.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/analytics/activation_milestones.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/providers/analytics_provider.dart';
import '../../../core/analytics/screen_flow_analytics.dart';
import '../../../core/analytics/session_analytics_derive.dart';
import '../../../core/constants/pyq_constants.dart';
import '../../../core/constants/question_source_constants.dart';
import '../../../core/domain/entities/test_question.dart';
import '../../../core/domain/errors/app_errors.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/reading_font_scale.dart';
import '../../../shared/extensions/context_extensions.dart';
import '../../../shared/widgets/pyq_badge.dart';
import '../../../core/parsers/question_stem_formatter.dart';
import '../../../shared/widgets/question_stem_text.dart';
import '../../../shared/widgets/question_table_view.dart';
import '../../../shared/widgets/reading_font_resize_button.dart';
import '../../../shared/theme/dark_mode_toggle.dart';
import '../../../shared/widgets/debug_correct_answer_banner.dart';
import '../../../shared/widgets/dismissible_modal_sheet.dart';
import '../../../shared/widgets/selectable_copy_search_text.dart';
import '../../../shared/widgets/side_drawer_host.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/top_snack_bar.dart';
import '../../community/widgets/share_qotd_sheet.dart';
import '../../history/widgets/explanation_card.dart';
import '../../home/domain/create_get_started_session_use_case.dart';
import '../../home/providers/home_activation_journey_provider.dart';
import '../../practice_tests/domain/insight_improve.dart';
import '../../push_spot_test/push_spot_test_constants.dart';
import '../providers/test_session_provider.dart';
import '../providers/test_session_state.dart';
import '../widgets/exam_option_confidence_strip.dart';
import '../widgets/explanation_blink_button.dart';
import '../widgets/test_engine_question_shimmer.dart';
import '../../../l10n/l10n.dart';

void _openSessionResults(
  BuildContext context, {
  required String sessionId,
  required String? analyticsFeatureKey,
}) {
  final route = sessionResultsRouteForKey(sessionId, analyticsFeatureKey);
  if (isInsightImproveFeature(analyticsFeatureKey) && context.canPop()) {
    context.pushReplacement(route);
  } else {
    context.go(route);
  }
}

Future<void> _showTimeOverSheet(BuildContext context) async {
  final scheme = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return DismissOnScrimTap(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom: MediaQuery.paddingOf(ctx).bottom + AppSpacing.lg,
            ),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: isDark ? scheme.surfaceContainerHigh : scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                border: Border.all(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.testTimeOver,
                    style: AppTextStyles.h3().copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(context.l10n.testViewExplanation),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Future<void> _showDemoExplanationCoachSheet(
  BuildContext context, {
  required bool isCorrect,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return DismissOnScrimTap(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom: MediaQuery.paddingOf(ctx).bottom + AppSpacing.lg,
            ),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: isDark ? scheme.surfaceContainerHigh : scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                border: Border.all(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isCorrect
                        ? context.l10n.demoFeedbackCorrectTitle
                        : context.l10n.demoFeedbackWrongTitle,
                    style: AppTextStyles.h3().copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    isCorrect
                        ? context.l10n.testHintCorrect
                        : context.l10n.testHintWrong,
                    style: AppTextStyles.bodySm().copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(context.l10n.testShowExplanation),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

void _scrollToExplanation(GlobalKey key, {double alignment = 0.04}) {
  final target = key.currentContext;
  if (target == null) return;
  Scrollable.ensureVisible(
    target,
    alignment: alignment,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
  );
}

bool _isKeyOnScreen(GlobalKey key) {
  final ctx = key.currentContext;
  if (ctx == null) return false;
  final box = ctx.findRenderObject();
  if (box is! RenderBox || !box.hasSize || !box.attached) return false;
  final viewport = RenderAbstractViewport.maybeOf(box);
  if (viewport is RenderBox) {
    final viewBox = viewport as RenderBox;
    final top = box.localToGlobal(Offset.zero, ancestor: viewBox).dy;
    // Reached once the explanation start has entered or passed the viewport.
    return top < viewBox.size.height;
  }
  final top = box.localToGlobal(Offset.zero).dy;
  return top < MediaQuery.sizeOf(ctx).height;
}

Future<void> _remindDemoScrollToExplanation({
  required BuildContext context,
  required GlobalKey key,
  required bool Function() isCancelled,
}) async {
  const wait = Duration(seconds: 2);
  while (!isCancelled() && context.mounted) {
    await Future<void>.delayed(wait);
    if (isCancelled() || !context.mounted) return;
    if (_isKeyOnScreen(key)) return;
    final landscape = AppBreakpoints.isLandscapeTablet(
      MediaQuery.sizeOf(context),
    );
    AppToast.showText(
      context,
      context.l10n.testScrollBelowForExplanation,
      duration: wait,
      top: false,
      // Portrait keeps Prev / Next under the question, so lift the toast.
      bottomMargin: landscape ? 12 : 88,
    );
  }
}

class TestEngineScreen extends HookConsumerWidget {
  const TestEngineScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(testSessionProvider(sessionId).notifier);
    final sessionMeta = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final s = a.asData?.value.session;
        if (s == null) return null;
        return (s.mode, s.analyticsFeatureKey);
      }),
    );
    final mode = sessionMeta?.$1;
    final isDemo =
        sessionMeta?.$2 == CreateGetStartedSessionUseCase.analyticsKey;

    void leaveToHome({required String actionId, required String actionKind}) {
      ScreenFlow.logAction(
        ref,
        screenName: ScreenFlow.testSession,
        actionId: actionId,
        actionKind: actionKind,
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (isDemo) {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                context.l10n.testLeaveDemoTitle,
                style: AppTextStyles.h3(),
              ),
              content: Text(
                context.l10n.testLeaveDemoBody,
                style: AppTextStyles.bodyMd(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(context.l10n.commonCancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(context.l10n.testLeave),
                ),
              ],
            ),
          );
          if (confirmed == true && context.mounted) {
            ref.invalidate(homeActivationJourneyProvider);
            leaveToHome(
              actionId: 'demo_leave_after_dialog',
              actionKind: 'back',
            );
          }
          return;
        }
        final isDiscard = mode == 'exam';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              isDiscard
                  ? context.l10n.testGoBackTitle
                  : context.l10n.testLeaveTestTitle,
              style: AppTextStyles.h3(),
            ),
            content: Text(
              isDiscard
                  ? context.l10n.testGoBackBody
                  : context.l10n.testLeaveTestBody,
              style: AppTextStyles.bodyMd(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.l10n.commonCancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  isDiscard ? context.l10n.testGoBack : context.l10n.testLeave,
                ),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          if (isDiscard) {
            await notifier.discardSession();
          } else if (mode != 'learning') {
            await notifier.markAbandoned();
          } else {
            await notifier.commitPendingOption();
          }
          if (context.mounted) {
            leaveToHome(actionId: 'leave_after_dialog', actionKind: 'back');
          }
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: !context.isLandscapeTablet,
          child: _TestEngineAsyncBody(sessionId: sessionId),
        ),
      ),
    );
  }
}

class _TestEngineAsyncBody extends HookConsumerWidget {
  const _TestEngineAsyncBody({required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(
      testSessionProvider(sessionId).select((a) => a.isLoading),
    );
    final err = ref.watch(
      testSessionProvider(sessionId).select((a) => a.hasError ? a.error : null),
    );
    final notifier = ref.read(testSessionProvider(sessionId).notifier);

    if (loading) {
      return const TestEngineQuestionShimmer();
    }
    if (err != null) {
      final isNotFound = err is SessionNotFoundException;
      final isNoQuestions = err is SessionHasNoQuestionsException;
      final msg = isNotFound
          ? context.l10n.testSessionNotFound
          : isNoQuestions
          ? context.l10n.commonSomethingWrong
          : context.l10n.testSessionLoadFailed;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(msg, style: AppTextStyles.body()),
              const SizedBox(height: AppSpacing.lg),
              if (!isNotFound && !isNoQuestions)
                OutlinedButton(
                  onPressed: notifier.reload,
                  child: Text(
                    context.l10n.commonRetry,
                    style: AppTextStyles.label(),
                  ),
                ),
              if (isNotFound || isNoQuestions) ...[
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  onPressed: () {
                    ScreenFlow.logAction(
                      ref,
                      screenName: ScreenFlow.testSession,
                      actionId: 'error_go_home',
                      actionKind: 'back',
                    );
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/');
                    }
                  },
                  child: Text('Home', style: AppTextStyles.label()),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return _TestEngineLoaded(sessionId: sessionId);
  }
}

class _TestEngineTimerTicker extends HookConsumerWidget {
  const _TestEngineTimerTicker({required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        if (v?.session == null) return false;
        if (v!.preStartPaused) return false;
        if (v.explanationVisible && v.session!.mode == 'learning') {
          return false;
        }
        return true;
      }),
    );

    useEffect(() {
      if (!run) return null;
      var autoSubmitDone = false;
      var learningTimeoutInFlight = false;
      Timer? timer;
      timer = Timer.periodic(const Duration(seconds: 1), (_) async {
        final notifier = ref.read(testSessionProvider(sessionId).notifier);
        notifier.tickSecond();
        final now = ref.read(testSessionProvider(sessionId)).asData?.value;
        final current = now?.session;
        if (now == null || current == null) return;

        if (current.mode == 'learning') {
          final q = current.questions[now.currentIndex];
          if (!now.explanationVisible &&
              now.learningRemainingSecs == 0 &&
              q.status != 'timed_out' &&
              !learningTimeoutInFlight) {
            learningTimeoutInFlight = true;
            try {
              await notifier.onLearningTimedOut();
              if (!context.mounted) return;
              final after = ref
                  .read(testSessionProvider(sessionId))
                  .asData
                  ?.value;
              final afterQ = after?.session?.questions[after.currentIndex];
              if (afterQ?.status == 'timed_out' &&
                  after?.explanationVisible != true) {
                await _showTimeOverSheet(context);
                if (context.mounted) {
                  ref
                      .read(testSessionProvider(sessionId).notifier)
                      .revealTimedOutExplanation();
                }
              }
            } finally {
              learningTimeoutInFlight = false;
            }
          }
        } else if (current.isTimed && current.timeLimitSecs != null) {
          final remain = current.timeLimitSecs! - now.totalElapsedSecs;
          if (remain <= 0 && !now.isSubmitting && !autoSubmitDone) {
            autoSubmitDone = true;
            await notifier.commitPendingOption();
            try {
              final submitted = await notifier.submit();
              if (context.mounted) {
                final featureKey = ref
                    .read(testSessionProvider(sessionId))
                    .asData
                    ?.value
                    .session
                    ?.analyticsFeatureKey;
                upscWarsTrace(
                  'TestEngine timer submit -> go '
                  '${sessionResultsRouteForKey(submitted, featureKey)}',
                );
                _openSessionResults(
                  context,
                  sessionId: submitted,
                  analyticsFeatureKey: featureKey,
                );
              }
            } catch (e, st) {
              autoSubmitDone = false;
              upscWarsTrace(
                'TestEngine timer submit FAILED sessionId=$sessionId',
                error: e,
                stackTrace: st,
              );
            }
          }
        }
      });
      return () => timer?.cancel();
    }, [run, sessionId]);

    return const SizedBox.shrink();
  }
}

class _TestEngineLoaded extends HookConsumerWidget {
  const _TestEngineLoaded({required this.sessionId});

  final String sessionId;

  static const String _kSingleQuestionTutorialKey =
      'share_single_question_tutorial';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(testSessionProvider(sessionId).notifier);
    final sessionForFx = ref.watch(
      testSessionProvider(sessionId).select((a) => a.asData?.value.session),
    );
    final prefs = ref.watch(prefsServiceProvider).asData?.value;
    final demoCoachesResetForVisit = useRef(false);
    final isDemoSession =
        sessionForFx?.analyticsFeatureKey ==
        CreateGetStartedSessionUseCase.analyticsKey;
    if (isDemoSession && prefs != null && !demoCoachesResetForVisit.value) {
      prefs.resetDemoCoachPrompts();
      demoCoachesResetForVisit.value = true;
    }
    final featureStartedSent = useRef(false);
    useEffect(() {
      final s = sessionForFx;
      if (s == null || featureStartedSent.value) return null;
      featureStartedSent.value = true;
      final labels = deriveSessionAnalyticsLabels(
        analyticsFeatureKey: s.analyticsFeatureKey,
        subject: s.subject,
      );
      unawaited(
        Analytics.track(
          ref,
          FeatureStartedEvent(
            featureName: labels.featureName,
            subject: s.subject,
            topic: s.topic,
            difficulty: null,
            source: labels.source,
          ),
        ),
      );
      unawaited(
        Analytics.track(
          ref,
          McqTestSessionStartedEvent(
            subject: s.subject,
            topic: s.topic,
            analyticsFeatureKey: s.analyticsFeatureKey,
          ),
        ),
      );
      unawaited(
        logActivationMilestoneOnce(
          ref,
          ActivationMilestones.firstMcqTestEntered,
        ),
      );
      if (s.analyticsFeatureKey !=
          CreateGetStartedSessionUseCase.analyticsKey) {
        unawaited(maybeLogPostDemoExplore(ref, surface: 'mcq_test'));
      }
      if (s.subject == 'revision' || s.subject == 'revision_quick') {
        unawaited(
          Analytics.track(
            ref,
            RevisionStartedEvent(
              questionsCount: s.questionCount,
              subject: s.subject,
            ),
          ),
        );
        unawaited(
          logActivationMilestoneOnce(
            ref,
            ActivationMilestones.firstRevisionTest,
          ),
        );
      }
      return null;
    }, [sessionForFx]);

    final sessionLanguage =
        ref.watch(
          testSessionProvider(
            sessionId,
          ).select((a) => a.asData?.value.session?.language),
        ) ??
        'en';
    final uiLanguage = watchAppLanguage(ref, fallback: sessionLanguage);
    final showBanner = ref.watch(
      testSessionProvider(
        sessionId,
      ).select((a) => a.asData?.value.showTimedExamResumeBanner ?? false),
    );

    final scheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = AppBreakpoints.isLandscapeTablet(size);

    final isSingleQuestionTutorial = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final s = a.asData?.value.session;
        if (s == null) return false;
        return s.mode == 'learning' &&
            s.questionCount == 1 &&
            (s.analyticsFeatureKey == _kSingleQuestionTutorialKey);
      }),
    );
    final paletteOpen = useState(false);
    useEffect(() {
      if (!isLandscape && paletteOpen.value) {
        paletteOpen.value = false;
      }
      return null;
    }, [isLandscape]);

    Future<void> openPalette() =>
        _showTestPaletteSheet(context, ref, sessionId);
    Future<void> confirmSubmit() => _confirmSubmit(context, ref, sessionId);
    Future<void> toggleBookmark() async {
      final marked = await notifier.toggleBookmark();
      if (!context.mounted) return;
      showTopSnackBar(
        context,
        content: Text(
          marked
              ? context.l10n.testBookmarked
              : context.l10n.testBookmarkRemoved,
          style: AppTextStyles.bodyMd().copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      );
    }

    final bottomBar = isSingleQuestionTutorial
        ? null
        : _BottomBar(
            sessionId: sessionId,
            onPrev: notifier.movePrev,
            onNext: notifier.moveNext,
            onSkip: notifier.skipQuestion,
            onSubmit: confirmSubmit,
            onBookmark: toggleBookmark,
          );

    final Widget header;
    if (isLandscape) {
      header = _TopBar(
        sessionId: sessionId,
        onBack: () => Navigator.of(context).maybePop(),
        middle: isSingleQuestionTutorial
            ? null
            : _ExamTopicLabel(sessionId: sessionId),
        trailing: isSingleQuestionTutorial
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _FlagButton(sessionId: sessionId),
                  const SizedBox(width: AppSpacing.sm),
                  _SubmitTestButton(onPressed: confirmSubmit),
                ],
              ),
      );
    } else {
      header = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TopBar(
            sessionId: sessionId,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          if (!isSingleQuestionTutorial)
            _ExamActionRow(
              sessionId: sessionId,
              singleRow: AppBreakpoints.isTabletSize(size),
              onPalette: openPalette,
              onSubmit: confirmSubmit,
            ),
        ],
      );
    }

    final content = Column(
      children: [
        _TestEngineTimerTicker(sessionId: sessionId),
        if (showBanner)
          Material(
            color: AppColors.transparent,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              color: scheme.surfaceContainerLow,
              child: Text(
                context.l10n.testTimerPausedNotice,
                style: AppTextStyles.caption().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        Material(
          color: scheme.surface,
          elevation: isDark ? 0 : 1,
          shadowColor: scheme.shadow.withValues(alpha: isDark ? 0.5 : 0.12),
          child: header,
        ),
        Expanded(
          child: _QuestionArea(
            sessionId: sessionId,
            uiLanguage: uiLanguage,
            onSelectOption: notifier.selectOption,
            twoColumn: isLandscape,
            optionsFooter: isLandscape ? bottomBar : null,
          ),
        ),
        if (!isLandscape) ?bottomBar,
      ],
    );

    if (!isLandscape) {
      return Padding(
        padding: AppBreakpoints.fullScreenHPadding(size.width),
        child: content,
      );
    }
    if (isSingleQuestionTutorial) return content;

    void hidePalette() {
      if (paletteOpen.value) paletteOpen.value = false;
    }

    return SideDrawerHost(
      open: paletteOpen.value,
      width: AppBreakpoints.dockedPaletteWidth,
      panel: _DockedPalette(
        sessionId: sessionId,
        onClose: hidePalette,
        onSubmit: () async {
          hidePalette();
          await confirmSubmit();
        },
      ),
      railWidth: AppBreakpoints.paletteStripWidth,
      rail: _PaletteStrip(
        sessionId: sessionId,
        onExpand: () => paletteOpen.value = true,
      ),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => hidePalette(),
        child: content,
      ),
    );
  }
}

({int attempted, int skipped, int flagged}) _paletteCounts(
  List<TestQuestion> questions,
) {
  final attempted = questions.where((q) => q.status != 'unattempted').length;
  return (
    attempted: attempted,
    skipped: questions.length - attempted,
    flagged: questions.where((q) => q.flagged).length,
  );
}

ButtonStyle _submitButtonStyle(ColorScheme scheme, bool isDark) =>
    ElevatedButton.styleFrom(
      backgroundColor: isDark ? scheme.errorContainer : AppColors.wrong,
      foregroundColor: isDark ? scheme.onErrorContainer : null,
    );

/// Submits the session and routes to results. [onSubmitted] runs after a
/// successful submit, before navigation (e.g. to close the confirming sheet).
Future<void> _submitAndOpenResults(
  BuildContext context,
  WidgetRef ref,
  String sessionId, {
  required String source,
  VoidCallback? onSubmitted,
}) async {
  try {
    final id = await ref.read(testSessionProvider(sessionId).notifier).submit();
    onSubmitted?.call();
    if (!context.mounted) return;
    final featureKey = ref
        .read(testSessionProvider(sessionId))
        .asData
        ?.value
        .session
        ?.analyticsFeatureKey;
    upscWarsTrace(
      'TestEngine $source submit -> go '
      '${sessionResultsRouteForKey(id, featureKey)}',
    );
    _openSessionResults(
      context,
      sessionId: id,
      analyticsFeatureKey: featureKey,
    );
  } catch (e, st) {
    upscWarsTrace('TestEngine $source submit FAILED', error: e, stackTrace: st);
  }
}

/// Phones confirm submit from the question grid sheet; tablets get a dialog.
Future<void> _confirmSubmit(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
) {
  if (context.isTabletDevice) {
    return _showSubmitDialog(context, ref, sessionId);
  }
  return _showTestPaletteSheet(context, ref, sessionId);
}

Future<void> _showSubmitDialog(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
) async {
  final session = ref
      .read(testSessionProvider(sessionId))
      .asData
      ?.value
      .session;
  if (session == null) return;
  final isDark = context.isDarkMode;
  final scheme = Theme.of(context).colorScheme;
  final counts = _paletteCounts(session.questions);
  var submitStarted = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        session.mode == 'exam'
            ? context.l10n.testSubmitTest
            : context.l10n.testSubmit,
        style: AppTextStyles.h3(),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _PaletteCounts(
          attempted: counts.attempted,
          skipped: counts.skipped,
          flagged: counts.flagged,
          isDark: isDark,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(context.l10n.testGoBack),
        ),
        ElevatedButton(
          onPressed: () async {
            if (submitStarted) return;
            submitStarted = true;
            await _submitAndOpenResults(
              context,
              ref,
              sessionId,
              source: 'dialog',
              onSubmitted: () {
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            );
          },
          style: _submitButtonStyle(scheme, isDark),
          child: Text(
            session.mode == 'exam'
                ? context.l10n.testSubmitTest
                : context.l10n.testSubmit,
          ),
        ),
      ],
    ),
  );
}

Future<void> _showTestPaletteSheet(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
) async {
  final async = ref.read(testSessionProvider(sessionId));
  final state = async.asData?.value;
  final notifier = ref.read(testSessionProvider(sessionId).notifier);
  if (state == null || state.session == null) return;
  final session = state.session!;
  final isDark = context.isDarkMode;
  final scheme = Theme.of(context).colorScheme;
  final counts = _paletteCounts(session.questions);
  var paletteSubmitStarted = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: AppColors.transparent,
    builder: (ctx) {
      final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
      final screenH = MediaQuery.of(ctx).size.height;
      return DismissOnScrimTap(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: screenH * 0.9),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? scheme.surfaceContainerHigh
                        : scheme.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    border: Border.all(
                      color: isDark
                          ? AppColors.borderDark
                          : AppColors.borderLight,
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.gray900.withValues(
                          alpha: isDark ? 0.45 : 0.14,
                        ),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Question Grid',
                          style: AppTextStyles.h3().copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          context.l10n.testGridHint,
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _PaletteLegend(isDark: isDark),
                      const SizedBox(height: AppSpacing.md),
                      Flexible(
                        fit: FlexFit.loose,
                        child: SingleChildScrollView(
                          child: _PaletteGrid(
                            questions: session.questions,
                            currentIndex: state.currentIndex,
                            isDark: isDark,
                            onTap: (i) {
                              Navigator.of(ctx).pop();
                              notifier.jumpToIndex(i);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _PaletteCounts(
                        attempted: counts.attempted,
                        skipped: counts.skipped,
                        flagged: counts.flagged,
                        isDark: isDark,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: Text(context.l10n.testGoBack),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                if (paletteSubmitStarted) return;
                                paletteSubmitStarted = true;
                                await _submitAndOpenResults(
                                  context,
                                  ref,
                                  sessionId,
                                  source: 'palette',
                                  onSubmitted: () {
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  },
                                );
                              },
                              style: _submitButtonStyle(scheme, isDark),
                              child: Text(
                                session.mode == 'exam'
                                    ? context.l10n.testSubmitTest
                                    : context.l10n.testSubmit,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PaletteLegend extends StatelessWidget {
  const _PaletteLegend({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        _LegendItem(
          label: context.l10n.testGridCurrent,
          bg: AppColors.primary,
          fg: AppColors.onPrimary,
        ),
        _LegendItem(
          label: context.l10n.testGridAttempted,
          bg: isDark ? AppColors.correctBgDark : AppColors.correctBg,
          fg: isDark ? AppColors.correctTextDark : AppColors.correctText,
        ),
        _LegendItem(
          label: context.l10n.testGridFlagged,
          bg: isDark ? AppColors.warningBgDark : AppColors.warningBg,
          fg: isDark ? AppColors.warningTextDark : AppColors.warningText,
        ),
        _LegendItem(
          label: context.l10n.testGridNotVisited,
          bg: scheme.surfaceContainerLow,
          fg: scheme.onSurfaceVariant,
        ),
      ],
    );
  }
}

class _PaletteGrid extends StatelessWidget {
  const _PaletteGrid({
    required this.questions,
    required this.currentIndex,
    required this.isDark,
    required this.onTap,
  });

  final List<TestQuestion> questions;
  final int currentIndex;
  final bool isDark;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (var i = 0; i < questions.length; i++)
          GestureDetector(
            onTap: () => onTap(i),
            child: _PaletteCell(
              index: i,
              currentIndex: currentIndex,
              q: questions[i],
              isDark: isDark,
            ),
          ),
      ],
    );
  }
}

class _PaletteCounts extends StatelessWidget {
  const _PaletteCounts({
    required this.attempted,
    required this.skipped,
    required this.flagged,
    required this.isDark,
  });

  final int attempted;
  final int skipped;
  final int flagged;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: borderColor, width: 0.6),
      ),
      child: Table(
        border: TableBorder.symmetric(
          inside: BorderSide(color: borderColor, width: 0.6),
        ),
        children: [
          TableRow(
            children: [
              _CountCell(
                label: context.l10n.testGridAttempted,
                value: '$attempted',
              ),
              _CountCell(
                label: context.l10n.testGridSkipped,
                value: '$skipped',
              ),
              _CountCell(
                label: context.l10n.testGridFlagged,
                value: '$flagged',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Landscape tablet: collapsed left strip showing the current question number,
/// a scrollable column of question numbers, and the open toggle.
class _PaletteStrip extends HookConsumerWidget {
  const _PaletteStrip({required this.sessionId, required this.onExpand});

  final String sessionId;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return null;
        return (s.questions, v.currentIndex);
      }),
    );
    if (snap == null) return const SizedBox.shrink();
    final (questions, currentIndex) = snap;
    final notifier = ref.read(testSessionProvider(sessionId).notifier);

    return Material(
      color: AppColors.transparent,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.md),
          Text(
            '${currentIndex + 1}/${questions.length}',
            style: AppTextStyles.caption().copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Divider(
            height: 1,
            thickness: 0.5,
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm,
                horizontal: AppSpacing.sm,
              ),
              itemCount: questions.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => notifier.jumpToIndex(i),
                child: _PaletteCell(
                  index: i,
                  currentIndex: currentIndex,
                  q: questions[i],
                  isDark: isDark,
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            thickness: 0.5,
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
          SideDrawerFooter(
            icon: Icons.chevron_right,
            tooltip: 'Question Grid',
            onPressed: onExpand,
          ),
        ],
      ),
    );
  }
}

/// Landscape tablet: question grid drawer, live-updating.
class _DockedPalette extends HookConsumerWidget {
  const _DockedPalette({
    required this.sessionId,
    required this.onClose,
    required this.onSubmit,
  });

  final String sessionId;
  final VoidCallback onClose;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return null;
        return (s.questions, v.currentIndex, s.mode, v.isSubmitting);
      }),
    );
    if (snap == null) return const SizedBox.shrink();
    final (questions, currentIndex, mode, isSubmitting) = snap;
    final counts = _paletteCounts(questions);

    return _PaletteDrawerFrame(
      onClose: onClose,
      title: 'Question Grid',
      submit: ElevatedButton(
        onPressed: isSubmitting ? null : onSubmit,
        style: _submitButtonStyle(scheme, isDark),
        child: Text(
          mode == 'exam'
              ? context.l10n.testSubmitTest
              : context.l10n.testSubmit,
        ),
      ),
      counts: _PaletteCounts(
        attempted: counts.attempted,
        skipped: counts.skipped,
        flagged: counts.flagged,
        isDark: isDark,
      ),
      legend: _PaletteLegend(isDark: isDark),
      grid: _PaletteGrid(
        questions: questions,
        currentIndex: currentIndex,
        isDark: isDark,
        onTap: (i) {
          onClose();
          ref.read(testSessionProvider(sessionId).notifier).jumpToIndex(i);
        },
      ),
      dividerColor: scheme.outlineVariant.withValues(alpha: 0.5),
    );
  }
}

/// Drawer layout: title, counts, legend, scrolling grid, then Submit above the
/// full-width close bar (mirrors the strip's footer).
class _PaletteDrawerFrame extends StatelessWidget {
  const _PaletteDrawerFrame({
    required this.onClose,
    required this.title,
    required this.submit,
    required this.counts,
    required this.legend,
    required this.grid,
    required this.dividerColor,
  });

  final VoidCallback onClose;
  final String title;
  final Widget submit;
  final Widget counts;
  final Widget legend;
  final Widget grid;
  final Color dividerColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: AppTextStyles.h3().copyWith(color: scheme.onSurface),
              ),
              const SizedBox(height: AppSpacing.md),
              counts,
              const SizedBox(height: AppSpacing.md),
              legend,
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: grid,
          ),
        ),
        Divider(height: 1, thickness: 0.5, color: dividerColor),
        SideDrawerFooter(
          icon: Icons.chevron_left,
          tooltip: context.l10n.testGoBack,
          onPressed: onClose,
          submit: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: submit,
          ),
        ),
      ],
    );
  }
}

class _CountCell extends HookConsumerWidget {
  const _CountCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        children: [
          Text(
            label,
            style: AppTextStyles.caption().copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: AppTextStyles.label().copyWith(color: scheme.onSurface),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends HookConsumerWidget {
  const _LegendItem({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final swatch = Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        child: Text(
          '•',
          style: AppTextStyles.caption().copyWith(color: fg, height: 1),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: AppTextStyles.caption().copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TopBar extends HookConsumerWidget {
  const _TopBar({
    required this.sessionId,
    required this.onBack,
    this.middle,
    this.trailing,
  });

  final String sessionId;
  final VoidCallback onBack;

  /// Fills the space between the question counter and the actions.
  final Widget? middle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return null;
        final i = v.currentIndex;
        if (i < 0 || i >= s.questions.length) return null;
        final timed =
            s.isTimed && (s.mode != 'exam' || s.timeLimitSecs != null);
        return (v.currentIndex, s.questions.length, timed);
      }),
    );

    if (snap == null) return const SizedBox.shrink();

    final (currentIndex, qLen, isTimed) = snap;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: context.l10n.commonBack,
            onPressed: onBack,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            context.l10n.testQuestionOfTotal(currentIndex + 1, qLen),
            style: AppTextStyles.label().copyWith(color: scheme.onSurface),
          ),
          if (middle != null) ...[
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: middle!),
            const SizedBox(width: AppSpacing.md),
          ] else
            const Spacer(),
          if (isTimed) ...[
            _TopBarTimerLabel(sessionId: sessionId),
            const SizedBox(width: AppSpacing.sm),
          ],
          const ReadingFontResizeButton(),
          const SizedBox(width: AppSpacing.xs),
          const _TopBarDarkModeToggle(),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class _FlagButton extends HookConsumerWidget {
  const _FlagButton({required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final flagged = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return false;
        final i = v.currentIndex;
        if (i < 0 || i >= s.questions.length) return false;
        return s.questions[i].flagged;
      }),
    );

    return OutlinedButton(
      onPressed: () async {
        final marked = await ref
            .read(testSessionProvider(sessionId).notifier)
            .toggleFlag();
        if (!context.mounted || !marked) return;
        showTopSnackBar(
          context,
          content: Text(
            context.l10n.testMarkedForReview,
            style: AppTextStyles.bodyMd().copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        );
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        backgroundColor: flagged
            ? (context.isDarkMode
                  ? AppColors.warningBgDark
                  : AppColors.warningBg)
            : null,
        side: BorderSide(
          color: flagged
              ? AppColors.warning
              : (context.isDarkMode
                    ? AppColors.borderDark
                    : AppColors.borderLight),
        ),
      ),
      child: Icon(
        flagged ? Icons.flag : Icons.outlined_flag,
        size: 18,
        color: flagged ? AppColors.warning : scheme.onSurfaceVariant,
      ),
    );
  }
}

class _TopBarDarkModeToggle extends HookConsumerWidget {
  const _TopBarDarkModeToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    return InkWell(
      onTap: () async {
        await setDarkModeEnabled(ref: ref, darkModeEnabled: !isDark);
      },
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Icon(
          isDark ? Icons.dark_mode : Icons.light_mode,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TopBarTimerLabel extends HookConsumerWidget {
  const _TopBarTimerLabel({required this.sessionId});

  final String sessionId;

  static String _mmss(int total) {
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final t = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return null;
        if (!s.isTimed) return null;
        if (s.mode == 'exam') {
          if (s.timeLimitSecs == null) return null;
          final remain = (s.timeLimitSecs! - v.totalElapsedSecs).clamp(
            0,
            1 << 30,
          );
          return ('et', remain, remain <= 300, v.currentIndex, false);
        }
        if (v.learningRemainingSecs < 0) return null;
        return (
          'l',
          v.learningRemainingSecs,
          false,
          v.currentIndex,
          v.explanationVisible,
        );
      }),
    );

    final pulseController = useAnimationController(
      duration: const Duration(milliseconds: 1100),
    );
    final pulseScale = useMemoized(
      () => TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween(
            begin: 1.0,
            end: 1.35,
          ).chain(CurveTween(curve: Curves.easeOut)),
          weight: 25,
        ),
        TweenSequenceItem(
          tween: Tween(
            begin: 1.35,
            end: 1.0,
          ).chain(CurveTween(curve: Curves.easeIn)),
          weight: 25,
        ),
        TweenSequenceItem(
          tween: Tween(
            begin: 1.0,
            end: 1.25,
          ).chain(CurveTween(curve: Curves.easeOut)),
          weight: 25,
        ),
        TweenSequenceItem(
          tween: Tween(
            begin: 1.25,
            end: 1.0,
          ).chain(CurveTween(curve: Curves.easeIn)),
          weight: 25,
        ),
      ]).animate(pulseController),
      [pulseController],
    );

    final learningLeft = t != null && t.$1 == 'l' ? t.$2 : null;
    final explanationVisible = t?.$5 == true;
    final timerLive =
        learningLeft != null && learningLeft > 0 && !explanationVisible;
    final urgentFlash = timerLive && learningLeft <= 10;
    final warnFlash = timerLive && learningLeft == 15;
    final currentIndex = t?.$4;
    useEffect(() {
      if (timerLive) pulseController.forward(from: 0);
      return null;
    }, [currentIndex, timerLive]);

    useEffect(() {
      if (!timerLive) {
        if (pulseController.isAnimating) {
          pulseController.stop();
          pulseController.value = 0;
        }
        return null;
      }
      if (urgentFlash) {
        pulseController.repeat();
        return () {
          pulseController.stop();
          pulseController.value = 0;
        };
      }
      if (warnFlash) {
        pulseController.forward(from: 0);
      }
      return null;
    }, [urgentFlash, warnFlash, timerLive]);

    if (t == null) return const SizedBox.shrink();

    String rightLabel;
    Color rightColor;

    switch (t.$1) {
      case 'et':
        rightLabel = _mmss(t.$2);
        rightColor = t.$3 == true ? AppColors.wrong : scheme.onSurface;
      case 'l':
        final left = t.$2;
        rightLabel = _mmss(left);
        if (left > 30) {
          rightColor = AppColors.correct;
        } else if (left >= 10) {
          rightColor = AppColors.warning;
        } else {
          rightColor = AppColors.wrong;
        }
      default:
        rightLabel = '00:00';
        rightColor = scheme.onSurface;
    }

    return ScaleTransition(
      scale: pulseScale,
      child: Text(
        rightLabel,
        style: AppTextStyles.label().copyWith(color: rightColor),
      ),
    );
  }
}

class _QuestionArea extends HookConsumerWidget {
  const _QuestionArea({
    required this.sessionId,
    required this.uiLanguage,
    required this.onSelectOption,
    this.twoColumn = false,
    this.optionsFooter,
  });

  final String sessionId;
  final String uiLanguage;
  final Future<void> Function(String option) onSelectOption;

  /// Question and options side by side (landscape tablet).
  final bool twoColumn;

  /// Pinned under the options column in [twoColumn] mode.
  final Widget? optionsFooter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return null;
        final i = v.currentIndex;
        if (i < 0 || i >= s.questions.length) return null;
        final q = s.questions[i];
        return (
          s.mode,
          v.explanationVisible,
          v.learningVerdict,
          q,
          s.analyticsFeatureKey,
          v.pendingSelectedOption,
          v.confidencePromptVisible,
          v.currentIndex,
          s.questions.length,
        );
      }),
    );

    if (snap == null) return const SizedBox.shrink();

    final (
      mode,
      explanationVisible,
      learningVerdict,
      question,
      featureKey,
      pendingOption,
      askingConfidence,
      currentIndex,
      questionCount,
    ) = snap;
    final isDemoDiagnostic =
        featureKey == CreateGetStartedSessionUseCase.analyticsKey;
    final isCurrentAffairs =
        question.sourceKind == QuestionSourceConstants.kindCurrentAffairs ||
        featureKey == QuestionSourceConstants.analyticsDailyCurrentAffairs ||
        featureKey ==
            QuestionSourceConstants.analyticsDailyCurrentAffairsRevise;
    final expandDeepDive = isDemoDiagnostic;
    final caExplanationOpenedUuids = useState(<String>{});
    final caExplanationExpanded = caExplanationOpenedUuids.value.contains(
      question.uuid,
    );
    final caPromptShownUuids = useRef(<String>{});
    final caSkipLoggedUuids = useRef(<String>{});
    final caPromptShownAtByUuid = useRef(<String, DateTime>{});
    final explanationKey = useMemoized(GlobalKey.new);
    final demoExplanationStartKey = useMemoized(GlobalKey.new);
    final caExplanationPromptKey = useMemoized(GlobalKey.new);
    final explanationScrollSeen =
        useRef<({String uuid, bool explanationVisible})?>(null);
    useEffect(() {
      final previous = explanationScrollSeen.value;
      explanationScrollSeen.value = (
        uuid: question.uuid,
        explanationVisible: explanationVisible,
      );
      if (mode != 'learning' || !explanationVisible) return null;
      // Daily CA keeps the explanation behind Show explanation. Count it
      // only after that tap, not when the question is merely attempted.
      if (!isCurrentAffairs) {
        unawaited(
          BattleMessagingService.noteExplanationSeen(
            questionUuid: question.uuid,
            source: 'learning_explanation',
          ),
        );
      }
      // Daily CA keeps the explanation behind Show explanation, so that
      // prompt owns the later scroll. Demo CA reveals with the answer.
      if (isCurrentAffairs && !isDemoDiagnostic) return null;
      // Autoscroll only when this question is answered in place. Prev/next
      // onto an already attempted question should stay at the top.
      final justRevealed =
          previous != null &&
          previous.uuid == question.uuid &&
          !previous.explanationVisible;
      if (!justRevealed) return null;
      var cancelled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(() async {
          Future<void> scrollDemoOrDefault() async {
            if (!isDemoDiagnostic) {
              _scrollToExplanation(explanationKey);
              return;
            }
            final prefs = await ref.read(prefsServiceProvider.future);
            if (cancelled || !context.mounted) return;
            if (prefs.demoExplanationAutoscrollCount < 3) {
              _scrollToExplanation(demoExplanationStartKey, alignment: 0.5);
              prefs.demoExplanationAutoscrollCount =
                  prefs.demoExplanationAutoscrollCount + 1;
              return;
            }
            await _remindDemoScrollToExplanation(
              context: context,
              key: demoExplanationStartKey,
              isCancelled: () => cancelled,
            );
          }

          final showCoach =
              justRevealed &&
              isDemoDiagnostic &&
              (learningVerdict == LearningVerdict.correct ||
                  learningVerdict == LearningVerdict.incorrect);
          if (showCoach) {
            final prefs = await ref.read(prefsServiceProvider.future);
            if (cancelled || !context.mounted) return;
            if (!prefs.demoExplanationCoachSeen) {
              await Future<void>.delayed(const Duration(milliseconds: 320));
              if (cancelled || !context.mounted) return;
              await _showDemoExplanationCoachSheet(
                context,
                isCorrect: learningVerdict == LearningVerdict.correct,
              );
              if (!cancelled) {
                prefs.demoExplanationCoachSeen = true;
              }
              if (cancelled || !context.mounted) return;
              await scrollDemoOrDefault();
              return;
            }
          }
          // Wait for the explanation switcher to finish laying out.
          await Future<void>.delayed(
            Duration(milliseconds: isDemoDiagnostic ? 220 : 80),
          );
          if (cancelled) return;
          await scrollDemoOrDefault();
        }());
      });
      return () => cancelled = true;
    }, [explanationVisible, question.uuid]);
    final caPromptScrollSeen =
        useRef<({String uuid, bool explanationVisible})?>(null);
    useEffect(() {
      final previous = caPromptScrollSeen.value;
      caPromptScrollSeen.value = (
        uuid: question.uuid,
        explanationVisible: explanationVisible,
      );
      if (mode != 'learning' ||
          !isCurrentAffairs ||
          isDemoDiagnostic ||
          !explanationVisible ||
          caExplanationExpanded) {
        return null;
      }
      // Scroll to Show explanation only on the answer that just revealed it.
      final justAttempted =
          previous != null &&
          previous.uuid == question.uuid &&
          !previous.explanationVisible;
      if (!justAttempted) return null;
      var cancelled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(() async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          if (cancelled) return;
          _scrollToExplanation(caExplanationPromptKey);
        }());
      });
      return () => cancelled = true;
    }, [explanationVisible, question.uuid, caExplanationExpanded]);
    final isHindi = uiLanguage == 'hi';
    final displayText = isHindi ? question.displayTextHi : question.displayText;
    final optionA = isHindi ? question.optionAHi : question.optionA;
    final optionB = isHindi ? question.optionBHi : question.optionB;
    final optionC = isHindi ? question.optionCHi : question.optionC;
    final optionD = isHindi ? question.optionDHi : question.optionD;
    final tableData = isHindi ? question.tableDataHi : question.tableData;
    final trimmedDisplayText = displayText.trim();

    Widget questionContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (question.isPyq) ...[
          PyqBadge(year: question.sourceYear),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (trimmedDisplayText.isNotEmpty && !question.hasTable)
          QuestionStemText(
            trimmedDisplayText,
            style: context.readingFont(
              AppTextStyles.question().copyWith(color: scheme.onSurface),
            ),
          ),
        if (question.hasTable && tableData != null) ...[
          SizedBox(
            height: trimmedDisplayText.isNotEmpty
                ? AppSpacing.sm
                : AppSpacing.xs,
          ),
          QuestionTableView(table: tableData),
        ],
      ],
    );

    final showCaExplanationCta =
        mode == 'learning' &&
        isCurrentAffairs &&
        !isDemoDiagnostic &&
        explanationVisible &&
        !caExplanationExpanded;

    void revealCaExplanation() {
      if (!caExplanationOpenedUuids.value.contains(question.uuid)) {
        caExplanationOpenedUuids.value = {
          ...caExplanationOpenedUuids.value,
          question.uuid,
        };
        final shownAt = caPromptShownAtByUuid.value[question.uuid];
        final dwellMs = shownAt == null
            ? 0
            : DateTime.now().difference(shownAt).inMilliseconds;
        unawaited(
          Analytics.track(
            ref,
            CaExplanationOpenedEvent(
              featureKey: featureKey ?? 'current_affairs',
              questionIndex: currentIndex + 1,
              questionCount: questionCount,
              dwellMs: dwellMs,
            ),
          ),
        );
        unawaited(
          logActivationMilestoneOnce(
            ref,
            ActivationMilestones.firstCaExplanationOpened,
          ),
        );
      }
      unawaited(
        BattleMessagingService.noteExplanationSeen(
          questionUuid: question.uuid,
          source: 'learning_explanation',
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToExplanation(explanationKey);
      });
    }

    useEffect(() {
      if (!showCaExplanationCta) return null;
      if (!caPromptShownUuids.value.add(question.uuid)) return null;
      caPromptShownAtByUuid.value[question.uuid] = DateTime.now();
      unawaited(
        Analytics.track(
          ref,
          CaExplanationPromptShownEvent(
            featureKey: featureKey ?? 'current_affairs',
            questionIndex: currentIndex + 1,
            questionCount: questionCount,
          ),
        ),
      );
      return null;
    }, [showCaExplanationCta, question.uuid]);

    useEffect(() {
      if (mode != 'learning' || !isCurrentAffairs) return null;
      final uuid = question.uuid;
      final index = currentIndex;
      final analytics = ref.read(analyticsServiceProvider);
      return () {
        if (!caPromptShownUuids.value.contains(uuid)) return;
        if (caExplanationOpenedUuids.value.contains(uuid)) return;
        if (!caSkipLoggedUuids.value.add(uuid)) return;
        final shownAt = caPromptShownAtByUuid.value[uuid];
        final dwellMs = shownAt == null
            ? 0
            : DateTime.now().difference(shownAt).inMilliseconds;
        unawaited(
          analytics.track(
            CaExplanationSkippedEvent(
              featureKey: featureKey ?? 'current_affairs',
              questionIndex: index + 1,
              questionCount: questionCount,
              dwellMs: dwellMs,
            ),
          ),
        );
      };
    }, [question.uuid, mode, isCurrentAffairs]);

    final explanationBlock = mode == 'learning'
        ? AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: !explanationVisible || showCaExplanationCta
                ? const SizedBox.shrink()
                : _ExplanationCard(
                    question: question,
                    uiLanguage: uiLanguage,
                    verdict: learningVerdict,
                    expandDeepDive: expandDeepDive,
                    showPostQotd:
                        FeatureFlags.qotd &&
                        FeatureFlags.qotdPosting &&
                        !isDemoDiagnostic,
                    analyticsSource: isDemoDiagnostic ? 'demo_test' : 'in_test',
                  ),
          )
        : null;
    final keyedExplanationBlock = explanationBlock == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isDemoDiagnostic)
                KeyedSubtree(
                  key: demoExplanationStartKey,
                  child: const SizedBox(width: double.infinity, height: 1),
                ),
              explanationBlock,
            ],
          );

    final isShortStem = QuestionStemFormatter.isShortStem(
      trimmedDisplayText,
      hasTable: question.hasTable,
    );
    final shortStemTwoCol = twoColumn && isShortStem;
    final optionRowInteractive =
        !shortStemTwoCol &&
        !(mode == 'learning' &&
            (explanationVisible || question.status == 'timed_out'));

    Widget optionDRow = _OptionRow(
      keyLabel: 'D',
      optionKey: 'd',
      optionText: optionD,
      visual: _optionVisual(
        mode,
        question,
        'd',
        explanationVisible,
        pendingOption,
      ),
      mode: mode,
      explanationVisible: explanationVisible,
      sessionId: sessionId,
      question: question,
      askConfidence:
          !shortStemTwoCol && askingConfidence && pendingOption == 'd',
      showConfidenceStrip: !shortStemTwoCol,
      showCaExplanationPrompt:
          !shortStemTwoCol &&
          showCaExplanationCta &&
          question.selectedOption?.toLowerCase() == 'd',
      caExplanationPromptKey: caExplanationPromptKey,
      onShowCaExplanation: revealCaExplanation,
      onTap: optionRowInteractive ? () => onSelectOption('d') : null,
    );

    Widget optionsOnly = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _OptionRow(
          keyLabel: 'A',
          optionKey: 'a',
          optionText: optionA,
          visual: _optionVisual(
            mode,
            question,
            'a',
            explanationVisible,
            pendingOption,
          ),
          mode: mode,
          explanationVisible: explanationVisible,
          sessionId: sessionId,
          question: question,
          askConfidence:
              !shortStemTwoCol && askingConfidence && pendingOption == 'a',
          showConfidenceStrip: !shortStemTwoCol,
          showCaExplanationPrompt:
              !shortStemTwoCol &&
              showCaExplanationCta &&
              question.selectedOption?.toLowerCase() == 'a',
          caExplanationPromptKey: caExplanationPromptKey,
          onShowCaExplanation: revealCaExplanation,
          onTap: optionRowInteractive ? () => onSelectOption('a') : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        _OptionRow(
          keyLabel: 'B',
          optionKey: 'b',
          optionText: optionB,
          visual: _optionVisual(
            mode,
            question,
            'b',
            explanationVisible,
            pendingOption,
          ),
          mode: mode,
          explanationVisible: explanationVisible,
          sessionId: sessionId,
          question: question,
          askConfidence:
              !shortStemTwoCol && askingConfidence && pendingOption == 'b',
          showConfidenceStrip: !shortStemTwoCol,
          showCaExplanationPrompt:
              !shortStemTwoCol &&
              showCaExplanationCta &&
              question.selectedOption?.toLowerCase() == 'b',
          caExplanationPromptKey: caExplanationPromptKey,
          onShowCaExplanation: revealCaExplanation,
          onTap: optionRowInteractive ? () => onSelectOption('b') : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        _OptionRow(
          keyLabel: 'C',
          optionKey: 'c',
          optionText: optionC,
          visual: _optionVisual(
            mode,
            question,
            'c',
            explanationVisible,
            pendingOption,
          ),
          mode: mode,
          explanationVisible: explanationVisible,
          sessionId: sessionId,
          question: question,
          askConfidence:
              !shortStemTwoCol && askingConfidence && pendingOption == 'c',
          showConfidenceStrip: !shortStemTwoCol,
          showCaExplanationPrompt:
              !shortStemTwoCol &&
              showCaExplanationCta &&
              question.selectedOption?.toLowerCase() == 'c',
          caExplanationPromptKey: caExplanationPromptKey,
          onShowCaExplanation: revealCaExplanation,
          onTap: optionRowInteractive ? () => onSelectOption('c') : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (shortStemTwoCol) ...[
          optionDRow,
          if (!explanationVisible) ...[
            const SizedBox(height: AppSpacing.sm),
            DebugCorrectAnswerBanner(question: question),
          ],
        ] else
          // Key last option + explanation together so auto-scroll keeps D and
          // the explanation start in view (instead of pinning only the body).
          KeyedSubtree(
            key: explanationKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                optionDRow,
                if (!explanationVisible) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DebugCorrectAnswerBanner(question: question),
                ],
                if (keyedExplanationBlock != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  keyedExplanationBlock,
                ],
              ],
            ),
          ),
      ],
    );

    if (twoColumn && isShortStem) {
      final locked =
          mode == 'learning' &&
          (explanationVisible || question.status == 'timed_out');
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 65,
            child: SingleChildScrollView(
              key: ValueKey('q-${question.uuid}'),
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  questionContent,
                  const SizedBox(height: AppSpacing.lg),
                  optionsOnly,
                ],
              ),
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 0.5,
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
          Expanded(
            flex: 35,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey('opt-${question.uuid}'),
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ShortStemOptionPad(
                          visualFor: (k) => _optionVisual(
                            mode,
                            question,
                            k,
                            explanationVisible,
                            pendingOption,
                          ),
                          onSelect: locked ? null : onSelectOption,
                          mode: mode,
                          explanationVisible: explanationVisible,
                          sessionId: sessionId,
                          question: question,
                          askConfidence:
                              askingConfidence && pendingOption != null,
                          showCaExplanationPrompt: showCaExplanationCta,
                          caExplanationPromptKey: caExplanationPromptKey,
                          onShowCaExplanation: revealCaExplanation,
                        ),
                        if (keyedExplanationBlock != null) ...[
                          const SizedBox(height: AppSpacing.lg),
                          KeyedSubtree(
                            key: explanationKey,
                            child: keyedExplanationBlock,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                ?optionsFooter,
              ],
            ),
          ),
        ],
      );
    }

    if (twoColumn) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 55,
            child: SingleChildScrollView(
              key: ValueKey('q-${question.uuid}'),
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: questionContent,
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 0.5,
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
          Expanded(
            flex: 45,
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey('opt-${question.uuid}'),
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: optionsOnly,
                  ),
                ),
                ?optionsFooter,
              ],
            ),
          ),
        ],
      );
    }
    return SingleChildScrollView(
      key: ValueKey(question.uuid),
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.readingMaxWidth,
          ),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                questionContent,
                const SizedBox(height: AppSpacing.lg),
                optionsOnly,
              ],
            ),
          ),
        ),
      ),
    );
  }

  _OptionVisual _optionVisual(
    String mode,
    TestQuestion q,
    String key,
    bool revealed,
    String? pendingOption,
  ) {
    final selected =
        q.selectedOption == key || (!revealed && pendingOption == key);
    final isCorrect = q.correctOption.toLowerCase() == key;

    if (mode == 'learning' && revealed) {
      if (q.status == 'timed_out') {
        if (isCorrect) return _OptionVisual.correct;
        return _OptionVisual.unselected;
      }
      if (isCorrect) return _OptionVisual.correct;
      if (selected && !isCorrect) return _OptionVisual.wrong;
      return _OptionVisual.unselected;
    }

    if (selected) return _OptionVisual.selected;
    return _OptionVisual.unselected;
  }
}

enum _OptionVisual { unselected, selected, correct, wrong }

/// Compact 2×2 A/B/C/D answer pad shown in the right pane for short stems
/// when options are placed below the stem in the left pane.
class _ShortStemOptionPad extends ConsumerWidget {
  const _ShortStemOptionPad({
    required this.visualFor,
    required this.onSelect,
    required this.mode,
    required this.explanationVisible,
    required this.sessionId,
    required this.question,
    this.askConfidence = false,
    this.showCaExplanationPrompt = false,
    this.caExplanationPromptKey,
    this.onShowCaExplanation,
  });

  final _OptionVisual Function(String key) visualFor;
  final ValueChanged<String>? onSelect;
  final String mode;
  final bool explanationVisible;
  final String sessionId;
  final TestQuestion question;
  final bool askConfidence;
  final bool showCaExplanationPrompt;
  final Key? caExplanationPromptKey;
  final VoidCallback? onShowCaExplanation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final prefs = ref.watch(prefsServiceProvider).value;

    final scored = question.status == 'correct' || question.status == 'wrong';
    final hasSelection = (question.selectedOption ?? '').isNotEmpty;
    final showLearningConfidence =
        mode == 'learning' && explanationVisible && scored && hasSelection;
    final showExamConfidence = mode == 'exam' && scored && hasSelection;
    final allowCaConfidence =
        ref.watch(
          testSessionProvider(sessionId).select(
            (a) =>
                a.asData?.value.session?.analyticsFeatureKey ==
                CreateGetStartedSessionUseCase.analyticsKey,
          ),
        ) ==
        true;
    final showConfidenceStrip =
        (allowCaConfidence ||
            question.sourceKind !=
                QuestionSourceConstants.kindCurrentAffairs) &&
        (askConfidence ||
            ((prefs?.confidenceTrackingEnabled ?? false) &&
                (showExamConfidence || showLearningConfidence)));
    final learningConfidenceLocked =
        mode == 'learning' && explanationVisible && question.confidence != null;

    Widget button(String key, String label) {
      final visual = visualFor(key);
      final (Color bg, Color border, Color fg) = switch (visual) {
        _OptionVisual.unselected => (
          scheme.surface,
          isDark ? AppColors.borderDark : AppColors.borderLight,
          scheme.onSurface,
        ),
        _OptionVisual.selected => (
          isDark ? AppColors.primaryDeep : AppColors.primaryLight,
          AppColors.primary,
          isDark ? AppColors.onPrimary : AppColors.primaryDeep,
        ),
        _OptionVisual.correct => (
          isDark ? AppColors.correctBgDark : AppColors.correctBg,
          AppColors.correct,
          isDark ? AppColors.correctTextDark : AppColors.correctText,
        ),
        _OptionVisual.wrong => (
          isDark ? AppColors.wrongBgDark : AppColors.wrongBg,
          AppColors.wrong,
          isDark ? AppColors.wrongTextDark : AppColors.wrongText,
        ),
      };
      final borderWidth = visual == _OptionVisual.unselected ? 0.5 : 2.0;

      return Expanded(
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: border, width: borderWidth),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onSelect == null ? null : () => onSelect!(key),
            child: SizedBox(
              height: 52,
              child: Center(
                child: Text(
                  label,
                  style: AppTextStyles.label().copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            button('a', 'A'),
            const SizedBox(width: AppSpacing.sm),
            button('b', 'B'),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            button('c', 'C'),
            const SizedBox(width: AppSpacing.sm),
            button('d', 'D'),
          ],
        ),
        if (showConfidenceStrip) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
                width: 0.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: askConfidence
                ? PendingConfidenceStrip(sessionId: sessionId)
                : ExamOptionConfidenceStrip(
                    liveSessionId: sessionId,
                    question: question,
                    interactionLocked: learningConfidenceLocked,
                    allowCurrentAffairs: allowCaConfidence,
                  ),
          ),
        ],
        if (showCaExplanationPrompt && onShowCaExplanation != null) ...[
          const SizedBox(height: AppSpacing.xs),
          KeyedSubtree(
            key: caExplanationPromptKey,
            child: ExplanationBlinkButton(
              label: context.l10n.testShowExplanation,
              onPressed: onShowCaExplanation!,
            ),
          ),
        ],
      ],
    );
  }
}

class _OptionRow extends HookConsumerWidget {
  const _OptionRow({
    required this.keyLabel,
    required this.optionKey,
    required this.optionText,
    required this.visual,
    required this.onTap,
    required this.mode,
    required this.explanationVisible,
    required this.sessionId,
    required this.question,
    this.askConfidence = false,
    this.showConfidenceStrip = true,
    this.showCaExplanationPrompt = false,
    this.caExplanationPromptKey,
    this.onShowCaExplanation,
  });

  final String keyLabel;
  final String optionKey;
  final String optionText;
  final _OptionVisual visual;
  final VoidCallback? onTap;
  final String mode;
  final bool explanationVisible;
  final String sessionId;
  final TestQuestion question;

  /// Learning: this is the pending pick and confidence is asked under it.
  final bool askConfidence;

  /// False when confidence is shown under [_ShortStemOptionPad] instead.
  final bool showConfidenceStrip;

  /// Current Affairs: flashing explanation CTA under the selected option.
  final bool showCaExplanationPrompt;
  final Key? caExplanationPromptKey;
  final VoidCallback? onShowCaExplanation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final prefs = ref.watch(prefsServiceProvider).value;

    Color bg;
    Color border;
    Color text;
    Color badgeBg;
    Color badgeText;
    double borderWidth;

    switch (visual) {
      case _OptionVisual.unselected:
        bg = scheme.surface;
        border = isDark ? AppColors.borderDark : AppColors.borderLight;
        text = scheme.onSurface;
        badgeBg = scheme.surfaceContainerLow;
        badgeText = scheme.onSurfaceVariant;
        borderWidth = 0.5;
      case _OptionVisual.selected:
        bg = isDark ? AppColors.primaryDeep : AppColors.primaryLight;
        border = AppColors.primary;
        text = isDark ? AppColors.onPrimary : AppColors.primaryDeep;
        badgeBg = AppColors.primary;
        badgeText = AppColors.onPrimary;
        borderWidth = 2;
      case _OptionVisual.correct:
        bg = isDark ? AppColors.correctBgDark : AppColors.correctBg;
        border = AppColors.correct;
        text = isDark ? AppColors.correctTextDark : AppColors.correctText;
        badgeBg = AppColors.correct;
        badgeText = AppColors.onPrimary;
        borderWidth = 2;
      case _OptionVisual.wrong:
        bg = isDark ? AppColors.wrongBgDark : AppColors.wrongBg;
        border = AppColors.wrong;
        text = isDark ? AppColors.wrongTextDark : AppColors.wrongText;
        badgeBg = AppColors.wrong;
        badgeText = AppColors.onPrimary;
        borderWidth = 2;
    }

    final scored = question.status == 'correct' || question.status == 'wrong';
    final selectedHere =
        question.selectedOption?.toLowerCase() == optionKey.toLowerCase();
    final showLearningConfidenceStrip =
        mode == 'learning' && explanationVisible && scored && selectedHere;
    final showExamConfidenceStrip = mode == 'exam' && scored && selectedHere;
    final allowCaConfidence =
        ref.watch(
          testSessionProvider(sessionId).select(
            (a) =>
                a.asData?.value.session?.analyticsFeatureKey ==
                CreateGetStartedSessionUseCase.analyticsKey,
          ),
        ) ==
        true;
    final showOptionConfidenceStrip =
        showConfidenceStrip &&
        (allowCaConfidence ||
            question.sourceKind !=
                QuestionSourceConstants.kindCurrentAffairs) &&
        (askConfidence ||
            ((prefs?.confidenceTrackingEnabled ?? false) &&
                (showExamConfidenceStrip || showLearningConfidenceStrip)));
    final learningConfidenceInteractionLocked =
        mode == 'learning' && explanationVisible && question.confidence != null;

    final outerRadius = BorderRadius.circular(AppRadius.md);

    return ClipRRect(
      borderRadius: outerRadius,
      child: Material(
        color: AppColors.transparent,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: outerRadius,
            border: Border.all(color: border, width: borderWidth),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (onTap != null)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTap,
                    borderRadius:
                        showOptionConfidenceStrip || showCaExplanationPrompt
                        ? const BorderRadius.vertical(
                            top: Radius.circular(AppRadius.md),
                          )
                        : BorderRadius.circular(AppRadius.md),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 40,
                            height: 40,
                            child: Center(
                              child: Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                ),
                                child: Text(
                                  keyLabel,
                                  style: AppTextStyles.labelSm().copyWith(
                                    color: badgeText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: context.readingFont(
                                  AppTextStyles.option().copyWith(color: text),
                                ),
                                children: doubleAsteriskBoldInlineSpans(
                                  optionText,
                                  context.readingFont(
                                    AppTextStyles.option().copyWith(
                                      color: text,
                                    ),
                                  ),
                                  emphasis: QuestionTextEmphasis.quotes,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Text(
                              keyLabel,
                              style: AppTextStyles.labelSm().copyWith(
                                color: badgeText,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: SelectableCopySearchText(
                          optionText,
                          style: context.readingFont(
                            AppTextStyles.option().copyWith(color: text),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (showOptionConfidenceStrip) ...[
                Divider(
                  height: 1,
                  thickness: 1,
                  color: border.withValues(alpha: isDark ? 0.45 : 0.35),
                ),
                if (askConfidence)
                  PendingConfidenceStrip(sessionId: sessionId)
                else
                  ExamOptionConfidenceStrip(
                    liveSessionId: sessionId,
                    question: question,
                    interactionLocked: learningConfidenceInteractionLocked,
                    allowCurrentAffairs: allowCaConfidence,
                  ),
              ],
              if (showCaExplanationPrompt && onShowCaExplanation != null) ...[
                Divider(
                  height: 1,
                  thickness: 1,
                  color: border.withValues(alpha: isDark ? 0.45 : 0.35),
                ),
                KeyedSubtree(
                  key: caExplanationPromptKey,
                  child: ExplanationBlinkButton(
                    label: context.l10n.testShowExplanation,
                    onPressed: onShowCaExplanation!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ExplanationCard extends HookConsumerWidget {
  const _ExplanationCard({
    required this.question,
    required this.uiLanguage,
    required this.verdict,
    this.expandDeepDive = false,
    this.showPostQotd = true,
    this.analyticsSource,
  });

  final TestQuestion question;
  final String uiLanguage;
  final LearningVerdict? verdict;
  final bool expandDeepDive;
  final bool showPostQotd;
  final String? analyticsSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isHindi = uiLanguage == 'hi';
    final finalExplanation = isHindi
        ? question.finalExplanationHi
        : question.finalExplanation;
    final statementAnalysis = isHindi
        ? question.statementAnalysisHi
        : question.statementAnalysis;
    final eliminationLogic = isHindi
        ? question.eliminationLogicHi
        : question.eliminationLogic;
    final strongDistractor = isHindi
        ? question.strongDistractorHi
        : question.strongDistractor;
    final upscTrapExplanation = isHindi
        ? question.upscTrapExplanationHi
        : question.upscTrapExplanation;

    final cardRadius = BorderRadius.circular(AppRadius.lg);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Learning feedback stays visible while the explanation is read: the
    // options above already turned green/red, but they scroll off-screen.
    // A light tint plus a text label (never colour alone) carries the verdict.
    // Timed out / unanswered stays neutral — no wrong answer was given.
    final (
      Color cardColor,
      Color? accent,
      Color? accentText,
      IconData? icon,
      String? label,
    ) = switch (verdict) {
      LearningVerdict.correct => (
        isDark ? AppColors.correctBgDark : AppColors.correctBg,
        AppColors.correct,
        isDark ? AppColors.correctTextDark : AppColors.correctText,
        Icons.check_circle_rounded,
        context.l10n.testCorrect,
      ),
      LearningVerdict.incorrect => (
        isDark ? AppColors.wrongBgDark : AppColors.wrongBg,
        AppColors.wrong,
        isDark ? AppColors.wrongTextDark : AppColors.wrongText,
        Icons.cancel_rounded,
        context.l10n.reviewIncorrect,
      ),
      LearningVerdict.timedOut ||
      null => (scheme.surfaceContainerLow, null, null, null, null),
    };

    return Container(
      key: ValueKey('${question.uuid}-${verdict?.name ?? 'none'}'),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: cardRadius,
        border: accent == null
            ? null
            : Border.all(color: accent.withValues(alpha: 0.4), width: 0.5),
      ),
      padding: const EdgeInsets.fromLTRB(10, AppSpacing.lg, 10, AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (icon != null && label != null) ...[
            Row(
              children: [
                Icon(icon, size: 18, color: accent),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  label,
                  style: AppTextStyles.label().copyWith(
                    color: accentText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          ExplanationCard(
            questionUuid: question.uuid,
            language: uiLanguage,
            demoForceDeepDive: expandDeepDive ? true : null,
            analyticsSource: analyticsSource,
            translation: QuestionTranslation(
              finalExplanation: finalExplanation,
              statementAnalysis: statementAnalysis
                  .map(
                    (e) => StatementAnalysisVm(
                      statement: e.label,
                      isCorrect: e.isCorrect,
                      reason: e.reason,
                    ),
                  )
                  .toList(),
              eliminationLogic: eliminationLogic,
              strongDistractor: strongDistractor,
              upscTrapExplanation: upscTrapExplanation,
              conceptsUsed: question.conceptsUsed,
            ),
            showStatements: statementAnalysis.isNotEmpty,
          ),
          if (showPostQotd) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: () => showShareQotdSheet(
                context: context,
                ref: ref,
                questionUuid: question.uuid,
                correctOption: question.correctOption,
              ),
              icon: const Icon(Icons.groups_2_outlined),
              label: const Text('Post QOTD'),
            ),
          ],
        ],
      ),
    );
  }
}

class _BottomBar extends HookConsumerWidget {
  const _BottomBar({
    required this.sessionId,
    required this.onPrev,
    required this.onNext,
    required this.onSkip,
    required this.onSubmit,
    required this.onBookmark,
  });

  final String sessionId;
  final Future<void> Function() onPrev;
  final Future<void> Function() onNext;
  final Future<void> Function() onSkip;
  final Future<void> Function() onSubmit;
  final Future<void> Function() onBookmark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final v = a.asData?.value;
        final s = v?.session;
        if (v == null || s == null) return null;
        return (
          s.mode,
          v.currentIndex,
          s.questions.length,
          v.furthestAnsweredIndex,
          v.bookmarkedByUuid[s.questions[v.currentIndex].uuid] ?? false,
          s.questions[v.currentIndex].selectedOption != null ||
              s.questions[v.currentIndex].status == 'timed_out' ||
              (v.confidencePromptVisible && v.pendingSelectedOption != null),
          v.isSubmitting,
        );
      }),
    );

    if (snap == null) return const SizedBox.shrink();

    final (
      mode,
      currentIndex,
      qLen,
      furthestAnsweredIndex,
      currentBookmarked,
      currentQuestionAnswered,
      isSubmitting,
    ) = snap;
    final last = currentIndex == qLen - 1;
    final canPrev = currentIndex > 0;
    final canAdvanceLearning =
        currentIndex < furthestAnsweredIndex || currentQuestionAnswered;
    final canNext = mode == 'exam' ? !last : (!last && canAdvanceLearning);

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        context.isLandscapeTablet
            ? math.max(AppSpacing.sm, MediaQuery.paddingOf(context).bottom / 2)
            : AppSpacing.lg,
      ),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.buttonRowMaxWidth,
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: canPrev ? onPrev : null,
                icon: const Icon(Icons.chevron_left, size: 18),
                label: Text(context.l10n.testPrev),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton(
              onPressed: onBookmark,
              icon: Icon(
                currentBookmarked ? Icons.bookmark : Icons.bookmark_border,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: last
                  ? ElevatedButton(
                      onPressed: isSubmitting ? null : onSubmit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      child: Text(context.l10n.testSubmit),
                    )
                  : (mode == 'learning' && !canAdvanceLearning)
                  ? TextButton.icon(
                      onPressed: onSkip,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.skip_next_rounded, size: 18),
                      label: Text(context.l10n.dwSkip),
                    )
                  : OutlinedButton.icon(
                      onPressed: canNext ? onNext : null,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.chevron_right, size: 18),
                      label: Text(context.l10n.testNext),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaletteButton extends StatelessWidget {
  const _PaletteButton({required this.onPressed});

  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      child: const Icon(Icons.grid_view_outlined, size: 18),
    );
  }
}

class _SubmitTestButton extends StatelessWidget {
  const _SubmitTestButton({required this.onPressed});

  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = context.isDarkMode ? scheme.error : AppColors.wrong;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        visualDensity: VisualDensity.compact,
        foregroundColor: color,
        side: BorderSide(color: color),
      ),
      child: Text(context.l10n.testSubmit),
    );
  }
}

final _isoDateTopic = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Daily CA stores the paper date as the session topic. Keep that date
/// off the test chrome.
bool _showTestTopicLabel({
  required String? topic,
  required String? subject,
  required String? analyticsFeatureKey,
}) {
  final raw = topic?.trim() ?? '';
  if (raw.isEmpty) return false;
  if (_isoDateTopic.hasMatch(raw)) return false;
  if (subject == QuestionSourceConstants.dailyCaSessionSubject) return false;
  if (analyticsFeatureKey ==
          QuestionSourceConstants.analyticsDailyCurrentAffairs ||
      analyticsFeatureKey ==
          QuestionSourceConstants.analyticsDailyCurrentAffairsRevise) {
    return false;
  }
  return true;
}

/// Topic label for the test chrome. Empty when the session has no topic.
class _ExamTopicLabel extends HookConsumerWidget {
  const _ExamTopicLabel({required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final s = a.asData?.value.session;
        if (s == null) return null;
        return (s.topic, s.subject, s.analyticsFeatureKey);
      }),
    );
    if (snap == null) return const SizedBox.shrink();
    final (topic, subject, analyticsFeatureKey) = snap;
    if (!_showTestTopicLabel(
      topic: topic,
      subject: subject,
      analyticsFeatureKey: analyticsFeatureKey,
    )) {
      return const SizedBox.shrink();
    }
    final packIndex = PyqConstants.packIndexFromTopic(topic);
    final topicLabel = packIndex != null
        ? context.l10n.pyqTestN(packIndex + 1)
        : topic;
    if (topicLabel == null || topicLabel.isEmpty) {
      return const SizedBox.shrink();
    }
    return Text(
      topicLabel,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.caption().copyWith(color: scheme.onSurfaceVariant),
    );
  }
}

class _ExamActionRow extends HookConsumerWidget {
  const _ExamActionRow({
    required this.sessionId,
    required this.onPalette,
    required this.onSubmit,
    this.singleRow = false,
  });

  final String sessionId;
  final Future<void> Function() onPalette;
  final Future<void> Function() onSubmit;

  /// Tablet portrait: topic, palette and submit on one line.
  final bool singleRow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const padding = EdgeInsets.fromLTRB(
      AppSpacing.lg,
      0,
      AppSpacing.lg,
      AppSpacing.sm,
    );
    final snap = ref.watch(
      testSessionProvider(sessionId).select((a) {
        final s = a.asData?.value.session;
        if (s == null) return null;
        return (s.topic, s.subject, s.analyticsFeatureKey);
      }),
    );
    final hasTopic =
        snap != null &&
        _showTestTopicLabel(
          topic: snap.$1,
          subject: snap.$2,
          analyticsFeatureKey: snap.$3,
        );
    if (singleRow) {
      return Padding(
        padding: padding,
        child: Row(
          children: [
            Expanded(child: _ExamTopicLabel(sessionId: sessionId)),
            const SizedBox(width: AppSpacing.md),
            _FlagButton(sessionId: sessionId),
            const SizedBox(width: AppSpacing.sm),
            _PaletteButton(onPressed: onPalette),
            const SizedBox(width: AppSpacing.sm),
            _SubmitTestButton(onPressed: onSubmit),
          ],
        ),
      );
    }
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PaletteButton(onPressed: onPalette),
              const SizedBox(width: AppSpacing.sm),
              _FlagButton(sessionId: sessionId),
              const Spacer(),
              _SubmitTestButton(onPressed: onSubmit),
            ],
          ),
          if (hasTopic) ...[
            const SizedBox(height: AppSpacing.xs),
            _ExamTopicLabel(sessionId: sessionId),
          ],
        ],
      ),
    );
  }
}

class _PaletteCell extends HookConsumerWidget {
  const _PaletteCell({
    required this.index,
    required this.currentIndex,
    required this.q,
    required this.isDark,
  });

  final int index;
  final int currentIndex;
  final TestQuestion q;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    Color bg;
    Color fg;

    if (index == currentIndex) {
      bg = AppColors.primary;
      fg = AppColors.onPrimary;
    } else if (q.flagged) {
      bg = isDark ? AppColors.warningBgDark : AppColors.warningBg;
      fg = isDark ? AppColors.warningTextDark : AppColors.warningText;
    } else if (q.status != 'unattempted') {
      bg = isDark ? AppColors.correctBgDark : AppColors.correctBg;
      fg = isDark ? AppColors.correctTextDark : AppColors.correctText;
    } else {
      bg = scheme.surfaceContainerLow;
      fg = scheme.onSurfaceVariant;
    }

    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        '${index + 1}',
        style: AppTextStyles.labelSm().copyWith(color: fg),
      ),
    );
  }
}
