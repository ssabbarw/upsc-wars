import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../domain/entities/community_user.dart';
import '../providers/user_block_providers.dart';
import '../widgets/admin_bot_label.dart';
import '../../../l10n/l10n.dart';

class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final emailsAsync = ref.watch(blockedUserEmailsProvider);
    final profilesAsync = ref.watch(blockedUserProfilesProvider);
    final profiles = profilesAsync.value ?? const <String, CommunityUser>{};
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final portraitTablet = AppBreakpoints.isPortraitTablet(size);

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(context.l10n.settingsBlockedUsers),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
      ),
      body: emailsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: OutlinedButton(
            onPressed: () => ref.invalidate(blockedUserEmailsProvider),
            child: Text(context.l10n.commonRetry),
          ),
        ),
        data: (emails) {
          if (emails.isEmpty) {
            return _BlockedEmptyState(
              landscape: landscape,
              portraitTablet: portraitTablet,
            );
          }

          if (profilesAsync.isLoading && !profilesAsync.hasValue) {
            return const Center(child: CircularProgressIndicator());
          }

          final sorted = emails.toList()..sort();
          return _BlockedUsersBody(
            emails: sorted,
            profiles: profiles,
            landscape: landscape,
            portraitTablet: portraitTablet,
            onUnblock: (email, name) => _unblock(context, ref, email, name),
          );
        },
      ),
    );
  }

  Future<void> _unblock(
    BuildContext context,
    WidgetRef ref,
    String email,
    String name,
  ) async {
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(blockedUserEmailsProvider.notifier)
          .setBlocked(otherEmail: email, blocked: false);
      if (context.mounted) {
        AppToast.showText(context, context.l10n.blockedUnblocked(name));
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.showText(
          context,
          context.l10n.blockedUnblockFailed(e.toString()),
        );
      }
    }
  }
}

class _BlockedEmptyState extends StatelessWidget {
  const _BlockedEmptyState({
    required this.landscape,
    required this.portraitTablet,
  });

  final bool landscape;
  final bool portraitTablet;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: isDark ? AppColors.wrongBgDark : AppColors.wrongBg,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: const Icon(
              Icons.block_outlined,
              color: AppColors.wrong,
              size: 28,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            context.l10n.blockedNone,
            style: AppTextStyles.h2().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.l10n.blockedNote,
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );

    return SafeArea(
      top: false,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: landscape || portraitTablet
                ? AppSpacing.xxl
                : AppSpacing.lg,
          ),
          child: card,
        ),
      ),
    );
  }
}

class _BlockedUsersBody extends StatelessWidget {
  const _BlockedUsersBody({
    required this.emails,
    required this.profiles,
    required this.landscape,
    required this.portraitTablet,
    required this.onUnblock,
  });

  final List<String> emails;
  final Map<String, CommunityUser> profiles;
  final bool landscape;
  final bool portraitTablet;
  final void Function(String email, String name) onUnblock;

  @override
  Widget build(BuildContext context) {
    if (landscape) {
      return _LandscapeBlockedUsers(
        emails: emails,
        profiles: profiles,
        onUnblock: onUnblock,
      );
    }

    final hPad = portraitTablet ? AppSpacing.xxl : AppSpacing.lg;
    final maxWidth = portraitTablet
        ? AppBreakpoints.readingMaxWidth
        : double.infinity;
    final columns = portraitTablet ? 2 : 1;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              hPad,
              AppSpacing.sm,
              hPad,
              AppSpacing.xxxl,
            ),
            children: [
              _BlockedIntro(count: emails.length),
              const SizedBox(height: AppSpacing.lg),
              ..._blockedRows(
                emails: emails,
                profiles: profiles,
                columns: columns,
                onUnblock: onUnblock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LandscapeBlockedUsers extends StatelessWidget {
  const _LandscapeBlockedUsers({
    required this.emails,
    required this.profiles,
    required this.onUnblock,
  });

  final List<String> emails;
  final Map<String, CommunityUser> profiles;
  final void Function(String email, String name) onUnblock;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final railWidth = size.width >= 1100 ? 340.0 : 300.0;
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      AppColors.wrong,
      isDark ? 0.12 : 0.06,
    )!;
    final columns = size.width - railWidth >= 860 ? 2 : 1;

    return SafeArea(
      top: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: railWidth,
            child: ColoredBox(
              color: railFill,
              child: ListView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                children: [_BlockedIntro(count: emails.length, embedded: true)],
              ),
            ),
          ),
          VerticalDivider(
            width: 1,
            thickness: 0.5,
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
          ),
          Expanded(
            child: ListView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.xxl,
              ),
              children: _blockedRows(
                emails: emails,
                profiles: profiles,
                columns: columns,
                onUnblock: onUnblock,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockedIntro extends StatelessWidget {
  const _BlockedIntro({required this.count, this.embedded = false});

  final int count;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: embedded ? AppColors.transparent : scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: embedded
            ? null
            : Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
                width: 0.5,
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.settingsBlockedUsers,
            style: AppTextStyles.h2().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            context.l10n.settingsBlockedCount(count),
            style: AppTextStyles.label().copyWith(color: AppColors.wrong),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.l10n.blockedNote,
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

List<Widget> _blockedRows({
  required List<String> emails,
  required Map<String, CommunityUser> profiles,
  required int columns,
  required void Function(String email, String name) onUnblock,
}) {
  Widget cardFor(String email) {
    final user = profiles[email];
    final name = (user?.name.trim().isNotEmpty ?? false)
        ? user!.name.trim()
        : 'UPSC Warrior';
    return _BlockedUserCard(
      email: email,
      name: name,
      photoUrl: user?.photoUrl,
      onUnblock: () => onUnblock(email, name),
    );
  }

  if (columns <= 1) {
    return [
      for (var i = 0; i < emails.length; i++) ...[
        cardFor(emails[i]),
        if (i < emails.length - 1) const SizedBox(height: AppSpacing.sm),
      ],
    ];
  }

  final rows = <Widget>[];
  for (var i = 0; i < emails.length; i += columns) {
    rows.add(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: i + c < emails.length
                  ? cardFor(emails[i + c])
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
    if (i + columns < emails.length) {
      rows.add(const SizedBox(height: AppSpacing.sm));
    }
  }
  return rows;
}

class _BlockedUserCard extends StatelessWidget {
  const _BlockedUserCard({
    required this.email,
    required this.name,
    required this.photoUrl,
    required this.onUnblock,
  });

  final String email;
  final String name;
  final String? photoUrl;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            TappableCircularAvatar(
              imageUrl: photoUrl,
              displayName: name,
              size: 44,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: AppTextStyles.label().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  AdminBotLabel(email: email),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            TextButton(
              onPressed: onUnblock,
              child: Text(context.l10n.blockedUnblock),
            ),
          ],
        ),
      ),
    );
  }
}
