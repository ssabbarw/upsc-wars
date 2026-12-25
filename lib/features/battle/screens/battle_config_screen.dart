import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:upsc_wars/core/responsive/app_breakpoints.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:upsc_wars/core/analytics/activation_milestones.dart';
import 'package:upsc_wars/core/analytics/analytics.dart';
import 'package:upsc_wars/core/analytics/analytics_events.dart';
import 'package:upsc_wars/core/domain/entities/session_config.dart';
import 'package:upsc_wars/core/domain/entities/subject_info.dart';
import 'package:upsc_wars/core/providers/catalog_providers.dart';
import 'package:upsc_wars/core/theme/app_colors.dart';
import 'package:upsc_wars/core/theme/app_radius.dart';
import 'package:upsc_wars/core/theme/app_spacing.dart';
import 'package:upsc_wars/core/constants/subject_constants.dart';
import 'package:upsc_wars/core/constants/timed_exam_debug_constants.dart';
import 'package:upsc_wars/core/presentation/session_subject_label.dart';
import 'package:upsc_wars/core/theme/app_text_styles.dart';
import 'package:upsc_wars/shared/widgets/subject_icon.dart';
import 'package:upsc_wars/features/battle/data/battle_invite_cloud_service.dart';
import 'package:upsc_wars/features/battle/data/battle_match_firestore_service.dart';
import 'package:upsc_wars/features/battle/domain/entities/battle_invite_target.dart';
import 'package:upsc_wars/features/battle/domain/services/battle_name_service.dart';
import 'package:upsc_wars/features/community/providers/community_providers.dart';
import 'package:upsc_wars/features/community/providers/user_block_providers.dart';
import 'package:upsc_wars/features/home/providers/auth_providers.dart';
import 'package:upsc_wars/shared/widgets/app_toast.dart';
import 'package:upsc_wars/shared/widgets/test_config_sheet_widgets.dart';
import '../../../l10n/l10n.dart';

class BattleConfigScreen extends ConsumerStatefulWidget {
  const BattleConfigScreen({super.key, this.invite});

  /// When set, starting the battle primes a human match and notifies [invite].
  final BattleInviteTarget? invite;

  @override
  ConsumerState<BattleConfigScreen> createState() => _BattleConfigScreenState();
}

class _BattleConfigScreenState extends ConsumerState<BattleConfigScreen> {
  String? _selectedSubject;
  bool _submitting = false;

  /// Sentinel for mixed-subject random battles (see [CreateSessionRepositoryImpl]).
  static const _miscSubjectKey = 'misc';

  static const _tileWidth = 108.0;
  static const _tileHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final subjectsAsync = ref.watch(subjectTestListProvider);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final me = ref.watch(authStateChangesProvider).asData?.value;
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final hPad = AppBreakpoints.fullScreenHPadding(size.width);
    final mins = (10 * kDebugSecondsPerQuestion / 60).round();
    final subtitle = widget.invite != null
        ? context.l10n.bcSubInvite(widget.invite!.displayName, mins)
        : context.l10n.bcSubPick(mins);

    VoidCallback? startBattle() {
      if (_submitting || _selectedSubject == null) return null;
      return () =>
          _startBattle(context, me?.displayName ?? 'You', me?.photoURL);
    }

    if (landscape) {
      return Scaffold(
        backgroundColor: isDark
            ? AppColors.surfaceSecondaryDark
            : AppColors.surfaceSecondaryLight,
        appBar: AppBar(
          title: Text(context.l10n.bcTitle, style: AppTextStyles.h3()),
        ),
        body: Column(
          children: [
            Expanded(
              child: subjectsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, st) => Center(
                  child: Text(
                    context.l10n.bcLoadFailed,
                    style: AppTextStyles.body(),
                  ),
                ),
                data: (subjects) => _LandscapeBattleConfig(
                  subtitle: subtitle,
                  subjects: subjects,
                  selectedSubject: _selectedSubject,
                  miscKey: _miscSubjectKey,
                  onSelect: (subject) =>
                      setState(() => _selectedSubject = subject),
                ),
              ),
            ),
            Material(
              elevation: 8,
              shadowColor: AppColors.gray900.withValues(alpha: 0.08),
              color: isDark
                  ? AppColors.surfacePrimaryDark
                  : AppColors.surfacePrimaryLight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.sm,
                  AppSpacing.xl,
                  AppSpacing.lg,
                ),
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: SizedBox(
                        width: double.infinity,
                        child: _StartBattleButton(
                          submitting: _submitting,
                          onPressed: startBattle(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.surfaceSecondaryDark
          : AppColors.surfaceSecondaryLight,
      appBar: AppBar(
        title: Text(context.l10n.bcTitle, style: AppTextStyles.h3()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ColoredBox(
              color: isDark
                  ? AppColors.surfacePrimaryDark
                  : AppColors.surfacePrimaryLight,
              child: subjectsAsync.when(
                data: (subjects) => SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.lg + hPad.left,
                    AppSpacing.lg,
                    AppSpacing.lg + hPad.right,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.l10n.bcPick,
                        style: AppTextStyles.h1().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        context.l10n.commonSubject,
                        style: AppTextStyles.label().copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: isDark
                                ? AppColors.borderDark
                                : AppColors.borderLight,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              SizedBox(
                                width: _tileWidth,
                                height: _tileHeight,
                                child: SubjectPickChipTile(
                                  label: context.l10n.bcMisc,
                                  selected: _selectedSubject == _miscSubjectKey,
                                  onTap: () => setState(
                                    () => _selectedSubject = _miscSubjectKey,
                                  ),
                                  scheme: scheme,
                                  isDark: isDark,
                                ),
                              ),
                              for (final subject in subjects)
                                SizedBox(
                                  width: _tileWidth,
                                  height: _tileHeight,
                                  child: SubjectPickChipTile(
                                    label: subject.displayName,
                                    selected:
                                        _selectedSubject == subject.subject,
                                    onTap: () => setState(
                                      () => _selectedSubject = subject.subject,
                                    ),
                                    scheme: scheme,
                                    isDark: isDark,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              context.l10n.bcTimerNote,
                              style: AppTextStyles.caption().copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, st) => Center(
                  child: Text(
                    context.l10n.bcLoadFailed,
                    style: AppTextStyles.body(),
                  ),
                ),
              ),
            ),
          ),
          Material(
            elevation: 8,
            shadowColor: AppColors.gray900.withValues(alpha: 0.08),
            color: isDark
                ? AppColors.surfacePrimaryDark
                : AppColors.surfacePrimaryLight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg + hPad.left,
                AppSpacing.sm,
                AppSpacing.lg + hPad.right,
                AppSpacing.lg,
              ),
              child: SafeArea(
                top: false,
                child: _StartBattleButton(
                  submitting: _submitting,
                  onPressed: startBattle(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startBattle(
    BuildContext context,
    String playerName,
    String? playerPhotoUrl,
  ) async {
    final subject = _selectedSubject;
    if (subject == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      final me = ref.read(authStateChangesProvider).asData?.value;
      final invite = widget.invite;
      var guestBlockedHost = false;
      if (invite != null) {
        final hostEmail = (me?.email ?? '').toLowerCase().trim();
        if (hostEmail.isEmpty) {
          throw StateError('Sign in required to invite a player');
        }
        final guestEmail = invite.email.toLowerCase().trim();
        final blockedByMe = await ref.read(blockedUserEmailsProvider.future);
        final hostBlockedGuest = blockedByMe.contains(guestEmail);
        final repo = ref.read(communityRepositoryProvider);
        guestBlockedHost = await repo.isUserBlocked(
          ownerEmail: guestEmail,
          otherEmail: hostEmail,
        );
        if (hostBlockedGuest) {
          if (context.mounted) {
            AppToast.showText(context, appL10n.bcUnblockFirst);
          }
          return;
        }
      }

      final uc = await ref.read(createSessionUseCaseProvider.future);
      final language = await ref.read(appLanguageProvider.future);
      final config = SessionConfig(
        subject: subject,
        mode: 'exam',
        questionCount: 10,
        isTimed: true,
        timeLimitSecs: 10 * kDebugSecondsPerQuestion,
        language: language,
        analyticsFeatureKey: 'mcq_battle',
      );
      final sessionId = await uc.execute(config);
      final opponentName = invite != null
          ? invite.displayName
          : BattleNameService.pickFromSeed(sessionId);

      if (invite != null) {
        final load = await ref.read(loadSessionUseCaseProvider.future);
        final active = await load.execute(sessionId);
        final uuids = active.questions.map((q) => q.uuid).toList();
        final hostEmail = (me?.email ?? '').toLowerCase().trim();
        if (hostEmail.isEmpty) {
          throw StateError('Sign in required to invite a player');
        }
        const matchSvc = BattleMatchFirestoreService();
        await matchSvc.primeHumanMatch(
          sessionId: sessionId,
          questionUuids: uuids,
          hostEmail: hostEmail,
          hostDisplayName: playerName,
          hostPhotoUrl: playerPhotoUrl?.trim(),
          guestEmail: invite.email,
          guestDisplayName: invite.displayName,
          subject: subject,
        );
        if (!context.mounted) return;
        if (guestBlockedHost) {
          unawaited(
            Analytics.track(
              ref,
              const BattleInviteOutcomeEvent(kind: 'blocked'),
            ),
          );
        } else {
          const cloud = BattleInviteCloudService();
          final inviteOutcome = await cloud.sendBattleInvite(
            guestEmail: invite.email,
            sessionId: sessionId,
            hostDisplayName: playerName,
            subjectLabel: displayNameForSessionSubject(subject),
          );
          unawaited(
            Analytics.track(
              ref,
              BattleInviteOutcomeEvent(kind: inviteOutcome.analyticsKind),
            ),
          );
          if (inviteOutcome.analyticsKind == 'push_ok') {
            unawaited(
              logActivationMilestoneOnce(
                ref,
                ActivationMilestones.firstBattleInvitePushOk,
              ),
            );
          }
          if (!context.mounted) return;
          final serverSaysBlocked =
              !inviteOutcome.notificationSent &&
              inviteOutcome.serverReason == 'blocked';
          if (!serverSaysBlocked) {
            AppToast.showText(context, inviteOutcome.userFacingMessage);
          }
        }
      }

      if (!context.mounted) return;
      final photo = playerPhotoUrl?.trim();
      final opponentPhoto = invite?.photoUrl?.trim();
      context.push(
        '/battle/wait/$sessionId',
        extra: {
          'playerName': playerName,
          'opponentName': opponentName,
          if (photo != null && photo.isNotEmpty) 'playerPhotoUrl': photo,
          if (opponentPhoto != null && opponentPhoto.isNotEmpty)
            'opponentPhotoUrl': opponentPhoto,
        },
      );
    } on FirebaseException catch (e, st) {
      debugPrint('Battle start FirebaseException: ${e.code} ${e.message}');
      debugPrintStack(stackTrace: st);
      if (context.mounted) {
        final msg = switch (e.code) {
          'permission-denied' => appL10n.bcErrPermission,
          'unavailable' => appL10n.bcErrUnavailable,
          _ => e.message ?? appL10n.bcErrSetup(e.code),
        };
        AppToast.showText(context, msg);
      }
    } on TimeoutException catch (e, st) {
      debugPrint('Battle start timed out: $e');
      debugPrintStack(stackTrace: st);
      if (context.mounted) {
        AppToast.showText(context, appL10n.bcErrTimeout);
      }
    } catch (e, st) {
      debugPrint('Battle start: $e');
      debugPrintStack(stackTrace: st);
      if (context.mounted) {
        AppToast.showText(context, '$e');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

class _StartBattleButton extends StatelessWidget {
  const _StartBattleButton({required this.submitting, required this.onPressed});

  final bool submitting;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      child: submitting
          ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.onPrimary,
              ),
            )
          : Text(
              context.l10n.subjectTestStartBattle,
              style: AppTextStyles.label().copyWith(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
    );
  }
}

class _LandscapeBattleConfig extends StatelessWidget {
  const _LandscapeBattleConfig({
    required this.subtitle,
    required this.subjects,
    required this.selectedSubject,
    required this.miscKey,
    required this.onSelect,
  });

  final String subtitle;
  final List<SubjectInfo> subjects;
  final String? selectedSubject;
  final String miscKey;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railWidth = MediaQuery.sizeOf(context).width >= 1100 ? 380.0 : 340.0;
    final selectedDef = selectedSubject == null || selectedSubject == miscKey
        ? null
        : SubjectConstants.bySlug(selectedSubject!);
    final accent = selectedDef?.accentColor ?? AppColors.primary;
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      accent,
      isDark ? 0.10 : 0.05,
    )!;
    final selectedLabel = selectedSubject == null
        ? null
        : selectedSubject == miscKey
        ? context.l10n.bcMisc
        : subjects
                  .where((s) => s.subject == selectedSubject)
                  .map((s) => s.displayName)
                  .firstOrNull ??
              selectedSubject;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: railWidth,
          child: ColoredBox(
            color: railFill,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.bcPick,
                    style: AppTextStyles.h1().copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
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
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          context.l10n.bcTimerNote,
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.4,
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
        VerticalDivider(
          width: 1,
          thickness: 0.5,
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
        Expanded(
          child: ColoredBox(
            color: isDark
                ? AppColors.surfacePrimaryDark
                : AppColors.surfacePrimaryLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.lg,
                    AppSpacing.xl,
                    AppSpacing.md,
                  ),
                  child: _SelectedSubjectHighlight(
                    label: selectedLabel,
                    slug: selectedSubject == miscKey ? null : selectedSubject,
                    accent: accent,
                    icon: selectedSubject == miscKey
                        ? Icons.shuffle_rounded
                        : (selectedDef?.materialIcon ?? Icons.school_outlined),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.sm,
                  ),
                  child: Text(
                    context.l10n.commonSubject,
                    style: AppTextStyles.label().copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xl,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 148,
                          mainAxisExtent: 84,
                          crossAxisSpacing: AppSpacing.sm,
                          mainAxisSpacing: AppSpacing.sm,
                        ),
                    itemCount: subjects.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return _LandscapeSubjectCard(
                          label: context.l10n.bcMisc,
                          selected: selectedSubject == miscKey,
                          accent: AppColors.primary,
                          icon: Icons.shuffle_rounded,
                          onTap: () => onSelect(miscKey),
                        );
                      }
                      final subject = subjects[i - 1];
                      final def = SubjectConstants.bySlug(subject.subject);
                      return _LandscapeSubjectCard(
                        label: subject.displayName,
                        slug: subject.subject,
                        selected: selectedSubject == subject.subject,
                        accent: def?.accentColor ?? AppColors.primary,
                        icon: def?.materialIcon ?? Icons.school_outlined,
                        onTap: () => onSelect(subject.subject),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SelectedSubjectHighlight extends StatelessWidget {
  const _SelectedSubjectHighlight({
    required this.label,
    required this.accent,
    required this.icon,
    this.slug,
  });

  final String? label;
  final String? slug;
  final Color accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = label != null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: selected ? (isDark ? 0.24 : 0.14) : 0.06),
            accent.withValues(alpha: selected ? (isDark ? 0.10 : 0.04) : 0.02),
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: selected
              ? accent.withValues(alpha: 0.45)
              : (isDark ? AppColors.borderDark : AppColors.borderLight),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.22 : 0.14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: selected
                ? (slug == null
                      ? Icon(icon, size: 32, color: accent)
                      : SubjectIcon(
                          subjectSlug: slug!,
                          color: accent,
                          fallbackIcon: icon,
                          size: 36,
                        ))
                : Icon(
                    Icons.touch_app_outlined,
                    size: 28,
                    color: scheme.onSurfaceVariant,
                  ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selected ? label! : context.l10n.bcPick,
                  style: AppTextStyles.h3().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.commonSubject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LandscapeSubjectCard extends StatelessWidget {
  const _LandscapeSubjectCard({
    required this.label,
    required this.selected,
    required this.accent,
    required this.icon,
    required this.onTap,
    this.slug,
  });

  final String label;
  final String? slug;
  final bool selected;
  final Color accent;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
          : scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: selected
                  ? accent
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              width: selected ? 2 : 0.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (slug == null)
                  Icon(icon, size: 22, color: accent)
                else
                  SubjectIcon(
                    subjectSlug: slug!,
                    color: accent,
                    fallbackIcon: icon,
                    size: 24,
                  ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption().copyWith(
                    color: scheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    height: 1.2,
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
