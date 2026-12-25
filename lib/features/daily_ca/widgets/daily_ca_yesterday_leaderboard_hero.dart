import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/presentation/user_display_name.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/auth/ensure_account_sign_in.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../../community/domain/entities/community_user.dart';
import '../../community/widgets/admin_bot_label.dart';
import '../../home/providers/auth_providers.dart';
import '../daily_ca_admin_constants.dart';
import '../domain/daily_ca_rank_models.dart';
import '../domain/daily_ca_schedule.dart';
import '../domain/daily_ca_scoring.dart';
import '../providers/daily_ca_providers.dart';
import 'daily_ca_podium_medal.dart';
import 'daily_ca_rank_profile.dart';
import '../../../l10n/l10n.dart';

String _heroPrimaryLine(
  BuildContext context, {
  required bool liveToday,
  required bool published,
  required bool isToday,
  required bool ranksKnown,
  required String dateLabel,
  required int count,
}) {
  if (isToday && !published) return context.l10n.dcaTodayOpens;
  if (liveToday) {
    return context.l10n.dcaTestBasedOnNews(dateLabel, ranksKnown ? count : 0);
  }
  return context.l10n.dcaRanksFromDate(dateLabel);
}

String _heroSecondaryLine(
  BuildContext context, {
  required bool liveToday,
  required bool attempted,
  required bool ranksKnown,
  required int count,
}) {
  if (liveToday && !attempted) return context.l10n.dcaLiveFeatureRanks;
  if (ranksKnown) return context.l10n.dcaJoinedCount(count);
  return '';
}

/// Podium for one Daily CA paper. [contentIso] is the news date of the paper
/// the date strip has centered.
class DailyCaYesterdayLeaderboardHero extends ConsumerWidget {
  const DailyCaYesterdayLeaderboardHero({
    super.key,
    required this.contentIso,
    this.compact = false,
  });

  /// News date (`YYYY-MM-DD`) whose ranks this card shows.
  final String contentIso;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lb = ref.watch(dailyCaLeaderboardProvider(contentIso)).asData?.value;
    final user = ref.watch(authStateChangesProvider).asData?.value;
    final accountSignedIn = AuthSession.isAccountSignedIn(user);
    final myUid = user?.uid ?? '';
    final mine = accountSignedIn
        ? ref.watch(dailyCaMySubmissionProvider(contentIso)).asData?.value
        : null;
    final attemptedLocally =
        ref.watch(dailyCaDayCompletedProvider(contentIso)).asData?.value ??
        false;

    Future<void> signInForBoard() async {
      final ok = await ensureAccountSignedIn(
        context: context,
        ref: ref,
        reason: context.l10n.dcaSignInLeaderboard,
      );
      if (!ok) return;
      ref.invalidate(dailyCaLeaderboardProvider(contentIso));
      ref.invalidate(dailyCaMySubmissionProvider(contentIso));
    }

    final content = DailyCaSchedule.parseIsoDate(contentIso);
    final now = DailyCaSchedule.nowIst();
    final isToday = DailyCaSchedule.isTodaysPaper(content, referenceIst: now);

    return _HeroCard(
      lb: lb,
      dateId: contentIso,
      isToday: isToday,
      myUid: myUid,
      myAir: mine?.air,
      attempted: attemptedLocally || mine != null,
      compact: compact,
      locked: !accountSignedIn,
      onSignIn: () => unawaited(signInForBoard()),
    );
  }
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard({
    required this.lb,
    required this.dateId,
    required this.isToday,
    required this.myUid,
    required this.attempted,
    required this.compact,
    required this.locked,
    this.myAir,
    this.onSignIn,
  });

  final DailyCaLeaderboard? lb;
  final String dateId;
  final bool isToday;
  final String myUid;
  final bool attempted;
  final int? myAir;
  final bool compact;
  final bool locked;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.infoBgDark : AppColors.infoText;
    final top = lb?.top ?? const <DailyCaLeaderboardEntry>[];
    final podium = top.take(3).toList();
    final profiles = locked
        ? const <String, CommunityUser>{}
        : ref
                  .watch(
                    dailyCaRankProfilesProvider(
                      DailyCaRankEmails([
                        for (final entry in podium) entry.email,
                      ]),
                    ),
                  )
                  .asData
                  ?.value ??
              const <String, CommunityUser>{};
    void openProfile(DailyCaLeaderboardEntry? entry) {
      if (entry == null) return;
      openDailyCaRankProfile(context, ref, entry, profiles: profiles);
    }

    final first = podium.isNotEmpty ? podium[0] : null;
    final second = podium.length > 1 ? podium[1] : null;
    final third = podium.length > 2 ? podium[2] : null;
    final qCount = lb?.questionCount ?? 0;
    final count = (lb?.participantCount ?? 0) > 0
        ? lb!.participantCount
        : top.length;
    final empty = top.isEmpty;
    final frozen = lb?.isFrozen ?? false;

    DateTime? contentDate;
    try {
      if (dateId.isNotEmpty) contentDate = DateTime.parse(dateId);
    } on Object {
      contentDate = null;
    }
    final dateLabel = contentDate == null
        ? dateId
        : DateFormat('d MMM').format(contentDate);
    final published =
        contentDate != null && DailyCaSchedule.isPublishedForDate(contentDate);
    final quizMorning = contentDate == null
        ? null
        : DailyCaSchedule.quizMorningDate(contentDate);
    final headline = quizMorning == null
        ? dateLabel
        : DateFormat('EEE, d MMM').format(quizMorning).toUpperCase();
    final marks = DailyCaScoring.maxPoints(qCount).round();
    final liveToday = isToday && published && !frozen;

    int? resolvedAir = myAir;
    if (resolvedAir == null && !locked && myUid.isNotEmpty) {
      for (final e in top) {
        if (e.uid == myUid) {
          resolvedAir = e.air;
          break;
        }
      }
    }

    final podiumRow = LayoutBuilder(
      builder: (context, constraints) {
        final column = constraints.maxWidth / 3;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _Seat(
                place: 2,
                entry: second,
                questionCount: qCount,
                highlight: second?.uid == myUid,
                compact: compact,
                columnWidth: column,
                photoUrl: second == null
                    ? null
                    : dailyCaRankPhotoUrl(second, profiles),
                onTap: second == null ? null : () => openProfile(second),
              ),
            ),
            Expanded(
              child: _Seat(
                place: 1,
                entry: first,
                questionCount: qCount,
                highlight: first?.uid == myUid,
                tall: true,
                compact: compact,
                columnWidth: column,
                photoUrl: first == null
                    ? null
                    : dailyCaRankPhotoUrl(first, profiles),
                onTap: first == null ? null : () => openProfile(first),
              ),
            ),
            Expanded(
              child: _Seat(
                place: 3,
                entry: third,
                questionCount: qCount,
                highlight: third?.uid == myUid,
                compact: compact,
                columnWidth: column,
                photoUrl: third == null
                    ? null
                    : dailyCaRankPhotoUrl(third, profiles),
                onTap: third == null ? null : () => openProfile(third),
              ),
            ),
          ],
        );
      },
    );
    final airLine = SizedBox(
      height: 16,
      child: resolvedAir == null
          ? null
          : Text(
              context.l10n.dcaYouAir(resolvedAir),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelSm().copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.onPrimary,
              ),
            ),
    );
    final footer = SizedBox(
      height: 16,
      child: locked
          ? null
          : !empty
          ? Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${context.l10n.dcaSeeAllRanks} →',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelSm().copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onPrimary,
                ),
              ),
            )
          : isToday && lb != null
          ? Text(
              context.l10n.dcaFinishToAppear,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption().copyWith(
                color: AppColors.onPrimary.withValues(alpha: 0.75),
              ),
            )
          : null,
    );

    if (locked) {
      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSignIn,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? AppSpacing.md : AppSpacing.lg,
              compact ? AppSpacing.md : AppSpacing.lg,
              compact ? AppSpacing.md : AppSpacing.lg,
              compact ? AppSpacing.md : AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption().copyWith(
                    color: AppColors.onPrimary.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  qCount > 0
                      ? context.l10n.dcaPaperMeta(qCount, marks)
                      : context.l10n.dcaPaperMetaPlain,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label().copyWith(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.onPrimary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.lock_rounded,
                            color: AppColors.infoText,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              context.l10n.lbSignIn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.labelSm().copyWith(
                                color: AppColors.infoText,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InkWell(
            onTap: empty
                ? null
                : () => context.push(dailyCaLeaderboardRoute(dateId)),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? AppSpacing.md : AppSpacing.lg,
                compact ? AppSpacing.sm : AppSpacing.md,
                compact ? AppSpacing.md : AppSpacing.lg,
                compact ? AppSpacing.md : AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Fixed slots so a line that arrives with the leaderboard
                  // does not change the card height while the date strip moves.
                  SizedBox(
                    height: 20,
                    child: Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 20,
                    child: Text(
                      qCount > 0
                          ? context.l10n.dcaPaperMeta(qCount, marks)
                          : context.l10n.dcaPaperMetaPlain,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label().copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: 32,
                    child: Text(
                      _heroPrimaryLine(
                        context,
                        liveToday: liveToday,
                        published: published,
                        isToday: isToday,
                        ranksKnown: lb != null,
                        dateLabel: dateLabel,
                        count: count,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 16,
                    child: Text(
                      _heroSecondaryLine(
                        context,
                        liveToday: liveToday,
                        attempted: attempted,
                        ranksKnown: lb != null && !empty,
                        count: count,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                  SizedBox(height: compact ? 12 : 16),
                  podiumRow,
                  const SizedBox(height: 8),
                  airLine,
                  footer,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({
    required this.place,
    required this.entry,
    required this.questionCount,
    required this.highlight,
    required this.compact,
    required this.columnWidth,
    this.photoUrl,
    this.onTap,
    this.tall = false,
  });

  final int place;
  final DailyCaLeaderboardEntry? entry;
  final int questionCount;
  final bool highlight;
  final bool compact;
  final double columnWidth;
  final String? photoUrl;
  final VoidCallback? onTap;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final name = (entry?.displayName ?? '').trim();
    final label = name.isEmpty ? '—' : capitalizePersonName(name);
    final maxPts = DailyCaScoring.maxPoints(questionCount);
    final cap = compact ? (tall ? 48.0 : 40.0) : (tall ? 56.0 : 46.0);
    final size = DailyCaPodiumMedal.widthForColumn(
      columnWidth: columnWidth,
      cap: cap,
    );
    final badge = size * 0.4;
    final stackHeight = size + badge * 0.35;
    final emoji = switch (place) {
      1 => '👑',
      2 => '🥈',
      _ => '🥉',
    };
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            SizedBox(
              width: size,
              height: stackHeight,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: highlight
                            ? AppColors.onPrimary
                            : AppColors.onPrimary.withValues(alpha: 0.35),
                        width: highlight ? 2 : 1,
                      ),
                    ),
                    child: TappableCircularAvatar(
                      imageUrl: photoUrl,
                      displayName: label,
                      size: size,
                      enableImageTap: false,
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: badge,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Text(
                        emoji,
                        style: TextStyle(fontSize: badge, height: 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 16,
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (entry != null) AdminBotLabel(uid: entry!.uid),
                ],
              ),
            ),
            SizedBox(
              height: 16,
              width: double.infinity,
              child: entry == null
                  ? null
                  : Text(
                      entry!.score.toStringAsFixed(1) +
                          (maxPts > 0 ? '/${maxPts.toStringAsFixed(0)}' : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.caption().copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.7),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
