import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../community/providers/user_block_providers.dart';
import '../domain/entities/chat_message.dart';
import '../providers/chat_providers.dart';

/// Shared, lightweight chat thread body used by both [ChatThreadScreen] and
/// the post-battle chat bottom sheet.
///
/// Design priorities:
/// - Instant optimistic send with per-message retry
/// - Reversed list so chats open immediately at the latest message
/// - On-demand pagination ("Load older messages") to keep reads low
/// - Smart, debounced mark-read only when unread messages actually exist
/// - No typing indicator, no live online status, no read receipts or reactions
class ChatThreadView extends HookConsumerWidget {
  const ChatThreadView({
    super.key,
    required this.chatId,
    required this.peerEmail,
    this.listPadding = const EdgeInsets.all(AppSpacing.md),
    this.compact = false,
  });

  final String chatId;
  final String peerEmail;
  final EdgeInsets listPadding;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final peerNorm = peerEmail.trim().toLowerCase();
    final me = ref.watch(currentUserEmailProvider);
    final meNorm = (me ?? '').trim().toLowerCase();

    final rtdbEmailAsync = ref.watch(chatRtdbEmailProvider);
    final rtdbEmail = rtdbEmailAsync.value;
    final rtdbReady = rtdbEmail != null && rtdbEmail.isNotEmpty;

    final messagesAsync = rtdbReady
        ? ref.watch(chatMessagesProvider(chatId))
        : const AsyncLoading<List<ChatMessage>>();
    final iBlockedPeer = ref.watch(isPeerBlockedProvider(peerNorm));

    final input = useTextEditingController();
    final scroll = useScrollController();
    final olderMessages = useState<List<ChatMessage>>(const []);
    final pendingMessages = useState<List<ChatMessage>>(const []);
    final hasMoreOlder = useState<bool>(true);
    final isLoadingOlder = useState<bool>(false);
    final markReadTimer = useRef<Timer?>(null);
    final pendingMarkRead = useRef<bool>(false);
    final lastSeenPeerMsgId = useRef<String?>(null);
    final didInitMarkRead = useRef<bool>(false);

    // Clear thread unread on open (only if this thread actually has unread messages).
    useEffect(() {
      if (!rtdbReady) return null;
      if (!didInitMarkRead.value) {
        didInitMarkRead.value = true;
        unawaited(
          ref
              .read(chatComposerProvider.notifier)
              .markRead(chatId, onlyIfUnread: true),
        );
      }
      final composer = ref.read(chatComposerProvider.notifier);
      return () {
        markReadTimer.value?.cancel();
        if (pendingMarkRead.value) {
          pendingMarkRead.value = false;
          unawaited(composer.markRead(chatId));
        }
      };
    }, [chatId, rtdbReady]);

    final liveMessages = messagesAsync.value;

    // Reset local pagination/pending state if the active chatId changes.
    useEffect(() {
      olderMessages.value = const [];
      pendingMessages.value = const [];
      hasMoreOlder.value = true;
      isLoadingOlder.value = false;
      lastSeenPeerMsgId.value = null;
      didInitMarkRead.value = false;
      return null;
    }, [chatId]);

    // Drop optimistic bubbles once RTDB echoes the real message with the same id.
    useEffect(() {
      if (liveMessages == null || pendingMessages.value.isEmpty) return null;
      final liveIds = {for (final m in liveMessages) m.id};
      final remaining = pendingMessages.value
          .where((p) => !liveIds.contains(p.id))
          .toList();
      if (remaining.length != pendingMessages.value.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          pendingMessages.value = remaining;
        });
      }
      return null;
    }, [liveMessages]);

    // Debounced mark-read when a new message from the peer arrives while open.
    useEffect(() {
      if (!rtdbReady || liveMessages == null || liveMessages.isEmpty) {
        return null;
      }
      ChatMessage? latestPeer;
      for (var i = liveMessages.length - 1; i >= 0; i--) {
        if (liveMessages[i].senderEmail.trim().toLowerCase() != meNorm) {
          latestPeer = liveMessages[i];
          break;
        }
      }
      if (latestPeer == null) return null;
      final prevId = lastSeenPeerMsgId.value;
      lastSeenPeerMsgId.value = latestPeer.id;
      if (prevId != null && prevId != latestPeer.id) {
        pendingMarkRead.value = true;
        markReadTimer.value?.cancel();
        markReadTimer.value = Timer(const Duration(milliseconds: 1200), () {
          pendingMarkRead.value = false;
          unawaited(ref.read(chatComposerProvider.notifier).markRead(chatId));
        });
      }
      return null;
    }, [liveMessages, rtdbReady, meNorm]);

    // Merge older + live + optimistic messages without duplicates.
    final mergedMessages = useMemoized(() {
      final byId = <String, ChatMessage>{};
      for (final m in olderMessages.value) {
        byId[m.id] = m;
      }
      if (liveMessages != null) {
        for (final m in liveMessages) {
          byId[m.id] = m;
        }
      }
      for (final m in pendingMessages.value) {
        byId.putIfAbsent(m.id, () => m);
      }
      final list = byId.values.toList()
        ..sort((a, b) {
          final byTime = a.createdAt.compareTo(b.createdAt);
          if (byTime != 0) return byTime;
          return a.id.compareTo(b.id);
        });
      return list;
    }, [olderMessages.value, liveMessages, pendingMessages.value]);

    final visibleMessages = useMemoized(() {
      if (!iBlockedPeer) return mergedMessages;
      return mergedMessages
          .where((m) => m.senderEmail.trim().toLowerCase() != peerNorm)
          .toList();
    }, [mergedMessages, iBlockedPeer, peerNorm]);

    final canShowLoadOlder =
        hasMoreOlder.value &&
        ((liveMessages?.length ?? 0) >= chatInitialMessageLimit ||
            olderMessages.value.isNotEmpty) &&
        mergedMessages.isNotEmpty;

    bool threadKnownToExist() {
      if (liveMessages != null && liveMessages.isNotEmpty) return true;
      final threads = ref.read(chatThreadsProvider).value;
      if (threads == null) return false;
      return threads.any((t) => t.chatId == chatId);
    }

    Future<void> dispatchMessage(ChatMessage msg) async {
      final ensureFirst = !threadKnownToExist();
      try {
        await ref
            .read(chatComposerProvider.notifier)
            .sendMessage(
              chatId: chatId,
              messageId: msg.id,
              peerEmail: peerEmail,
              text: msg.text,
              ensureThreadFirst: ensureFirst,
            );
        // Success: the live stream will echo `msg.id` and drop it from pending.
      } catch (e) {
        if (!context.mounted) return;
        pendingMessages.value = pendingMessages.value
            .map(
              (p) => p.id == msg.id
                  ? p.copyWith(deliveryStatus: ChatMessageDeliveryStatus.failed)
                  : p,
            )
            .toList();
        AppToast.showText(
          context,
          compact
              ? context.l10n.bcfSendFailed(e.toString())
              : context.l10n.chatSendFailed(e.toString()),
        );
      }
    }

    void send() {
      if (iBlockedPeer || !rtdbReady) return;
      final text = input.text.trim();
      if (text.isEmpty) return;

      input.clear();
      final msgId = ref.read(chatComposerProvider.notifier).newMessageId(chatId);
      final optimistic = ChatMessage(
        id: msgId,
        chatId: chatId,
        senderEmail: rtdbEmail,
        text: text,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        deliveryStatus: ChatMessageDeliveryStatus.sending,
      );
      pendingMessages.value = [...pendingMessages.value, optimistic];
      if (scroll.hasClients && scroll.offset > 0) {
        unawaited(
          scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          ),
        );
      }
      unawaited(dispatchMessage(optimistic));
    }

    void retryMessage(ChatMessage failed) {
      if (iBlockedPeer || !rtdbReady) return;
      pendingMessages.value = pendingMessages.value
          .map(
            (p) => p.id == failed.id
                ? p.copyWith(deliveryStatus: ChatMessageDeliveryStatus.sending)
                : p,
          )
          .toList();
      unawaited(dispatchMessage(failed));
    }

    Future<void> loadOlder() async {
      if (isLoadingOlder.value || mergedMessages.isEmpty) return;
      final oldest = mergedMessages.first;
      isLoadingOlder.value = true;
      try {
        final excludeIds = {for (final m in mergedMessages) m.id};
        final older = await ref
            .read(chatComposerProvider.notifier)
            .fetchOlderMessages(
              chatId: chatId,
              endBeforeCreatedAt: oldest.createdAt,
              excludeIds: excludeIds,
            );
        if (!context.mounted) return;
        if (older.length < chatMessagePageSize) {
          hasMoreOlder.value = false;
        }
        if (older.isNotEmpty) {
          final existing = {for (final m in olderMessages.value) m.id};
          final fresh = older.where((m) => !existing.contains(m.id)).toList();
          if (fresh.isNotEmpty) {
            olderMessages.value = [...fresh, ...olderMessages.value];
          }
        }
      } catch (_) {
        if (context.mounted) {
          AppToast.showText(context, context.l10n.commonRetry);
        }
      } finally {
        if (context.mounted) {
          isLoadingOlder.value = false;
        }
      }
    }

    final displayItems = useMemoized(() {
      final chronological = <_ThreadItem>[];
      DateTime? prevDay;
      for (final m in visibleMessages) {
        if (m.createdAt > 0) {
          final dt = DateTime.fromMillisecondsSinceEpoch(m.createdAt);
          final day = DateTime(dt.year, dt.month, dt.day);
          if (prevDay == null || day != prevDay) {
            chronological.add(_DateHeaderItem(day));
            prevDay = day;
          }
        }
        chronological.add(_MessageItem(m));
      }
      return chronological.reversed.toList();
    }, [visibleMessages]);

    return Column(
      children: [
        Expanded(
          child: !rtdbReady && !rtdbEmailAsync.isLoading
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      AuthSession.isCurrentAccountSignedIn()
                          ? context.l10n.chatStartFailed
                          : context.l10n.chatSignInAgain,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMd(),
                    ),
                  ),
                )
              : messagesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.l10n.bcfLoadFailed(error.toString()),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton(
                          onPressed: () =>
                              ref.invalidate(chatMessagesProvider(chatId)),
                          child: Text(context.l10n.commonRetry),
                        ),
                      ],
                    ),
                  ),
                  data: (_) {
                    if (visibleMessages.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Text(
                            iBlockedPeer
                                ? context.l10n.chatBlockedHidden
                                : context.l10n.bcfStartConv,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodyMd().copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    }
                    final totalCount =
                        displayItems.length + (canShowLoadOlder ? 1 : 0);
                    return ListView.builder(
                      controller: scroll,
                      reverse: true,
                      padding: listPadding,
                      itemCount: totalCount,
                      itemBuilder: (context, index) {
                        if (canShowLoadOlder && index == displayItems.length) {
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: Center(
                              child: isLoadingOlder.value
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : TextButton.icon(
                                      onPressed: () => unawaited(loadOlder()),
                                      icon: const Icon(
                                        Icons.history_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Load older messages'),
                                    ),
                            ),
                          );
                        }
                        final item = displayItems[index];
                        if (item is _DateHeaderItem) {
                          return _DateDivider(day: item.day);
                        }
                        final message = (item as _MessageItem).message;
                        final mine =
                            message.senderEmail.trim().toLowerCase() == meNorm;
                        return _MessageBubble(
                          message: message,
                          mine: mine,
                          onRetry:
                              message.deliveryStatus ==
                                  ChatMessageDeliveryStatus.failed
                              ? () => retryMessage(message)
                              : null,
                        );
                      },
                    );
                  },
                ),
        ),
        if (iBlockedPeer)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Material(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Text(
                    context.l10n.chatBlockedSend,
                    style: AppTextStyles.bodySm().copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      enabled: rtdbReady,
                      onSubmitted: (_) => send(),
                      minLines: 1,
                      maxLines: compact ? 3 : 4,
                      maxLength: chatMaxMessageLength,
                      buildCounter:
                          (
                            _, {
                            required currentLength,
                            required isFocused,
                            maxLength,
                          }) {
                            if (maxLength == null ||
                                currentLength < maxLength - 200) {
                              return null;
                            }
                            return Text(
                              '$currentLength/$maxLength',
                              style: AppTextStyles.caption().copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            );
                          },
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: context.l10n.bcfHint,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: rtdbReady ? send : null,
                    child: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

sealed class _ThreadItem {
  const _ThreadItem();
}

final class _DateHeaderItem extends _ThreadItem {
  const _DateHeaderItem(this.day);
  final DateTime day;
}

final class _MessageItem extends _ThreadItem {
  const _MessageItem(this.message);
  final ChatMessage message;
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            _formatDateHeader(day),
            style: AppTextStyles.caption().copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.mine,
    this.onRetry,
  });

  final ChatMessage message;
  final bool mine;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = message.deliveryStatus;
    final isFailed = status == ChatMessageDeliveryStatus.failed;
    final isSending = status == ChatMessageDeliveryStatus.sending;
    final timestampColor = isFailed
        ? scheme.error
        : mine
        ? Colors.white70
        : scheme.onSurfaceVariant;

    final statusLabel = switch (status) {
      ChatMessageDeliveryStatus.sending => 'Sending...',
      ChatMessageDeliveryStatus.failed => 'Not sent · Tap to retry',
      ChatMessageDeliveryStatus.sent => _formatMessageTime(message.createdAt),
    };

    final bubble = Opacity(
      opacity: isSending ? 0.78 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.74,
        ),
        decoration: BoxDecoration(
          color: mine ? scheme.primaryContainer : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: isFailed ? Border.all(color: scheme.error, width: 1) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MessageText(
              text: message.text,
              isCurrentUserBubble: mine,
              messageStyle: AppTextStyles.bodyMd().copyWith(
                color: mine ? Colors.white : null,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              statusLabel,
              style: AppTextStyles.caption().copyWith(color: timestampColor),
            ),
          ],
        ),
      ),
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: onRetry == null ? bubble : GestureDetector(onTap: onRetry, child: bubble),
    );
  }
}

String _formatMessageTime(int millis) {
  if (millis <= 0) return '';
  return DateFormat('hh:mm a').format(DateTime.fromMillisecondsSinceEpoch(millis));
}

String _formatDateHeader(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (day.year == now.year) return DateFormat('dd MMM').format(day);
  return DateFormat('dd MMM yyyy').format(day);
}

class _MessageText extends StatelessWidget {
  const _MessageText({
    required this.text,
    required this.isCurrentUserBubble,
    required this.messageStyle,
  });

  final String text;
  final bool isCurrentUserBubble;
  final TextStyle messageStyle;

  static final RegExp _urlRegExp = RegExp(
    r'((https?:\/\/|www\.)[^\s]+)',
    caseSensitive: false,
  );

  @override
  Widget build(BuildContext context) {
    final baseStyle = messageStyle;
    final scheme = Theme.of(context).colorScheme;
    final linkStyle = baseStyle.copyWith(
      color: isCurrentUserBubble ? Colors.white : scheme.primary,
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w600,
    );

    final matches = _urlRegExp.allMatches(text).toList();
    if (matches.isEmpty) {
      return Text(text, style: baseStyle);
    }

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(
          TextSpan(text: text.substring(cursor, m.start), style: baseStyle),
        );
      }
      final rawUrl = text.substring(m.start, m.end);
      final uri = _normalizeUri(rawUrl);
      spans.add(
        TextSpan(
          text: rawUrl,
          style: uri == null ? baseStyle : linkStyle,
          recognizer: uri == null
              ? null
              : (TapGestureRecognizer()..onTap = () => _openUri(context, uri)),
        ),
      );
      cursor = m.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
    }

    return RichText(text: TextSpan(children: spans));
  }

  static Uri? _normalizeUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final withScheme = trimmed.startsWith('www.')
        ? 'https://$trimmed'
        : trimmed;
    final uri = Uri.tryParse(withScheme);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    return uri;
  }

  static Future<void> _openUri(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      AppToast.showText(context, context.l10n.chatOpenLink);
    }
  }
}
