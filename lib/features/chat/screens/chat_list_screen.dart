import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../../community/widgets/admin_bot_label.dart';
import '../domain/entities/chat_thread_route_payload.dart';
import '../providers/chat_providers.dart';
import '../../../l10n/l10n.dart';

class ChatListScreen extends HookConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadsAsync = ref.watch(filteredChatThreadsProvider);
    final me = ref.watch(currentUserEmailProvider);
    final scheme = Theme.of(context).colorScheme;
    void leaveList() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/community');
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        leaveList();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.chatListTitle, style: AppTextStyles.h3()),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: leaveList,
          ),
        ),
        body: threadsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: OutlinedButton(
              onPressed: () => ref.invalidate(chatThreadsProvider),
              child: Text(context.l10n.commonRetry),
            ),
          ),
          data: (threads) {
            if (threads.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.chatNone,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyMd().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      OutlinedButton.icon(
                        onPressed: () => context.go('/community'),
                        icon: const Icon(Icons.groups_outlined),
                        label: const Text('Browse Community'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final peerProfiles =
                ref.watch(chatPeerProfilesProvider).value ?? const {};
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: threads.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final thread = threads[index];
                final peerEmail = peerEmailForThread(thread, me);
                final profile = peerProfiles[peerEmail];
                final peerName = profile?.name ?? 'UPSC Warrior';
                final peerPhotoUrl = profile?.photoUrl;
                final subtitle =
                    thread.lastMessageText ?? appL10n.chatStartConv;
                final unread = thread.unreadCount;
                return Material(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      context.push(
                        '/chat/${thread.chatId}',
                        extra: ChatThreadRoutePayload(
                          peerEmail: peerEmail,
                          peerDisplayName: peerName,
                          peerPhotoUrl: peerPhotoUrl,
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          TappableCircularAvatar(
                            imageUrl: peerPhotoUrl,
                            displayName: peerName,
                            size: 42,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        peerName,
                                        style: AppTextStyles.label().copyWith(
                                          fontWeight: unread > 0
                                              ? FontWeight.w700
                                              : null,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    AdminBotLabel(email: peerEmail),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodySm().copyWith(
                                    color: unread > 0
                                        ? scheme.onSurface
                                        : scheme.onSurfaceVariant,
                                    fontWeight: unread > 0
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _formatTime(
                                  thread.lastMessageAt ?? thread.updatedAt,
                                ),
                                style: AppTextStyles.caption().copyWith(
                                  color: unread > 0
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (unread > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    unread > 99 ? '99+' : '$unread',
                                    style: AppTextStyles.caption().copyWith(
                                      color: scheme.onPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

String _formatTime(int millis) {
  if (millis <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return DateFormat('hh:mm a').format(dt);
  if (diff == 1) return 'Yesterday';
  if (dt.year == now.year) return DateFormat('dd MMM').format(dt);
  return DateFormat('dd MMM yy').format(dt);
}
