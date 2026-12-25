import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/activation_milestones.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/screen_flow_analytics.dart';
import '../../../core/layout/system_insets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../shared/widgets/dismissible_modal_sheet.dart';
import '../../../shared/widgets/top_snack_bar.dart';
import '../../test_engine/providers/test_session_provider.dart';
import '../domain/create_get_started_session_use_case.dart';
import '../domain/demo_session_warmup.dart';
import '../providers/home_activation_journey_provider.dart';
import '../providers/home_activation_provider.dart';
import '../../../l10n/l10n.dart';

enum _DemoResumeChoice { resume, restart }

/// Creates a new mixed Get Started diagnostic. Throws if the session cannot start.
Future<String?> createGetStartedDiagnosticSession(
  WidgetRef ref, {
  String source = 'home_card',
}) async {
  unawaited(
    Analytics.track(
      ref,
      GetStartedCardTappedEvent(
        subject: CreateGetStartedSessionUseCase.mixedSubject,
        source: source,
      ),
    ),
  );
  try {
    return await DemoSessionWarmup.ensure(() async {
      final uc = await ref.read(createGetStartedSessionUseCaseProvider.future);
      final id = await uc.executeMixed();
      await ref.read(testSessionProvider(id).future);
      return id;
    }).timeout(const Duration(seconds: 20));
  } on Object {
    DemoSessionWarmup.reset();
    rethrow;
  }
}

Future<String?> _resolveGetStartedDiagnosticSession(
  BuildContext context,
  WidgetRef ref, {
  required String source,
}) async {
  final db = ref.read(userDatabaseProvider);
  final progress = await db.sessionsDao
      .getInProgressSessionProgressByFeatureKey(
        CreateGetStartedSessionUseCase.analyticsKey,
      );
  if (progress != null && progress.done > 0) {
    if (!context.mounted) return null;
    final choice = await _showDemoResumeOrRestartSheet(
      context,
      done: progress.done,
      total: progress.total > 0
          ? progress.total
          : CreateGetStartedSessionUseCase.questionCount,
    );
    if (choice == null || !context.mounted) return null;
    if (choice == _DemoResumeChoice.resume) {
      unawaited(
        Analytics.track(
          ref,
          GetStartedCardTappedEvent(
            subject: CreateGetStartedSessionUseCase.mixedSubject,
            source: '${source}_resume',
          ),
        ),
      );
      return progress.sessionId;
    }
    try {
      final repo = await ref.read(testEngineRepositoryProvider.future);
      await repo.discardSession(progress.sessionId, userInitiatedQuit: false);
      ref.invalidate(testSessionProvider(progress.sessionId));
      DemoSessionWarmup.reset();
      ref.invalidate(homeActivationJourneyProvider);
    } on Object {
      rethrow;
    }
  }
  if (!context.mounted) return null;
  return createGetStartedDiagnosticSession(ref, source: source);
}

/// Navigates into the Get Started diagnostic test. Returns false on failure.
Future<bool> launchGetStartedDiagnostic(
  BuildContext context,
  WidgetRef ref, {
  String source = 'home_card',
  bool replaceRoute = false,
}) async {
  final String? sessionId;
  try {
    sessionId = await _resolveGetStartedDiagnosticSession(
      context,
      ref,
      source: source,
    );
  } on Object {
    if (context.mounted) {
      showTopSnackBar(
        context,
        content: Text(context.l10n.demoLoadFailed),
      );
    }
    return false;
  }
  if (!context.mounted) return false;
  if (sessionId == null) {
    return false;
  }
  if (replaceRoute) {
    context.go('/test/$sessionId');
  } else {
    context.push('/test/$sessionId');
  }
  return true;
}

Future<void> openGetStartedFromHome(
  BuildContext context,
  WidgetRef ref, {
  String? source,
}) async {
  final progress = await ref
      .read(userDatabaseProvider)
      .sessionsDao
      .getInProgressSessionProgressByFeatureKey(
        CreateGetStartedSessionUseCase.analyticsKey,
      );
  if (!context.mounted) return;
  if (progress != null && progress.done > 0) {
    await launchGetStartedDiagnostic(
      context,
      ref,
      source: source ?? 'home_card',
    );
    return;
  }
  await showGetStartedDiagnosticIntroSheet(
    context,
    source: source ?? 'intro_sheet',
  );
}

Future<_DemoResumeChoice?> _showDemoResumeOrRestartSheet(
  BuildContext context, {
  required int done,
  required int total,
}) {
  return showModalBottomSheet<_DemoResumeChoice>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => DismissOnScrimTap(
      child: _DemoResumeOrRestartSheet(done: done, total: total),
    ),
  );
}

/// What to expect before the first mixed-subject diagnostic.
///
/// Returns `true` if the user started the diagnostic; `false` or `null` if dismissed.
Future<bool?> showGetStartedDiagnosticIntroSheet(
  BuildContext context, {
  bool postOnboarding = false,
  String source = 'intro_sheet',
}) async {
  final started = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    transitionAnimationController: AnimationController(
      vsync: Navigator.of(context, rootNavigator: true),
      duration: const Duration(milliseconds: 420),
      reverseDuration: const Duration(milliseconds: 280),
    ),
    builder: (ctx) => DismissOnScrimTap(
      child: _AnimatedSheetEntrance(
        child: _GetStartedDiagnosticIntroSheet(
          postOnboarding: postOnboarding,
          source: source,
        ),
      ),
    ),
  );
  return started;
}

class _DemoResumeOrRestartSheet extends StatelessWidget {
  const _DemoResumeOrRestartSheet({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final subtitle = done <= 0
        ? context.l10n.homeNoQuestionsYet
        : context.l10n.homeAnsweredOf(done, total);
    final resumeLabel = done <= 0
        ? context.l10n.commonResume
        : context.l10n.homeResumeProgress(done, total);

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
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border.all(color: borderColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  context.l10n.demoInProgress,
                  style: AppTextStyles.h3().copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, _DemoResumeChoice.resume),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    child: Text(
                      resumeLabel,
                      style: AppTextStyles.label().copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, _DemoResumeChoice.restart),
                  child: Text(
                    context.l10n.commonStartOver,
                    style: AppTextStyles.labelSm().copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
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

/// Compact home invite — hidden after first test, demo, or dismiss.
class GetStartedCard extends HookConsumerWidget {
  const GetStartedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final loggedShown = useRef(false);

    useEffect(() {
      if (loggedShown.value) return null;
      loggedShown.value = true;
      unawaited(Analytics.track(ref, const GetStartedCardShownEvent()));
      unawaited(
        Analytics.track(
          ref,
          const FeatureViewedEvent(
            featureName: 'get_started_diagnostic',
            subject: CreateGetStartedSessionUseCase.mixedSubject,
            source: 'home',
          ),
        ),
      );
      return null;
    }, const []);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => unawaited(openGetStartedFromHome(context, ref)),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.primaryDeep.withValues(alpha: 0.18)
                : AppColors.primaryLight.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.25),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: context.l10n.demoTry,
                        style: AppTextStyles.labelSm().copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextSpan(
                        text: context.l10n.demoTrySuffix,
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: () =>
                    unawaited(showGetStartedSnoozeSheet(context, ref)),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                tooltip: context.l10n.demoRemindTomorrow,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Explains the diagnostic, then snoozes the card until tomorrow.
Future<void> showGetStartedSnoozeSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const DismissOnScrimTap(child: _GetStartedSnoozeSheet()),
  );
}

class _GetStartedSnoozeSheet extends ConsumerWidget {
  const _GetStartedSnoozeSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    Future<void> snooze() async {
      await Analytics.track(ref, const GetStartedCardSnoozedEvent());
      await ref
          .read(homeActivationProvider.notifier)
          .snoozeGetStartedCardUntilTomorrow();
      if (context.mounted) Navigator.pop(context);
    }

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
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border.all(color: borderColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  context.l10n.demoNotNowTitle,
                  style: AppTextStyles.h3().copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  context.l10n.demoNotNowBody,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () => unawaited(snooze()),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                    ),
                    child: Text(
                      context.l10n.demoRemindTomorrow,
                      style: AppTextStyles.label().copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    unawaited(showGetStartedDiagnosticIntroSheet(context));
                  },
                  child: Text(
                    context.l10n.demoTryDiagnostic,
                    style: AppTextStyles.labelSm().copyWith(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w700,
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

class _GetStartedDiagnosticIntroSheet extends HookConsumerWidget {
  const _GetStartedDiagnosticIntroSheet({
    this.postOnboarding = false,
    this.source = 'intro_sheet',
  });

  final bool postOnboarding;
  final String source;

  String get _analyticsSource => postOnboarding ? 'post_onboarding' : source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final loading = useState(false);
    final loggedOnboardingComplete = useRef(false);

    useEffect(() {
      if (!postOnboarding || loggedOnboardingComplete.value) return null;
      loggedOnboardingComplete.value = true;
      unawaited(
        logActivationMilestoneOnce(
          ref,
          ActivationMilestones.onboardingComplete,
        ),
      );
      return null;
    }, const []);

    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final headerTop = Color.lerp(
      isDark ? AppColors.primaryDeep : AppColors.primaryLight,
      scheme.surface,
      isDark ? 0.25 : 0.15,
    )!;

    Future<void> start() async {
      if (loading.value) return;
      loading.value = true;
      try {
        final sessionId = await _resolveGetStartedDiagnosticSession(
          context,
          ref,
          source: _analyticsSource,
        );
        if (!context.mounted) return;
        if (sessionId == null) return;
        final router = GoRouter.of(context);
        Navigator.pop(context, true);
        router.push('/test/$sessionId');
      } on Object {
        if (context.mounted) {
          showTopSnackBar(
            context,
            content: Text(context.l10n.demoLoadFailed),
          );
        }
      } finally {
        if (context.mounted) loading.value = false;
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sm,
        0,
        AppSpacing.sm,
        sheetBottomPadding(context, base: AppSpacing.sm),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: scheme.surface,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: borderColor.withValues(alpha: 0.45)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.gray900.withValues(
                      alpha: isDark ? 0.45 : 0.1,
                    ),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [headerTop, scheme.surface],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.35,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Text(
                          '5-MIN DIAGNOSTIC',
                          style: AppTextStyles.caption().copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          context.l10n.demoIntroTitle,
                          style: AppTextStyles.h2().copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          context.l10n.demoIntroBody,
                          style: AppTextStyles.bodySm().copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Column(
                      children: [
                        _DiagnosticExpectationRow(
                          icon: Icons.menu_book_outlined,
                          title: context.l10n.demoPoint1Title,
                          subtitle: context.l10n.demoPoint1Body,
                        ),
                        SizedBox(height: AppSpacing.md),
                        _DiagnosticExpectationRow(
                          icon: Icons.psychology_outlined,
                          title: context.l10n.demoPoint2Title,
                          subtitle: context.l10n.demoPoint2Body,
                        ),
                        SizedBox(height: AppSpacing.md),
                        _DiagnosticExpectationRow(
                          icon: Icons.insights_outlined,
                          title: context.l10n.demoPoint3Title,
                          subtitle: context.l10n.demoPoint3Body,
                        ),
                        SizedBox(height: AppSpacing.md),
                        _DiagnosticExpectationRow(
                          icon: Icons.menu_book_outlined,
                          title: context.l10n.demoPoint4Title,
                          subtitle: context.l10n.demoPoint4Body,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.infoBgDark : AppColors.infoBg,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: borderColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.translate_rounded,
                            size: 20,
                            color: isDark
                                ? AppColors.infoTextDark
                                : AppColors.infoText,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'All questions are available in Hindi too.',
                                  style: AppTextStyles.bodySm().copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  'सभी प्रश्न हिंदी में भी उपलब्ध हैं।',
                                  style: AppTextStyles.bodySm().copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: loading.value ? null : () => start(),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.lg,
                                ),
                              ),
                            ),
                            child: loading.value
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.onPrimary,
                                    ),
                                  )
                                : Text(
                                    context.l10n.demoLetsGo,
                                    style: AppTextStyles.label().copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                        if (postOnboarding) ...[
                          const SizedBox(height: AppSpacing.xs),
                          TextButton(
                            onPressed: loading.value
                                ? null
                                : () {
                                    ScreenFlow.logAction(
                                      ref,
                                      screenName: ScreenFlow.onboarding,
                                      actionId: 'demo_skip_to_home',
                                      actionKind: 'skip',
                                    );
                                    Navigator.pop(context, false);
                                  },
                            child: Text(
                              context.l10n.demoSkipToHome,
                              style: AppTextStyles.labelSm().copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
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

/// Staggered fade + slide for sheet content after the modal route animates in.
class _AnimatedSheetEntrance extends HookWidget {
  const _AnimatedSheetEntrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(
      duration: const Duration(milliseconds: 380),
    );
    final curve = CurvedAnimation(
      parent: controller,
      curve: Curves.easeOutCubic,
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(curve);
    final fade = Tween<double>(begin: 0, end: 1).animate(curve);

    useEffect(() {
      final timer = Timer(const Duration(milliseconds: 60), controller.forward);
      return timer.cancel;
    }, [controller]);

    return FadeTransition(
      opacity: fade,
      child: SlideTransition(position: slide, child: child),
    );
  }
}

class _DiagnosticExpectationRow extends StatelessWidget {
  const _DiagnosticExpectationRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.primaryDeep.withValues(alpha: 0.35)
                : AppColors.primaryLight.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, size: 22, color: AppColors.primaryDark),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.label().copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
