import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/presentation/user_display_name.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../community/domain/entities/community_user.dart';
import '../../community/providers/community_providers.dart';
import '../../community/widgets/community_user_profile_sheet.dart';
import '../../home/providers/auth_providers.dart';
import '../domain/daily_ca_rank_models.dart';
import '../../../l10n/l10n.dart';

/// Stable family key for the community profiles behind a set of rank emails.
class DailyCaRankEmails {
  DailyCaRankEmails(Iterable<String?> raw)
    : emails = ({
        for (final email in raw)
          if ((email ?? '').trim().isNotEmpty) email!.trim().toLowerCase(),
      }.toList()..sort());

  final List<String> emails;

  @override
  bool operator ==(Object other) =>
      other is DailyCaRankEmails && listEquals(emails, other.emails);

  @override
  int get hashCode => Object.hashAll(emails);
}

/// Community profiles for ranked Daily CA users, keyed by lowercase email.
final dailyCaRankProfilesProvider = FutureProvider.autoDispose
    .family<Map<String, CommunityUser>, DailyCaRankEmails>((ref, key) async {
      if (key.emails.isEmpty) return const {};
      return ref
          .read(communityRepositoryProvider)
          .fetchCommunityUsersByEmails(key.emails);
    });

CommunityUser dailyCaFallbackCommunityUser(DailyCaLeaderboardEntry entry) {
  final email = (entry.email ?? '').trim().toLowerCase();
  final name = entry.displayName.trim();
  return CommunityUser(
    email: email,
    name: name.isEmpty ? 'Aspirant' : capitalizePersonName(name),
    photoUrl: AppConstants.customProfilePhotoUrl(null),
    lastOnlineTime: 0,
    acceptingBattleInvites: true,
    isInBattleTill: null,
    appVersion: null,
    telegram: null,
    instagram: null,
    optionalContact: null,
    status: null,
    openChallengeTimestamp: null,
    openChallengeSubject: null,
  );
}

String? dailyCaRankPhotoUrl(
  DailyCaLeaderboardEntry entry,
  Map<String, CommunityUser> profiles,
) {
  final email = (entry.email ?? '').trim().toLowerCase();
  if (email.isEmpty) return null;
  return profiles[email]?.photoUrl;
}

/// Opens the same community contact sheet used by Recently online.
Future<void> openDailyCaRankProfile(
  BuildContext context,
  WidgetRef ref,
  DailyCaLeaderboardEntry entry, {
  Map<String, CommunityUser>? profiles,
}) async {
  final email = (entry.email ?? '').trim().toLowerCase();
  if (email.isEmpty) {
    if (context.mounted) {
      AppToast.showText(context, context.l10n.dcaProfileUnavailable);
    }
    return;
  }

  var user = profiles?[email] ?? dailyCaFallbackCommunityUser(entry);
  if (profiles?[email] == null) {
    try {
      final fresh = await ref
          .read(communityRepositoryProvider)
          .fetchCommunityUserByEmail(email);
      if (fresh != null) user = fresh;
    } on Object {
      // Keep the rank name and initials if the community profile cannot load.
    }
  }
  if (!context.mounted) return;
  final me =
      AuthSession.emailOf(ref.read(authStateChangesProvider).asData?.value) ??
      AuthSession.currentEmail();
  await showCommunityUserProfileSheet(context, ref, user, currentUserEmail: me);
}
