import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/activation_milestones.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/prelims_countdown.dart';
import '../../../core/constants/subject_constants.dart';
import '../../../core/domain/entities/subject_info.dart';
import '../../../core/notifications/notification_prompt_policy.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/providers/app_bootstrap.dart';
import '../../../core/providers/kill_switch_provider.dart';
import '../../../core/providers/prelims_date_provider.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../practice_tests/providers/practice_catalog_provider.dart';
import '../../../core/services/battle_messaging_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../providers/auth_providers.dart';
import '../providers/home_activation_provider.dart';
import '../providers/home_activation_journey_provider.dart';
import '../../../core/providers/understand_home_dismiss_provider.dart';
import '../providers/daily_drill_provider.dart';
import '../../daily_ca/providers/daily_ca_providers.dart';
import '../../daily_war/providers/daily_war_providers.dart';
import '../../practice_tests/widgets/practice_season_notice.dart';
import '../widgets/revision_test_cards.dart';
import '../providers/home_pyq_hero_provider.dart';
import '../providers/today_hub_provider.dart';
import '../providers/today_hero_intent_provider.dart';
import '../domain/daily_streak_service.dart';
import '../domain/today_hero.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/app_update_kill_switch_overlay.dart';
import '../../../shared/widgets/content_language_picker.dart';
import '../../../shared/widgets/en_hi_language_toggle.dart';
import '../../../core/debug/home_video_log.dart';
import '../../../core/providers/home_page_video_provider.dart';
import '../../../shared/utils/explainer_video_cache.dart';
import '../../../shared/widgets/home_page_video_banner.dart';
import 'explained_videos_screen.dart';
import '../../../shared/widgets/prelims_countdown_card.dart';
import '../../../shared/widgets/push_denied_banner.dart';
import '../../../shared/widgets/soft_update_banner.dart';
import '../../../shared/widgets/subject_icon.dart';
import '../widgets/activation_journey_card.dart';
import '../widgets/home_hero_pager.dart';
import '../widgets/home_practice_section.dart';
import '../providers/home_practice_providers.dart';
import '../providers/notice_board_provider.dart';
import '../widgets/data_restore_banner.dart';
import '../widgets/notice_board_section.dart';
import '../../../l10n/l10n.dart';

class HomeScreen extends HookConsumerWidget {
  const HomeScreen({super.key, this.heroSlot});

  /// Optional pin from `/?hero=` (reminder / prepare-style War FCM).
  final TodaySlotId? heroSlot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final home = ref.watch(homeStateProvider);
    final authState = ref.watch(authStateChangesProvider);
    final bootstrap = ref.watch(appBootstrapProvider);
    final killSwitchAsync = ref.watch(killSwitchProvider);
    final killBlocked = killSwitchAsync.maybeWhen(
      data: (s) => s.isActive,
      orElse: () => false,
    );
    useEffect(() {
      if (heroSlot == null) return null;
      TodayHeroIntentStore.capture(heroSlot!);
      return null;
    }, [heroSlot]);

    // The streak is earned by closing a Today ring, not by opening the app, so
    // this only refreshes what home shows.
    useEffect(() {
      Future(() async {
        ref.invalidate(homeStateProvider);
        ref.invalidate(homeActivationProvider);
        ref.invalidate(homeActivationJourneyProvider);
        ref.invalidate(dailyDrillProvider);
      });
      return null;
    }, const []);

    final routeInfo = GoRouter.of(context).routeInformationProvider;
    useListenable(routeInfo);
    final onHomeRoute = routeInfo.value.uri.path == '/';
    // Subject tests are pushed over the shell, so this screen stays mounted and
    // the first-load effect above does not run again. Reload revision counts
    // once the user is back on home.
    final leftHomeRoute = useRef(false);
    useEffect(() {
      if (!onHomeRoute) {
        leftHomeRoute.value = true;
        return null;
      }
      if (!leftHomeRoute.value) return null;
      leftHomeRoute.value = false;
      Future(() {
        ref.invalidate(dailyDrillProvider);
        ref.invalidate(homeContinueSessionProvider);
        ref.invalidate(homeActivationJourneyProvider);
        ref.invalidate(todayHubProvider);
        ref.invalidate(dailyCaDayCompletedProvider);
        ref.invalidate(dailyCaLatestAttemptProvider);
        ref.invalidate(homePyqHeroDoneProvider);
        ref.read(dailyCaCompletionEpochProvider.notifier).bump();
      });
      return null;
    }, [onHomeRoute]);
    useEffect(() {
      if (!onHomeRoute) return null;
      unawaited(() async {
        // Pre-warm the explainer video only while the card is still active.
        unawaited(() async {
          final prefs = await ref.read(prefsServiceProvider.future);
          final payload = await ref.read(homePageVideoVisibleProvider.future);
          if (payload != null) {
            final url = payload.primaryVideo.effectiveStreamUrl(
              isHindi: normalizeAppLanguage(prefs.language) == 'hi',
            );
            homeVideoLog('home prewarm start url=$url');
            await ExplainerVideoCache.prewarm(url);
          } else {
            homeVideoLog('home prewarm skip: visible payload is null');
          }
        }());
        await Future<void>.delayed(NotificationPromptPolicy.screenSettleDelay);
        if (!context.mounted || !TickerMode.valuesOf(context).enabled) return;
        if (GoRouter.of(context).routeInformationProvider.value.uri.path !=
            '/') {
          return;
        }
        final prefs = await ref.read(prefsServiceProvider.future);
        final isPostOnboardingArrival = prefs.postOnboardingHomeStepPending;
        if (isPostOnboardingArrival) {
          prefs.postOnboardingHomeStepPending = false;
          // Onboarding already asked; only ask here if that was skipped.
          if (!prefs.languageChosen && context.mounted) {
            await showContentLanguageChoiceSheet(
              context: context,
              ref: ref,
              barrierDismissible: false,
              confirmLabel: context.l10n.commonContinue,
            );
          }
        }
        if (!context.mounted) return;
        await BattleMessagingService.maybeAskPushOnReturnVisit();
      }());
      return null;
    }, [onHomeRoute]);

    useEffect(() {
      if (!onHomeRoute) return null;
      unawaited(() async {
        final prefs = await ref.read(prefsServiceProvider.future);
        final milestone = DailyStreakService.consumePendingMilestoneCelebration(
          prefs,
        );
        if (milestone == null || !context.mounted) return;
        AppToast.showText(
          context,
          milestone == 3
              ? context.l10n.homeStreak3Toast
              : context.l10n.homeStreakMilestoneToast(milestone),
        );
      }());
      return null;
    }, [onHomeRoute, home]);

    final greeting = _greeting(context);
    final user = authState.asData?.value;
    final accountSignedIn = AuthSession.isAccountSignedIn(user);
    final rawName = user?.displayName?.trim() ?? '';
    final safeName = rawName.toLowerCase() == 'you' ? '' : rawName;
    final userName = safeName.isNotEmpty
        ? _toTitleCase(safeName)
        : (user?.email ?? 'Aspirant');
    final avatarInitials = _avatarInitials(user?.displayName);
    final avatarColors = _avatarColors(user?.displayName, isDark);
    void openProfile() {
      if (!context.mounted) return;
      context.push('/profile');
    }

    final avatarButton = Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: openProfile,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: !accountSignedIn
                ? scheme.surfaceContainerLow
                : avatarColors.bg,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor, width: 0.5),
          ),
          child: !accountSignedIn
              ? Icon(
                  Icons.person_outline,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                )
              : Builder(
                  builder: (context) {
                    final photo = AppConstants.customProfilePhotoUrl(
                      user!.photoURL,
                    );
                    if (photo.isEmpty) {
                      return Center(
                        child: Text(
                          avatarInitials,
                          style: AppTextStyles.label().copyWith(
                            color: avatarColors.fg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      );
                    }
                    return ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: photo,
                        width: 36,
                        height: 36,
                        fit: BoxFit.cover,
                        memCacheWidth:
                            (36 * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                        fadeInDuration: Duration.zero,
                        fadeOutDuration: Duration.zero,
                        errorWidget: (context, url, error) => Center(
                          child: Text(
                            avatarInitials,
                            style: AppTextStyles.label().copyWith(
                              color: avatarColors.fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );

    // Wide tablets in landscape get a two-column top section (Today's CA
    // hero beside a countdown + Continue stack). Phones and portrait
    // tablets keep the single-column list. Keyed on the shortest side so
    // rotating a tablet doesn't flip the layout mid-scroll.
    final size = MediaQuery.sizeOf(context);
    final isTabletLandscape =
        size.shortestSide >= AppBreakpoints.tablet &&
        size.width > size.height &&
        size.width >= AppBreakpoints.largeTablet;

    // Back is handled once for the whole shell in `_AppShell`; a listener here
    // would sit inside an [IndexedStack] branch that stays mounted and compete
    // with the visible tab's own handler.
    return Stack(
      fit: StackFit.expand,
      children: [
        Scaffold(
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(homeStateProvider);
                ref.invalidate(homeActivationProvider);
                ref.invalidate(homeActivationJourneyProvider);
                ref.invalidate(dailyDrillProvider);
                ref.invalidate(dailyCaScheduledPaperIsLiveProvider);
                ref.invalidate(todayHubProvider);
                ref.invalidate(homeContinueSessionProvider);
                ref.invalidate(practiceCatalogProvider);
                ref.invalidate(noticeBoardProvider);
                final warOn = await ref.read(
                  dailyWarRemoteEnabledProvider.future,
                );
                if (warOn) await refreshDailyWarHome(ref);
              },
              child: ListView(
                physics: killBlocked
                    ? const NeverScrollableScrollPhysics()
                    : const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                padding: EdgeInsets.fromLTRB(
                  isTabletLandscape ? AppSpacing.xxl : AppSpacing.lg,
                  AppSpacing.xs,
                  isTabletLandscape ? AppSpacing.xxl : AppSpacing.lg,
                  AppSpacing.lg,
                ),
                children: [
                  if (bootstrap.hasError)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Material(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.l10n.homeQuestionBankUnavailable,
                                style: AppTextStyles.label().copyWith(
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                context.l10n.homeQuestionBankUnavailableBody,
                                style: AppTextStyles.bodySm().copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (isTabletLandscape)
                    _TabletHomeHeader(
                      title: safeName.isNotEmpty
                          ? context.l10n.homeGreetingNamed(
                              userName.split(' ').first,
                            )
                          : context.l10n.homeGreetingGeneric,
                      subtitle: greeting,
                      borderColor: borderColor,
                      avatar: avatarButton,
                      onOpenProfile: openProfile,
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: avatarButton,
                        ),
                        Expanded(
                          child: Material(
                            color: AppColors.transparent,
                            child: InkWell(
                              onTap: openProfile,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.xs,
                                ),
                                child: Consumer(
                                  builder: (context, ref, _) {
                                    final journey = ref
                                        .watch(homeActivationJourneyProvider)
                                        .asData
                                        ?.value;
                                    final journeyActive =
                                        journey?.shouldShowChecklist ?? false;
                                    final firstName = userName.split(' ').first;
                                    final title = journeyActive
                                        ? (firstName.toLowerCase() == 'aspirant'
                                              ? context.l10n.homeGreetingGeneric
                                              : context.l10n.homeGreetingNamed(
                                                  firstName,
                                                ))
                                        : greeting;
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: AppTextStyles.h2().copyWith(
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                        if (!journeyActive)
                                          Text(
                                            userName,
                                            style: AppTextStyles.bodySm()
                                                .copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                        NoticeBoardBellButton(borderColor: borderColor),
                        EnHiLanguageToggle(
                          language: watchAppLanguage(ref),
                          borderColor: borderColor,
                          onChanged: (lang) =>
                              unawaited(switchAppLanguage(context, ref, lang)),
                        ),
                      ],
                    ),
                  SizedBox(
                    height: isTabletLandscape ? AppSpacing.xl : AppSpacing.md,
                  ),
                  if (isTabletLandscape) ...[
                    const SoftUpdateBanner(),
                    const DataRestoreBanner(),
                    const PushDeniedBanner(compact: true),
                    _TabletTopRow(borderColor: borderColor),
                    const SizedBox(height: AppSpacing.lg),
                    _RightNowSection(borderColor: borderColor),
                  ] else ...[
                    const PrelimsCountdownCard(),
                    const SizedBox(height: AppSpacing.md),
                    const SoftUpdateBanner(),
                    const DataRestoreBanner(),
                    const PushDeniedBanner(compact: true),
                    const HomeHeroPager(),
                    HomeContinueCard(borderColor: borderColor),
                    const SizedBox(height: AppSpacing.md),
                    _RightNowSection(borderColor: borderColor),
                  ],
                  _PracticeUnit(borderColor: borderColor),
                  const SizedBox(height: AppSpacing.lg),
                  const RevisionTestCards(),
                  _MoreExplainerVideosCta(borderColor: borderColor),
                  if (size.shortestSide >= AppBreakpoints.tablet)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: NoticeBoardHomeSection(borderColor: borderColor),
                      ),
                    )
                  else
                    NoticeBoardHomeSection(borderColor: borderColor),
                  const PracticeSeasonNotice(),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            ),
          ),
        ),
        if (killBlocked) const AppUpdateKillSwitchOverlay(),
      ],
    );
  }

  String _greeting(BuildContext context) {
    final h = DateTime.now().hour;
    final l10n = context.l10n;
    if (h < 12) return l10n.homeGoodMorning;
    if (h < 17) return l10n.homeGoodAfternoon;
    return l10n.homeGoodEvening;
  }

  String _avatarInitials(String? displayName) {
    final cleanName = displayName?.trim() ?? '';
    if (cleanName.isEmpty) return 'A';
    final parts = cleanName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final names = parts.toList();
    if (names.isEmpty) return 'A';
    return names.first[0].toUpperCase();
  }

  String _toTitleCase(String value) {
    if (value.isEmpty) return value;
    final words = value
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
    return words.join(' ');
  }

  ({Color bg, Color fg}) _avatarColors(String? displayName, bool isDark) {
    // Same dark navy as the CA card — consistent with the app's info blue.
    return isDark
        ? (bg: const Color(0xFF042C53), fg: AppColors.infoTextDark)
        : (bg: AppColors.infoText, fg: const Color(0xFFFFFFFF));
  }
}

/// Tablet landscape header: greeting on the left; countdown pill, streak,
/// notice bell, language toggle and avatar on the right.
class _TabletHomeHeader extends ConsumerWidget {
  const _TabletHomeHeader({
    required this.title,
    required this.subtitle,
    required this.borderColor,
    required this.avatar,
    required this.onOpenProfile,
  });

  final String title;
  final String subtitle;
  final Color borderColor;
  final Widget avatar;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final streak = ref.watch(todayHubProvider).streak;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: AppColors.transparent,
              child: InkWell(
                onTap: onOpenProfile,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h1().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          const PrelimsCountdownCard(compact: true),
          if (streak > 0) ...[
            const SizedBox(width: AppSpacing.md),
            _HeaderStreakChip(days: streak),
          ],
          const SizedBox(width: AppSpacing.md),
          NoticeBoardBellButton(borderColor: borderColor),
          EnHiLanguageToggle(
            language: watchAppLanguage(ref),
            borderColor: borderColor,
            onChanged: (lang) =>
                unawaited(switchAppLanguage(context, ref, lang)),
          ),
          const SizedBox(width: AppSpacing.md),
          avatar,
        ],
      ),
    );
  }
}

class _HeaderStreakChip extends StatelessWidget {
  const _HeaderStreakChip({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.warningBgDark : AppColors.warningBg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            size: 16,
            color: AppColors.warning,
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            context.l10n.dcaHomeStreak(days),
            style: AppTextStyles.label().copyWith(
              color: isDark ? AppColors.warning : AppColors.warningText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tablet landscape: Today's CA hero beside the Continue card. Either side
/// takes the full width when the other has nothing to show.
class _TabletTopRow extends HookConsumerWidget {
  const _TabletTopRow({required this.borderColor});

  final Color borderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caEnabled = ref.watch(todayHubProvider).caEnabled;
    final continueHit = ref.watch(homeContinueSessionProvider).asData?.value;
    final hasContinue = continueHit != null;
    final language = watchAppLanguage(ref);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final heroHeight = useState<double?>(null);
    final continueHeight = useState<double?>(null);

    useEffect(
      () {
        heroHeight.value = null;
        continueHeight.value = null;
        return null;
      },
      [
        language,
        textScale,
        continueHit?.session.id,
        continueHit?.done,
        continueHit?.total,
      ],
    );

    final matchedHeight =
        heroHeight.value != null && continueHeight.value != null
        ? math.max(heroHeight.value!, continueHeight.value!)
        : null;

    final ca = HomeHeroPager(
      showStreak: false,
      minCardHeight: matchedHeight,
      onNaturalCardHeight: (height) {
        if (heroHeight.value != height) heroHeight.value = height;
      },
    );
    final cont = HomeContinueCard(
      borderColor: borderColor,
      prominent: true,
      height: matchedHeight,
      onNaturalHeight: (height) {
        if (continueHeight.value != height) continueHeight.value = height;
      },
    );
    if (caEnabled && hasContinue) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: ca),
          const SizedBox(width: AppSpacing.lg),
          Expanded(flex: 3, child: cont),
        ],
      );
    }
    if (caEnabled) return ca;
    if (hasContinue) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: cont,
      );
    }
    return const SizedBox.shrink();
  }
}

/// Home onboarding tips: explainer video (when configured) or the dismissible
/// demo card (when no explainer video is configured).
class _RightNowSection extends ConsumerStatefulWidget {
  const _RightNowSection({required this.borderColor});

  final Color borderColor;

  @override
  ConsumerState<_RightNowSection> createState() => _RightNowSectionState();
}

class _RightNowSectionState extends ConsumerState<_RightNowSection>
    with SingleTickerProviderStateMixin {
  bool _dismissedLocally = false;
  String? _lastHomeVideoDecisionLog;
  Timer? _retireDelayTimer;
  late final AnimationController _collapseController;
  late final Animation<double> _collapseCurve;

  @override
  void initState() {
    super.initState();
    _collapseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1,
    );
    _collapseCurve = CurvedAnimation(
      parent: _collapseController,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _retireDelayTimer?.cancel();
    _collapseController.dispose();
    super.dispose();
  }

  Future<void> _persistVideoRetired(int version) async {
    final prefs = await ref.read(prefsServiceProvider.future);
    if (prefs.homePageVideoDismissedVersion < version) {
      prefs.homePageVideoDismissedVersion = version;
    }
    ref.invalidate(homePageVideoVisibleProvider);
  }

  void _startVideoCompletionCelebration(
    int version, {
    required bool celebrate,
  }) {
    if (_dismissedLocally) return;

    if (!celebrate) {
      // User detoured into the demo test / guides after finishing the video.
      // That flow has its own completion moment, and Home isn't visible right
      // now anyway — just retire the card quietly so it's gone on return.
      setState(() => _dismissedLocally = true);
      unawaited(_persistVideoRetired(version));
      return;
    }

    // Wait for the player's 220ms pop transition to finish, then directly
    // transform into the demo card (when relevant) or collapse away.
    _retireDelayTimer?.cancel();
    _retireDelayTimer = Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      final journey = ref.read(homeActivationJourneyProvider).value;
      final prefs = ref.read(prefsServiceProvider).asData?.value;
      final sessionHidden = ref.read(understandHomeSessionHiddenProvider);
      final demoNotDismissed = !isUnderstandHomeHidden(
        prefs,
        sessionHidden,
        UnderstandHomeDismissKeys.demo,
      );
      final willShowDemo =
          demoNotDismissed &&
          ((journey?.shouldShowChecklist ?? false) ||
              (journey?.showSoftDemoRow ?? false));

      if (willShowDemo) {
        // Retire the video and cross-fade straight into the demo card inside
        // the same container instead of collapsing away.
        unawaited(_persistVideoRetired(version));
        return;
      }

      unawaited(
        _collapseController.reverse().then((_) async {
          if (!mounted) return;
          setState(() => _dismissedLocally = true);
          await _persistVideoRetired(version);
        }),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissedLocally) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final prefs = ref.watch(prefsServiceProvider).asData?.value;
    final sessionHidden = ref.watch(understandHomeSessionHiddenProvider);

    // Prefer `.value` over `.asData` so a provider refresh keeps the previous
    // value — otherwise sibling items flash away with the dismissed one.
    final payloadAsync = ref.watch(homePageVideoPayloadProvider);
    final visibleAsync = ref.watch(homePageVideoVisibleProvider);
    final configuredVideo = payloadAsync.value;
    final visibleVideo = visibleAsync.value;
    final watchedVideoIds = ref.watch(watchedExplainerVideosProvider);
    final journey = ref.watch(homeActivationJourneyProvider).value;
    final demoEligible = journey?.shouldShowChecklist ?? false;
    final softDemoEligible = journey?.showSoftDemoRow ?? false;

    final hasExplainerVideo = configuredVideo != null;
    final videoWatched =
        hasExplainerVideo &&
        watchedVideoIds.contains(configuredVideo.primaryVideo.id);
    final videoVisible =
        visibleVideo != null &&
        !isUnderstandHomeHidden(
          prefs,
          sessionHidden,
          UnderstandHomeDismissKeys.video(visibleVideo.version),
        );
    final demoNotDismissed = !isUnderstandHomeHidden(
      prefs,
      sessionHidden,
      UnderstandHomeDismissKeys.demo,
    );
    // Show the demo card when no explainer video is configured, OR after the
    // user has watched the explainer video and it has retired (not if they
    // explicitly skipped the video).
    final allowDemoAfterVideo =
        !hasExplainerVideo || (videoWatched && !videoVisible);
    final demoVisible = allowDemoAfterVideo && demoEligible && demoNotDismissed;
    final softDemoVisible =
        allowDemoAfterVideo && softDemoEligible && demoNotDismissed;

    final decisionLog =
        'home decision payload=${payloadAsync.runtimeType}/'
        '${payloadAsync.hasValue ? (configuredVideo == null ? 'null' : 'v${configuredVideo.version}') : '-'} '
        'visible=${visibleAsync.runtimeType}/'
        '${visibleAsync.hasValue ? (visibleVideo == null ? 'null' : 'v${visibleVideo.version}') : '-'} '
        'videoVisible=$videoVisible hasExplainerVideo=$hasExplainerVideo '
        'videoWatched=$videoWatched allowDemoAfterVideo=$allowDemoAfterVideo '
        'demoEligible=$demoEligible demoVisible=$demoVisible '
        'softDemoVisible=$softDemoVisible dismissedLocally=$_dismissedLocally';
    if (_lastHomeVideoDecisionLog != decisionLog) {
      _lastHomeVideoDecisionLog = decisionLog;
      homeVideoLog(decisionLog);
    }

    if (!videoVisible && !demoVisible && !softDemoVisible) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark
        ? scheme.surfaceContainerLow
        : Color.lerp(scheme.surface, AppColors.primary, 0.04)!;

    return SizeTransition(
      sizeFactor: _collapseCurve,
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: _collapseCurve,
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: widget.borderColor, width: 0.5),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: Column(
                key: ValueKey(videoVisible ? 'video' : 'demo'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.homeRightNowTitle,
                          style: AppTextStyles.h2().copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          final videoPayload = visibleVideo;
                          if (videoVisible && videoPayload != null) {
                            unawaited(
                              HomePageVideoBanner.confirmDismiss(
                                context,
                                ref,
                                payload: videoPayload,
                                onWatchedAndReturned:
                                    _startVideoCompletionCelebration,
                              ),
                            );
                            return;
                          }
                          unawaited(showDemoDismissPitchSheet(context, ref));
                        },
                        tooltip: context.l10n.commonDismiss,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (videoVisible)
                    HomePageVideoBanner(
                      borderColor: widget.borderColor,
                      showCloseButton: false,
                      onWatchedAndReturned: _startVideoCompletionCelebration,
                    )
                  else if ((demoVisible || softDemoVisible) && journey != null)
                    ActivationJourneyCard(
                      state: journey,
                      showCloseButton: false,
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

/// Shown below Revise and above Notice Board once the user has watched the
/// first explainer video and more than 1 explainer video is configured.
class _MoreExplainerVideosCta extends ConsumerWidget {
  const _MoreExplainerVideosCta({required this.borderColor});

  final Color borderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payload = ref.watch(homePageVideoPayloadProvider).asData?.value;
    if (payload == null || !payload.hasMultipleVideos) {
      return const SizedBox.shrink();
    }
    final watchedIds = ref.watch(watchedExplainerVideosProvider);
    if (!watchedIds.contains(payload.primaryVideo.id)) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    final remaining = payload.videos.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Material(
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: borderColor, width: 0.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => unawaited(openExplainedVideosScreen(context)),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: const Icon(
                      Icons.play_lesson_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Explore more UPSC Wars guides',
                          style: AppTextStyles.label().copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Watch $remaining more short feature ${remaining == 1 ? 'walkthrough' : 'walkthroughs'}',
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Divider(height: 1, color: borderColor),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

// ── PYQ by year ───────────────────────────────────────────────────────────────

class _SectionTitleRow extends StatelessWidget {
  const _SectionTitleRow({required this.title, this.onViewAll});

  final String title;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: AppTextStyles.h2().copyWith(color: scheme.onSurface),
          ),
        ),
        if (onViewAll != null)
          TextButton(
            onPressed: onViewAll,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.commonViewAll,
                  style: AppTextStyles.labelSm().copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
      ],
    );
  }
}

/// Practice header + topic CTA + PYQ + subjects as one visual block.
class _PracticeUnit extends ConsumerWidget {
  const _PracticeUnit({required this.borderColor});

  final Color borderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final prelims =
        ref.watch(prelimsDateProvider).value ?? PrelimsCountdown.prelimsDate;
    final fill = isDark
        ? scheme.surfaceContainerLow
        : Color.lerp(scheme.surface, AppColors.primary, 0.04)!;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: borderColor, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.practiceSectionTitle,
            style: AppTextStyles.h2().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            context.l10n.practiceSectionSubtitle(prelims.year),
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const _BrowseTopicsCta(),
          const SizedBox(height: AppSpacing.lg),
          _PracticeSection(borderColor: borderColor),
        ],
      ),
    );
  }
}

class _BrowseTopicsCta extends StatelessWidget {
  const _BrowseTopicsCta();

  @override
  Widget build(BuildContext context) {
    final subject = SubjectConstants.ordered.first.slug;
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: () =>
            context.push('/subject/${Uri.encodeComponent(subject)}/topics'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.onPrimary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.search,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.practiceBrowseTopics,
                      style: AppTextStyles.label().copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.practiceBrowseTopicsSubtitle,
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.onPrimary.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.arrow_forward,
                  color: AppColors.onPrimary,
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PracticeSection extends StatelessWidget {
  const _PracticeSection({required this.borderColor});

  final Color borderColor;

  static const _pyqYears = ['2025', '2024', '2023', '2022', '2021', '2020'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PyqYearCarousel(borderColor: borderColor, years: _pyqYears),
        const SizedBox(height: AppSpacing.lg),
        _SubjectList(borderColor: borderColor),
      ],
    );
  }
}

class _PyqYearCarousel extends StatelessWidget {
  const _PyqYearCarousel({required this.borderColor, required this.years});

  final Color borderColor;
  final List<String> years;

  static const _icons = <IconData>[
    Icons.calendar_month_rounded,
    Icons.auto_stories_outlined,
    Icons.quiz_outlined,
    Icons.history_toggle_off_rounded,
    Icons.school_outlined,
    Icons.edit_note_rounded,
  ];

  static const _accents = <Color>[
    AppColors.primary,
    AppColors.info,
    AppColors.warning,
    AppColors.correct,
  ];

  void _showAll(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            children: [
              Text(
                context.l10n.homePyqByYear,
                style: AppTextStyles.h2().copyWith(color: scheme.onSurface),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final year in years)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(year, style: AppTextStyles.label()),
                  trailing: Icon(
                    Icons.chevron_right,
                    color: scheme.onSurfaceVariant,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/pyq-year/$year');
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const cardW = 118.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide rows (landscape tablets) distribute the cards to fill the
        // width instead of leaving dead space after the last year.
        final fillRow =
            constraints.maxWidth >=
            years.length * cardW + (years.length - 1) * AppSpacing.sm;
        Widget yearCard(int i) => _PyqYearCard(
          year: years[i],
          icon: _icons[i % _icons.length],
          accent: _accents[i % _accents.length],
          onTap: () => context.push('/pyq-year/${years[i]}'),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitleRow(
              title: context.l10n.homePyqByYear,
              onViewAll: () => _showAll(context),
            ),
            const SizedBox(height: AppSpacing.md),
            if (fillRow)
              Row(
                children: [
                  for (var i = 0; i < years.length; i++) ...[
                    if (i != 0) const SizedBox(width: AppSpacing.sm),
                    Expanded(child: yearCard(i)),
                  ],
                ],
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    for (var i = 0; i < years.length; i++) ...[
                      if (i != 0) const SizedBox(width: AppSpacing.sm),
                      SizedBox(width: cardW, child: yearCard(i)),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PyqYearCard extends StatelessWidget {
  const _PyqYearCard({
    required this.year,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String year;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = Color.lerp(scheme.surface, accent, isDark ? 0.18 : 0.12)!;

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 26, color: accent),
              const SizedBox(height: AppSpacing.md),
              Text(
                year,
                style: AppTextStyles.h2().copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                height: 4,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Title (12) and progress (11) sit beside a 36px icon. A fixed 2.35 cell is
/// a couple of pixels short of that stack on a narrow phone. Grow the cell
/// only when 2.35 would clip.
@visibleForTesting
int subjectGridColumns(double gridWidth) {
  if (gridWidth >= 900) return 4;
  if (gridWidth >= 560) return 3;
  return 2;
}

double subjectCardAspectRatio(double gridWidth, TextScaler textScaler) {
  const preferred = 1.22;
  // Wide grids would otherwise make tall, mostly empty cards.
  const maxHeight = 152.0;
  final columns = subjectGridColumns(gridWidth);
  final cardWidth = (gridWidth - AppSpacing.sm * (columns - 1)) / columns;
  if (cardWidth <= 0) return preferred;

  const lineHeight = 1.25;
  final textBlock =
      textScaler.scale(13) * lineHeight + 2 + textScaler.scale(11) * lineHeight;
  const iconBannerHeight = 68.0;
  final minHeight =
      iconBannerHeight + AppSpacing.sm + textBlock + AppSpacing.sm * 2 + 8;
  final preferredHeight = cardWidth / preferred;
  var height = preferredHeight > minHeight ? preferredHeight : minHeight;
  if (height > maxHeight && minHeight <= maxHeight) height = maxHeight;
  return cardWidth / height;
}

class _SubjectList extends ConsumerWidget {
  const _SubjectList({required this.borderColor});

  final Color borderColor;

  static const _accentColors = <Color>[
    AppColors.info,
    AppColors.warning,
    AppColors.gold,
    AppColors.primary,
    AppColors.correct,
    AppColors.wrong,
    AppColors.purple,
    AppColors.info,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subjectsAsync = ref.watch(subjectTestListProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitleRow(title: context.l10n.homeSubjects),
        const SizedBox(height: AppSpacing.md),
        subjectsAsync.when(
          loading: () => const _SubjectListSkeleton(),
          error: (_, _) => const SizedBox.shrink(),
          data: (subjects) => LayoutBuilder(
            builder: (context, constraints) {
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: subjectGridColumns(constraints.maxWidth),
                  mainAxisSpacing: AppSpacing.sm,
                  crossAxisSpacing: AppSpacing.sm,
                  childAspectRatio: subjectCardAspectRatio(
                    constraints.maxWidth,
                    MediaQuery.textScalerOf(context),
                  ),
                ),
                itemCount: subjects.length,
                itemBuilder: (context, i) => _SubjectCard(
                  info: subjects[i],
                  icon:
                      SubjectConstants.bySlug(
                        subjects[i].subject,
                      )?.materialIcon ??
                      Icons.school_outlined,
                  accent: _accentColors[i % _accentColors.length],
                  borderColor: borderColor,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SubjectCard extends ConsumerWidget {
  const _SubjectCard({
    required this.info,
    required this.icon,
    required this.accent,
    required this.borderColor,
  });

  final SubjectInfo info;
  final IconData icon;
  final Color accent;
  final Color borderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = ref
        .watch(practiceCatalogProvider)
        .asData
        ?.value
        .subjectProgress[info.subject];

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: () {
          unawaited(maybeLogPostDemoExplore(ref, surface: 'subject'));
          context.push('/subject/${Uri.encodeComponent(info.subject)}/tests');
        },
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: borderColor, width: 0.5),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: AppColors.gray900.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: double.infinity,
                height: 72,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withValues(alpha: isDark ? 0.24 : 0.12),
                      accent.withValues(alpha: isDark ? 0.10 : 0.04),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: SubjectIcon(
                  subjectSlug: info.subject,
                  color: isDark
                      ? Color.lerp(accent, AppColors.onPrimary, 0.35)!
                      : accent,
                  fallbackIcon: icon,
                  size: 66,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                info.displayName,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label().copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
              if (progress != null && progress.testsTotal > 0) ...[
                const SizedBox(height: 2),
                Text(
                  context.l10n.practiceTestsProgress(
                    progress.testsDone,
                    progress.testsTotal,
                  ),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.25,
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

class _SubjectListSkeleton extends HookWidget {
  const _SubjectListSkeleton();

  @override
  Widget build(BuildContext context) {
    final ctrl = useAnimationController(
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    final opacity = useAnimation(
      Tween<double>(
        begin: 0.4,
        end: 1.0,
      ).animate(CurvedAnimation(parent: ctrl, curve: Curves.easeInOut)),
    );
    final scheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: ctrl,
      builder: (_, _) => Opacity(
        opacity: opacity,
        child: LayoutBuilder(
          builder: (context, constraints) => GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: subjectGridColumns(constraints.maxWidth),
            mainAxisSpacing: AppSpacing.sm,
            crossAxisSpacing: AppSpacing.sm,
            childAspectRatio: subjectCardAspectRatio(
              constraints.maxWidth,
              MediaQuery.textScalerOf(context),
            ),
            children: List.generate(
              6,
              (_) => Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
