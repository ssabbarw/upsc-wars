import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../../community/domain/entities/community_user.dart';
import '../../community/providers/community_providers.dart';
import '../../community/screens/community_screen.dart';
import '../../community/widgets/admin_bot_label.dart';
import '../providers/chat_providers.dart';
import '../widgets/chat_thread_view.dart';

class ChatThreadScreen extends HookConsumerWidget {
  const ChatThreadScreen({
    super.key,
    required this.chatId,
    required this.peerEmail,
    required this.peerDisplayName,
    this.peerPhotoUrl,
  });

  final String chatId;
  final String peerEmail;
  final String peerDisplayName;
  final String? peerPhotoUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> openPeerProfile() async {
      final me = ref.read(currentUserEmailProvider);
      final repo = ref.read(communityRepositoryProvider);
      final loaded = await repo.fetchCommunityUserByEmail(peerEmail);
      final user =
          loaded ??
          _fallbackPeerCommunityUser(
            peerEmail: peerEmail,
            peerDisplayName: peerDisplayName,
            peerPhotoUrl: peerPhotoUrl,
          );
      if (!context.mounted) return;
      await showCommunityUserProfileSheet(
        context,
        ref,
        user,
        currentUserEmail: me,
        hideSendMessage: true,
        confirmBlockClosesChat: true,
        onBlockedFromChat: () {
          if (context.mounted) context.go('/');
        },
      );
    }

    final canPop = context.canPop();
    void leaveThread() {
      if (canPop) {
        context.pop();
      } else {
        context.go('/chats');
      }
    }

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        leaveThread();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: leaveThread,
          ),
          title: InkWell(
            onTap: () => unawaited(openPeerProfile()),
            child: Row(
              children: [
                TappableCircularAvatar(
                  imageUrl: peerPhotoUrl,
                  displayName: peerDisplayName,
                  size: 34,
                  enableImageTap: false,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          peerDisplayName,
                          style: AppTextStyles.label(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AdminBotLabel(email: peerEmail),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        body: ChatThreadView(
          chatId: chatId,
          peerEmail: peerEmail,
        ),
      ),
    );
  }
}

CommunityUser _fallbackPeerCommunityUser({
  required String peerEmail,
  required String peerDisplayName,
  String? peerPhotoUrl,
}) {
  return CommunityUser(
    email: peerEmail.toLowerCase().trim(),
    name: peerDisplayName,
    photoUrl: AppConstants.customProfilePhotoUrl(peerPhotoUrl),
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
