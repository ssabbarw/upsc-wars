import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../../chat/domain/chat_ids.dart';
import '../../chat/providers/chat_providers.dart';
import '../../chat/widgets/chat_thread_view.dart';
import '../../community/widgets/admin_bot_label.dart';

// ---------------------------------------------------------------------------
// Overlay state — activated by BattleResultScreen, cleared on dispose.
// ---------------------------------------------------------------------------

class BattleChatOverlayState {
  const BattleChatOverlayState({
    required this.opponentEmail,
    required this.opponentName,
    this.opponentPhotoUrl,
  });
  final String opponentEmail;
  final String opponentName;
  final String? opponentPhotoUrl;
}

class BattleChatOverlayNotifier extends StateNotifier<BattleChatOverlayState?> {
  BattleChatOverlayNotifier() : super(null);
  void activate(BattleChatOverlayState s) => state = s;
  void deactivate() => state = null;
}

final battleChatOverlayProvider =
    StateNotifierProvider<BattleChatOverlayNotifier, BattleChatOverlayState?>(
      (ref) => BattleChatOverlayNotifier(),
    );

class BattleChatSheetOpenNotifier extends StateNotifier<bool> {
  BattleChatSheetOpenNotifier() : super(false);
  void setOpen(bool value) => state = value;
}

final battleChatSheetOpenProvider =
    StateNotifierProvider<BattleChatSheetOpenNotifier, bool>(
      (ref) => BattleChatSheetOpenNotifier(),
    );

// ---------------------------------------------------------------------------
// Global host — lives in the root Stack (MaterialApp.router builder).
// ---------------------------------------------------------------------------

class BattleChatFabHost extends HookConsumerWidget {
  const BattleChatFabHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    useListenable(router.routerDelegate);
    useListenable(router.routeInformationProvider);
    final cfg = router.routerDelegate.currentConfiguration;
    final location = cfg.isEmpty
        ? router.routeInformationProvider.value.uri.path
        : router.state.uri.path;
    useEffect(() {
      if (location == '/') {
        // Defer provider mutation until after the current frame to avoid
        // "Tried to modify a provider while the widget tree was building."
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ref.read(battleChatOverlayProvider.notifier).deactivate();
        });
      }
      return null;
    }, [location]);

    final overlay = ref.watch(battleChatOverlayProvider);
    final sheetOpen = ref.watch(battleChatSheetOpenProvider);
    if (overlay == null || sheetOpen) return const SizedBox.shrink();

    final mq = MediaQuery.of(context);
    final isQuestionReviewRoute = location.startsWith('/history/');
    if (isQuestionReviewRoute) {
      return Positioned(
        right: AppSpacing.md,
        top: AppSpacing.xxxl * 2.5 + mq.padding.top,
        child: _BattleChatFab(overlay: overlay),
      );
    }
    return Positioned(
      right: AppSpacing.md,
      bottom: AppSpacing.md + mq.padding.bottom,
      child: _BattleChatFab(overlay: overlay),
    );
  }
}

// ---------------------------------------------------------------------------
// The FAB itself — pulse animation when there are unread messages.
// ---------------------------------------------------------------------------

class _BattleChatFab extends HookConsumerWidget {
  const _BattleChatFab({required this.overlay});
  final BattleChatOverlayState overlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myEmail = ref.watch(currentUserEmailProvider);
    if (myEmail == null) return const SizedBox.shrink();

    final chatId = useMemoized(
      () => ChatIds.chatIdForPair(myEmail, overlay.opponentEmail),
      [myEmail, overlay.opponentEmail],
    );

    final animController = useAnimationController(
      duration: const Duration(milliseconds: 700),
    );
    final pulseAnim = useMemoized(
      () => Tween<double>(begin: 1.0, end: 1.16).animate(
        CurvedAnimation(parent: animController, curve: Curves.easeInOut),
      ),
      [animController],
    );

    final threadsAsync = ref.watch(chatThreadsProvider);
    final unreadCount =
        threadsAsync.value
            ?.where((t) => t.chatId == chatId)
            .firstOrNull
            ?.unreadCount ??
        0;
    final hasUnread = unreadCount > 0;

    final wasUnread = useRef(false);
    useEffect(() {
      Timer? stopPulseTimer;
      if (hasUnread && !wasUnread.value) {
        animController.repeat(reverse: true);
        stopPulseTimer = Timer(const Duration(seconds: 2), () {
          animController.stop();
          animController.reset();
        });
      } else if (!hasUnread && wasUnread.value) {
        animController.stop();
        animController.reset();
      }
      wasUnread.value = hasUnread;
      return () => stopPulseTimer?.cancel();
    }, [hasUnread]);

    final scheme = Theme.of(context).colorScheme;

    return ScaleTransition(
      scale: pulseAnim,
      child: Material(
        elevation: 6,
        shape: const StadiumBorder(),
        color: hasUnread ? scheme.primary : scheme.surfaceContainerHigh,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _openChat(context, chatId),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.chat_bubble_rounded,
                      color: hasUnread ? scheme.onPrimary : scheme.onSurface,
                    ),
                    if (hasUnread)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: scheme.error,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: scheme.surface,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _confirmCloseFab(context, ref),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 12, 14, 12),
                child: Icon(
                  Icons.close,
                  size: 18,
                  color: hasUnread ? scheme.onPrimary : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCloseFab(BuildContext context, WidgetRef ref) async {
    final anchor = rootNavigatorKey.currentContext;
    if (anchor == null) return;
    final shouldClose = await showDialog<bool>(
      context: anchor,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            dialogContext.l10n.bcfCloseTitle,
            style: AppTextStyles.h3(),
          ),
          content: Text(
            dialogContext.l10n.bcfCloseBody,
            style: AppTextStyles.bodyMd(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.l10n.commonClose),
            ),
          ],
        );
      },
    );
    if (shouldClose == true) {
      ref.read(battleChatOverlayProvider.notifier).deactivate();
    }
  }

  void _openChat(BuildContext context, String chatId) {
    final anchor = rootNavigatorKey.currentContext;
    if (anchor == null) return;
    final container = ProviderScope.containerOf(anchor, listen: false);
    container.read(battleChatSheetOpenProvider.notifier).setOpen(true);
    showModalBottomSheet<void>(
      context: anchor,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _BattleChatSheet(
        chatId: chatId,
        opponentEmail: overlay.opponentEmail,
        opponentName: overlay.opponentName,
        opponentPhotoUrl: overlay.opponentPhotoUrl,
      ),
    ).whenComplete(() {
      container.read(battleChatSheetOpenProvider.notifier).setOpen(false);
    });
  }
}

// ---------------------------------------------------------------------------
// Bottom sheet — compact chat window backed by shared [ChatThreadView].
// ---------------------------------------------------------------------------

class _BattleChatSheet extends StatelessWidget {
  const _BattleChatSheet({
    required this.chatId,
    required this.opponentEmail,
    required this.opponentName,
    this.opponentPhotoUrl,
  });

  final String chatId;
  final String opponentEmail;
  final String opponentName;
  final String? opponentPhotoUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mq = MediaQuery.of(context);
    final keyboardInset = mq.viewInsets.bottom;
    final availableHeight = math.max(
      260.0,
      mq.size.height - keyboardInset - mq.padding.top - 24,
    );
    final sheetHeight = math.min(mq.size.height * 0.52, availableHeight);

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SizedBox(
        height: sheetHeight,
        child: Material(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: Column(
            children: [
              // Drag handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.xs,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    TappableCircularAvatar(
                      imageUrl: opponentPhotoUrl,
                      displayName: opponentName,
                      size: 36,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              opponentName,
                              style: AppTextStyles.label(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          AdminBotLabel(email: opponentEmail),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ChatThreadView(
                  chatId: chatId,
                  peerEmail: opponentEmail,
                  compact: true,
                  listPadding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
