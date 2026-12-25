import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/auth/auth_session.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../features/home/providers/auth_providers.dart';
import '../../features/home/providers/today_hub_provider.dart';
import '../../l10n/l10n.dart';
import 'tappable_circular_avatar.dart';

/// App mark at the top of the tablet NavigationRail. Shows the wordmark
/// beside the icon when the rail is extended.
class NavRailBrand extends StatelessWidget {
  const NavRailBrand({super.key, required this.extended});

  final bool extended;

  static const double _width = 232;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Image.asset(
        'assets/app_icon.png',
        width: 36,
        height: 36,
        fit: BoxFit.cover,
      ),
    );
    if (!extended) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: icon,
      );
    }
    return SizedBox(
      width: _width,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
        ),
        child: Row(
          children: [
            icon,
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                AppConstants.appDisplayName.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.h2().copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact profile control for the collapsed tablet rail. Used in portrait,
/// where the rail is too narrow for [NavRailProfileCard].
class NavRailProfileButton extends ConsumerWidget {
  const NavRailProfileButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final user = ref.watch(authStateChangesProvider).asData?.value;
    final signedIn = AuthSession.isAccountSignedIn(user);
    final rawName = user?.displayName?.trim() ?? '';
    final name =
        signedIn && rawName.isNotEmpty && rawName.toLowerCase() != 'you'
        ? rawName
        : context.l10n.profileTitle;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Tooltip(
        message: context.l10n.profileTitle,
        child: InkWell(
          onTap: () => context.push('/profile'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                signedIn
                    ? TappableCircularAvatar(
                        imageUrl: user?.photoURL,
                        displayName: name,
                        size: 32,
                        enableImageTap: false,
                      )
                    : CircleAvatar(
                        radius: 16,
                        backgroundColor: scheme.surfaceContainerLow,
                        child: Icon(
                          Icons.person_outline,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.profileTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.navLabel().copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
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

/// Signed-in user + streak, pinned to the bottom of the extended tablet
/// NavigationRail. Tapping opens the profile.
class NavRailProfileCard extends ConsumerWidget {
  const NavRailProfileCard({super.key});

  static const double _width = 232;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final user = ref.watch(authStateChangesProvider).asData?.value;
    final signedIn = AuthSession.isAccountSignedIn(user);
    final rawName = user?.displayName?.trim() ?? '';
    final name =
        signedIn && rawName.isNotEmpty && rawName.toLowerCase() != 'you'
        ? rawName
        : context.l10n.homeGreetingGeneric;
    final streak = ref.watch(todayHubProvider).streak;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: SizedBox(
        width: _width,
        child: Material(
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: borderColor, width: 0.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/profile'),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  signedIn
                      ? TappableCircularAvatar(
                          imageUrl: user?.photoURL,
                          displayName: name,
                          size: 40,
                          enableImageTap: false,
                        )
                      : CircleAvatar(
                          radius: 20,
                          backgroundColor: scheme.surface,
                          child: Icon(
                            Icons.person_outline,
                            size: 20,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.label().copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (streak > 0) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.local_fire_department_rounded,
                                size: 14,
                                color: AppColors.warning,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  context.l10n.dcaHomeStreak(streak),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption().copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
