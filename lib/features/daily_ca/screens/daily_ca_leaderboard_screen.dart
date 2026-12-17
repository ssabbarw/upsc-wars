import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/auth/ensure_account_sign_in.dart';
import '../../home/providers/auth_providers.dart';
import '../providers/daily_ca_providers.dart';
import '../widgets/daily_ca_leaderboard_view.dart';
import '../widgets/daily_ca_podium_medal.dart';
import '../../../l10n/l10n.dart';

class DailyCaLeaderboardScreen extends ConsumerWidget {
  const DailyCaLeaderboardScreen({super.key, required this.dateId});

  final String dateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateChangesProvider).asData?.value;
    final accountSignedIn = AuthSession.isAccountSignedIn(user);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: Text(
          'Paper ranks',
          style: AppTextStyles.h3().copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: accountSignedIn
          ? _SignedInRanksBody(dateId: dateId)
          : _SignInForRanksBody(
              dateId: dateId,
              onSignedIn: () {
                ref.invalidate(dailyCaLeaderboardProvider(dateId));
                ref.invalidate(dailyCaMySubmissionProvider(dateId));
              },
            ),
    );
  }
}

class _SignInForRanksBody extends ConsumerWidget {
  const _SignInForRanksBody({required this.dateId, required this.onSignedIn});

  final String dateId;
  final VoidCallback onSignedIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final header = isDark ? AppColors.infoBgDark : AppColors.infoText;
    final ink = isDark ? AppColors.infoTextDark : AppColors.infoText;
    final wash = isDark ? AppColors.infoBgDark : AppColors.infoBg;

    DateTime? parsed;
    try {
      if (dateId.isNotEmpty) parsed = DateTime.parse(dateId);
    } on Object {
      parsed = null;
    }
    final dateLabel = parsed == null
        ? dateId
        : DateFormat('d MMM yyyy').format(parsed);

    return Column(
      children: [
        ColoredBox(
          color: header,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.sm,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            child: Column(
              children: [
                Text(
                  dateLabel.toUpperCase(),
                  style: AppTextStyles.caption().copyWith(
                    color: AppColors.onPrimary.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final column = constraints.maxWidth / 3;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: _GhostSeat(
                            place: 2,
                            height: 36,
                            columnWidth: column,
                          ),
                        ),
                        Expanded(
                          child: _GhostSeat(
                            place: 1,
                            height: 56,
                            columnWidth: column,
                            tall: true,
                          ),
                        ),
                        Expanded(
                          child: _GhostSeat(
                            place: 3,
                            height: 28,
                            columnWidth: column,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xxl,
              AppSpacing.xxxl,
              AppSpacing.xxl,
              AppSpacing.lg,
            ),
            child: Column(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: wash,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Icon(Icons.lock_rounded, color: ink, size: 28),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  context.l10n.lbSignIn,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.h2().copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  context.l10n.dcaSignInRanksHint,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () async {
                    final ok = await ensureAccountSignedIn(
                      context: context,
                      ref: ref,
                      reason: context.l10n.dcaSignInLeaderboard,
                    );
                    if (!ok || !context.mounted) return;
                    onSignedIn();
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                  ),
                  child: Text(context.l10n.cpSignIn),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GhostSeat extends StatelessWidget {
  const _GhostSeat({
    required this.place,
    required this.height,
    required this.columnWidth,
    this.tall = false,
  });

  final int place;
  final double height;
  final double columnWidth;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final medal = DailyCaPodiumMedal.widthForColumn(
      columnWidth: columnWidth,
      cap: tall ? 72 : 56,
    );
    return Column(
      children: [
        DailyCaPodiumMedal(place: place, width: medal),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: tall ? 18 : 14,
          height: 8,
          decoration: BoxDecoration(
            color: AppColors.onPrimary.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: columnWidth < 52 ? columnWidth * 0.7 : 44,
          height: height,
          decoration: BoxDecoration(
            color: AppColors.onPrimary.withValues(alpha: 0.12),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.sm),
            ),
          ),
        ),
      ],
    );
  }
}

class _SignedInRanksBody extends ConsumerWidget {
  const _SignedInRanksBody({required this.dateId});

  final String dateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lbAsync = ref.watch(dailyCaLeaderboardProvider(dateId));
    final mineAsync = ref.watch(dailyCaMySubmissionProvider(dateId));
    final myUid = ref.watch(authStateChangesProvider).asData?.value?.uid ?? '';
    final scheme = Theme.of(context).colorScheme;

    Future<void> refresh() async {
      ref.invalidate(dailyCaLeaderboardProvider(dateId));
      ref.invalidate(dailyCaMySubmissionProvider(dateId));
      await Future.wait([
        ref.read(dailyCaLeaderboardProvider(dateId).future),
        ref.read(dailyCaMySubmissionProvider(dateId).future),
      ]);
    }

    return lbAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          '$e',
          style: AppTextStyles.bodySm().copyWith(color: AppColors.wrong),
        ),
      ),
      data: (lb) {
        if (lb == null || lb.top.isEmpty) {
          return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: MediaQuery.sizeOf(context).height * 0.3),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    context.l10n.dcaNoRanks,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body().copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: refresh,
          child: DailyCaLeaderboardView(
            lb: lb,
            dateId: dateId,
            myUid: myUid,
            questionCount: lb.questionCount,
            mySubmission: mineAsync.asData?.value,
            isFrozen: lb.isFrozen,
          ),
        );
      },
    );
  }
}
