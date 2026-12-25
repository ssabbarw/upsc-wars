import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/presentation/user_display_name.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../../community/domain/entities/community_user.dart';
import '../../community/widgets/admin_bot_label.dart';
import '../domain/daily_ca_rank_models.dart';
import '../domain/daily_ca_scoring.dart';
import 'daily_ca_podium_medal.dart';
import 'daily_ca_rank_profile.dart';
import '../../../l10n/l10n.dart';

/// Top 100 snapshot plus a sticky "you" row when you are outside the list.
class DailyCaLeaderboardView extends ConsumerWidget {
  const DailyCaLeaderboardView({
    super.key,
    required this.lb,
    required this.dateId,
    required this.myUid,
    required this.questionCount,
    this.mySubmission,
    this.isFrozen = false,
  });

  final DailyCaLeaderboard lb;
  final String dateId;
  final String myUid;
  final int questionCount;
  final DailyCaSubmission? mySubmission;
  final bool isFrozen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final top = lb.top;
    final podium = top.take(3).toList();
    final profiles =
        ref
            .watch(
              dailyCaRankProfilesProvider(
                DailyCaRankEmails([
                  for (final entry in top) entry.email,
                  mySubmission?.email,
                ]),
              ),
            )
            .asData
            ?.value ??
        const <String, CommunityUser>{};
    void openProfile(DailyCaLeaderboardEntry entry) {
      openDailyCaRankProfile(context, ref, entry, profiles: profiles);
    }
    // Everyone stays in the list. The podium is a highlight, not a replacement
    // for ranks 1–3, so three joiners are still three rows.

    DailyCaLeaderboardEntry? meEntry;
    for (final e in top) {
      if (e.uid == myUid) {
        meEntry = e;
        break;
      }
    }
    final meOutside =
        meEntry == null &&
        mySubmission != null &&
        mySubmission!.hasOfficialRank;

    DateTime? parsed;
    try {
      parsed = DateTime.parse(dateId);
    } on Object {
      parsed = null;
    }
    final dateLabel = parsed == null
        ? dateId
        : DateFormat('d MMM yyyy', 'en').format(parsed);

    final landscape = AppBreakpoints.isLandscapeTablet(
      MediaQuery.sizeOf(context),
    );
    final header = _Header(
      dateLabel: dateLabel,
      joined: lb.participantCount,
      podium: podium,
      questionCount: questionCount,
      myUid: myUid,
      isFrozen: isFrozen,
      landscape: landscape,
      profiles: profiles,
      onOpenProfile: openProfile,
    );
    double listSidePad(double maxWidth) {
      const listMaxWidth = 560.0;
      final extraPad = (maxWidth - listMaxWidth) / 2;
      return landscape
          ? (extraPad > AppSpacing.lg ? extraPad : AppSpacing.lg)
          : 16.0;
    }

    final list = LayoutBuilder(
      builder: (context, constraints) {
        final sidePad = listSidePad(constraints.maxWidth);
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (!landscape) SliverToBoxAdapter(child: header),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sidePad,
                landscape ? AppSpacing.sm : 12,
                sidePad,
                landscape ? AppSpacing.xl : 100,
              ),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, i) {
                  final e = top[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RowCard(
                      entry: e,
                      questionCount: questionCount,
                      isMe: e.uid == myUid,
                      photoUrl: dailyCaRankPhotoUrl(e, profiles),
                      onTap: () => openProfile(e),
                    ),
                  );
                }, childCount: top.length),
              ),
            ),
          ],
        );
      },
    );
    final myRankEntry = mySubmission == null
        ? null
        : DailyCaLeaderboardEntry(
            uid: mySubmission!.uid,
            displayName: mySubmission!.displayName ?? 'You',
            score: mySubmission!.score,
            elapsedMs: mySubmission!.elapsedMs,
            air: mySubmission!.air ?? 0,
            percentile: mySubmission!.percentile,
            correct: mySubmission!.correct,
            wrong: mySubmission!.wrong,
            unanswered: mySubmission!.unanswered,
            email: mySubmission!.email,
          );
    final stickyYou = meOutside && myRankEntry != null
        ? Material(
            elevation: 8,
            color: scheme.surface,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: _RowCard(
                  entry: myRankEntry,
                  questionCount: questionCount,
                  isMe: true,
                  photoUrl: dailyCaRankPhotoUrl(myRankEntry, profiles),
                  onTap: () => openProfile(myRankEntry),
                ),
              ),
            ),
          )
        : null;

    if (landscape) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 5, child: header),
          Expanded(
            flex: 6,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final sidePad = listSidePad(constraints.maxWidth);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        sidePad,
                        AppSpacing.lg,
                        sidePad,
                        AppSpacing.sm,
                      ),
                      child: const _ListHeader(),
                    ),
                    Expanded(child: list),
                    ?stickyYou,
                  ],
                );
              },
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Expanded(child: list),
        ?stickyYou,
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.dateLabel,
    required this.joined,
    required this.podium,
    required this.questionCount,
    required this.myUid,
    required this.isFrozen,
    required this.profiles,
    required this.onOpenProfile,
    this.landscape = false,
  });

  final String dateLabel;
  final int joined;
  final List<DailyCaLeaderboardEntry> podium;
  final int questionCount;
  final String myUid;
  final bool isFrozen;
  final bool landscape;
  final Map<String, CommunityUser> profiles;
  final ValueChanged<DailyCaLeaderboardEntry> onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.infoBgDark : AppColors.infoText;
    final first = podium.isNotEmpty ? podium.first : null;
    final second = podium.length > 1 ? podium[1] : null;
    final third = podium.length > 2 ? podium[2] : null;

    final body = Padding(
      padding: EdgeInsets.fromLTRB(
        landscape ? AppSpacing.lg : 20,
        landscape ? AppSpacing.lg : 8,
        landscape ? AppSpacing.lg : 20,
        landscape ? AppSpacing.lg : 24,
      ),
      child: Column(
        mainAxisAlignment: landscape
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          Text(
            dateLabel.toUpperCase(),
            style: AppTextStyles.caption().copyWith(
              color: Colors.white70,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.dcaJoinedCount(joined),
            style: AppTextStyles.bodySm().copyWith(color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            isFrozen
                ? context.l10n.dcaChampionLocked
                : context.l10n.dcaPullRefresh,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption().copyWith(
              color: Colors.white70,
              height: 1.35,
            ),
          ),
          SizedBox(height: landscape ? AppSpacing.xl : 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final column = constraints.maxWidth / 3;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _PodiumSeat(
                      place: 2,
                      entry: second,
                      questionCount: questionCount,
                      highlight: second?.uid == myUid,
                      columnWidth: column,
                      photoUrl: second == null
                          ? null
                          : dailyCaRankPhotoUrl(second, profiles),
                      onTap: second == null
                          ? null
                          : () => onOpenProfile(second),
                    ),
                  ),
                  Expanded(
                    child: _PodiumSeat(
                      place: 1,
                      entry: first,
                      questionCount: questionCount,
                      highlight: first?.uid == myUid,
                      columnWidth: column,
                      tall: true,
                      photoUrl: first == null
                          ? null
                          : dailyCaRankPhotoUrl(first, profiles),
                      onTap: first == null ? null : () => onOpenProfile(first),
                    ),
                  ),
                  Expanded(
                    child: _PodiumSeat(
                      place: 3,
                      entry: third,
                      questionCount: questionCount,
                      highlight: third?.uid == myUid,
                      columnWidth: column,
                      photoUrl: third == null
                          ? null
                          : dailyCaRankPhotoUrl(third, profiles),
                      onTap: third == null ? null : () => onOpenProfile(third),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );

    return ColoredBox(
      color: bg,
      child: landscape ? SizedBox.expand(child: body) : body,
    );
  }
}

class _PodiumSeat extends StatelessWidget {
  const _PodiumSeat({
    required this.place,
    required this.entry,
    required this.questionCount,
    required this.highlight,
    required this.columnWidth,
    this.photoUrl,
    this.onTap,
    this.tall = false,
  });

  final int place;
  final DailyCaLeaderboardEntry? entry;
  final int questionCount;
  final bool highlight;
  final double columnWidth;
  final String? photoUrl;
  final VoidCallback? onTap;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final name = (entry?.displayName ?? '').trim();
    final label = name.isEmpty ? '—' : capitalizePersonName(name);
    final maxPts = DailyCaScoring.maxPoints(questionCount);
    final medal = DailyCaPodiumMedal.widthForColumn(
      columnWidth: columnWidth,
      cap: tall ? 72 : 56,
    );
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            DailyCaPodiumMedal(place: place, width: medal),
            const SizedBox(height: 8),
            if (entry != null)
              TappableCircularAvatar(
                imageUrl: photoUrl,
                displayName: label,
                size: 36,
                enableImageTap: false,
              )
            else
              const SizedBox(height: 36),
            SizedBox(
              height: 8,
              child: highlight
                  ? Center(
                      child: Container(
                        width: 18,
                        height: 3,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    )
                  : null,
            ),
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
                        color: Colors.white,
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
              child: Text(
                entry == null
                    ? ''
                    : entry!.score.toStringAsFixed(2) +
                          (maxPts > 0 ? '/${maxPts.toStringAsFixed(0)}' : ''),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppTextStyles.caption().copyWith(color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final columnStyle = AppTextStyles.caption().copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.6,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.dcaAllRanks,
          style: AppTextStyles.h3().copyWith(
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(context.l10n.dcaColRank, style: columnStyle),
              ),
              const SizedBox(width: 8),
              const SizedBox(width: 32),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.l10n.dcaColName, style: columnStyle),
              ),
              Text(context.l10n.dcaColScore, style: columnStyle),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Divider(height: 1, color: scheme.outlineVariant),
      ],
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.entry,
    required this.questionCount,
    required this.isMe,
    required this.onTap,
    this.photoUrl,
  });

  final DailyCaLeaderboardEntry entry;
  final int questionCount;
  final bool isMe;
  final String? photoUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxPts = DailyCaScoring.maxPoints(questionCount);
    final name = entry.displayName.trim().isEmpty
        ? 'Aspirant'
        : capitalizePersonName(entry.displayName);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isMe
                ? AppColors.primary.withValues(alpha: 0.12)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: isMe
                ? Border.all(color: AppColors.primary.withValues(alpha: 0.4))
                : null,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${entry.air}',
                    maxLines: 1,
                    style: AppTextStyles.label().copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TappableCircularAvatar(
                imageUrl: photoUrl,
                displayName: name,
                size: 32,
                enableImageTap: false,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        isMe ? '$name (you)' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySm().copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    AdminBotLabel(uid: entry.uid),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entry.score.toStringAsFixed(2) +
                    (maxPts > 0 ? '/${maxPts.toStringAsFixed(0)}' : ''),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: AppTextStyles.label().copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
