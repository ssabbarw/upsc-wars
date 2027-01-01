import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/presentation/user_display_name.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/providers/package_info_provider.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/services/prelims_surfaces_refresh.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/reading_font_scale.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/theme/dark_mode_toggle.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/auth_provider_sign_in_button.dart';
import '../../../shared/widgets/en_hi_language_toggle.dart';
import '../../../shared/widgets/reading_size_stepper.dart';
import '../../../shared/widgets/tappable_circular_avatar.dart';
import '../../community/services/community_bucket_presence_service.dart';
import '../providers/auth_providers.dart';
import '../services/profile_photo_service.dart';

class ProfileScreen extends HookConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateChangesProvider);
    final authActions = ref.watch(authActionsProvider);
    final isBusy = authActions.isLoading;
    final scheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final portraitTablet = AppBreakpoints.isPortraitTablet(size);

    final canPop = context.canPop();
    void goBack() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    }

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        backgroundColor: scheme.surfaceContainerLowest,
        appBar: AppBar(
          leading: BackButton(onPressed: goBack),
          title: Text(context.l10n.profileTitle),
          backgroundColor: scheme.surfaceContainerLowest,
          surfaceTintColor: AppColors.transparent,
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: context.l10n.settingsTitle,
              onPressed: () => context.push('/settings'),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: authState.when(
            data: (user) {
              if (!AuthSession.isAccountSignedIn(user)) {
                return _ProfileScaffoldBody(
                  landscape: landscape,
                  portraitTablet: portraitTablet,
                  identity: _SignedOutIdentity(isBusy: isBusy),
                  details: const [
                    _QuickSettingsCard(),
                    SizedBox(height: AppSpacing.xl),
                    _ProfileFooter(),
                  ],
                );
              }
              return _SignedInProfileBody(
                user: user!,
                isBusy: isBusy,
                landscape: landscape,
                portraitTablet: portraitTablet,
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text(error.toString())),
          ),
        ),
      ),
    );
  }
}

class _ProfileScaffoldBody extends StatelessWidget {
  const _ProfileScaffoldBody({
    required this.landscape,
    required this.portraitTablet,
    required this.identity,
    required this.details,
  });

  final bool landscape;
  final bool portraitTablet;
  final Widget identity;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) {
    if (landscape) {
      return _LandscapeProfile(identity: identity, details: details);
    }

    final hPad = portraitTablet ? AppSpacing.xxl : AppSpacing.lg;
    final maxWidth = portraitTablet
        ? AppBreakpoints.readingMaxWidth
        : double.infinity;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            hPad,
            AppSpacing.sm,
            hPad,
            AppSpacing.xxxl,
          ),
          children: [
            identity,
            const SizedBox(height: AppSpacing.lg),
            ...details,
          ],
        ),
      ),
    );
  }
}

class _LandscapeProfile extends StatelessWidget {
  const _LandscapeProfile({required this.identity, required this.details});

  final Widget identity;
  final List<Widget> details;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railWidth = MediaQuery.sizeOf(context).width >= 1100 ? 360.0 : 320.0;
    final railFill = Color.lerp(
      scheme.surfaceContainerLowest,
      AppColors.primary,
      isDark ? 0.12 : 0.06,
    )!;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: railWidth,
          child: ColoredBox(
            color: railFill,
            child: ListView(
              primary: false,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                identity,
                const SizedBox(height: AppSpacing.xl),
                const _ProfileFooter(),
              ],
            ),
          ),
        ),
        VerticalDivider(width: 1, thickness: 0.5, color: borderColor),
        Expanded(
          child: ListView(
            primary: false,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            children: details
                .where((child) => child is! _ProfileFooter)
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _SignedOutIdentity extends ConsumerWidget {
  const _SignedOutIdentity({required this.isBusy});

  final bool isBusy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.primaryDeep.withValues(alpha: 0.45)
                    : AppColors.primaryLight,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Icon(
                Icons.person_outline_rounded,
                color: isDark ? AppColors.primaryLight : AppColors.primaryDark,
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            context.l10n.profileYourProfile,
            style: AppTextStyles.h2().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.l10n.profileSignInPitch,
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
            AuthProviderSignInButton(
              type: AuthProviderButtonType.apple,
              onPressed: isBusy
                  ? null
                  : () => ref
                        .read(authActionsProvider.notifier)
                        .signInWithApple(),
              isLoading: isBusy,
              text: isBusy
                  ? context.l10n.authSigningIn
                  : context.l10n.authContinueApple,
            ),
            const SizedBox(height: 12),
          ],
          AuthProviderSignInButton(
            type: AuthProviderButtonType.google,
            onPressed: isBusy
                ? null
                : () =>
                      ref.read(authActionsProvider.notifier).signInWithGoogle(),
            isLoading: isBusy,
            text: isBusy
                ? context.l10n.authSigningIn
                : context.l10n.authContinueGoogle,
          ),
        ],
      ),
    );
  }
}

class _SignedInProfileBody extends HookConsumerWidget {
  const _SignedInProfileBody({
    required this.user,
    required this.isBusy,
    required this.landscape,
    required this.portraitTablet,
  });

  final User user;
  final bool isBusy;
  final bool landscape;
  final bool portraitTablet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploadingPhoto = useState(false);
    final photoService = useMemoized(ProfilePhotoService.new);
    final profileNameLabel = displayNameForViewer(
      name: user.displayName ?? user.email ?? 'Signed in user',
      viewerEmail: user.email,
      subjectEmail: user.email,
    );

    Future<void> onChangePhoto() async {
      if (uploadingPhoto.value) return;
      uploadingPhoto.value = true;
      try {
        final (ok, err) = await photoService.pickCropUploadAndUpdateProfile();
        if (!context.mounted) return;
        if (ok) {
          AppToast.showText(context, context.l10n.profilePhotoUpdated);
          unawaited(CommunityBucketPresenceService.syncForCurrentUser(ref));
        } else if (err != null) {
          AppToast.showText(context, err);
        }
      } finally {
        if (context.mounted) uploadingPhoto.value = false;
      }
    }

    return _ProfileScaffoldBody(
      landscape: landscape,
      portraitTablet: portraitTablet,
      identity: _SignedInIdentity(
        user: user,
        displayName: profileNameLabel,
        uploading: uploadingPhoto.value,
        busy: isBusy,
        stacked: landscape,
        onChangePhoto: onChangePhoto,
      ),
      details: const [
        _AccountStatusCard(),
        SizedBox(height: AppSpacing.lg),
        _OpenSettingsCard(),
        SizedBox(height: AppSpacing.lg),
        _QuickSettingsCard(),
        SizedBox(height: AppSpacing.xl),
        _ProfileFooter(),
      ],
    );
  }
}

class _SignedInIdentity extends StatelessWidget {
  const _SignedInIdentity({
    required this.user,
    required this.displayName,
    required this.uploading,
    required this.busy,
    required this.stacked,
    required this.onChangePhoto,
  });

  final User user;
  final String displayName;
  final bool uploading;
  final bool busy;
  final bool stacked;
  final VoidCallback onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final photoSize = stacked ? 88.0 : 72.0;

    final avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.primary, width: 2.5),
          ),
          child: TappableCircularAvatar(
            imageUrl: user.photoURL,
            displayName: displayName,
            size: photoSize,
          ),
        ),
        if (!kIsWeb)
          Positioned(
            right: -2,
            bottom: -2,
            child: Material(
              color: scheme.surface,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: uploading || busy ? null : onChangePhoto,
                customBorder: const CircleBorder(),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? AppColors.borderDark
                          : AppColors.borderLight,
                      width: 0.5,
                    ),
                  ),
                  child: uploading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.primary,
                          ),
                        )
                      : Icon(
                          Icons.photo_camera_outlined,
                          size: 14,
                          color: scheme.primary,
                        ),
                ),
              ),
            ),
          ),
      ],
    );

    final identity = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: stacked ? TextAlign.center : TextAlign.start,
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          user.email ?? context.l10n.profileNoEmail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: stacked ? TextAlign.center : TextAlign.start,
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (kIsWeb) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.l10n.profilePhotoWebHint,
            textAlign: stacked ? TextAlign.center : TextAlign.start,
            style: AppTextStyles.caption().copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: stacked
          ? Column(
              children: [
                avatar,
                const SizedBox(height: AppSpacing.md),
                identity,
              ],
            )
          : Row(
              children: [
                avatar,
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: identity),
              ],
            ),
    );
  }
}

class _AccountStatusCard extends StatelessWidget {
  const _AccountStatusCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.primaryDeep.withValues(alpha: 0.35)
            : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.correctBgDark
                  : AppColors.surfacePrimaryLight,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              Icons.verified_rounded,
              color: isDark ? AppColors.correctTextDark : AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.profileAccountConnected,
                  style: AppTextStyles.label().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.profileDataSecure,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenSettingsCard extends StatelessWidget {
  const _OpenSettingsCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () {
          HapticFeedback.selectionClick();
          context.push('/settings');
        },
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
              width: 0.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceTertiaryDark
                      : AppColors.gray50,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  Icons.tune_rounded,
                  color: isDark ? AppColors.gray100 : AppColors.gray800,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.settingsTitle,
                      style: AppTextStyles.label().copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      context.l10n.settingsHeaderTagline,
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickSettingsCard extends ConsumerWidget {
  const _QuickSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final language = watchAppLanguage(ref);
    final prefsAsync = ref.watch(prefsServiceProvider);
    final readingIndex = ReadingFontScale.indexFor(
      ref.watch(readingFontScaleProvider),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: AppSpacing.sm),
          child: Text(
            context.l10n.settingsSectionPreferences.toUpperCase(),
            style: AppTextStyles.labelSm().copyWith(
              color: scheme.onSurfaceVariant,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Material(
          color: scheme.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            side: BorderSide(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
              width: 0.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _QuickRow(
                icon: Icons.translate_rounded,
                accent: AppColors.primaryDark,
                lightBg: AppColors.primaryLight,
                darkBg: AppColors.correctBgDark,
                title: context.l10n.settingsLanguageTitle,
                subtitle: language == 'hi'
                    ? context.l10n.settingsLanguageSubtitleHi
                    : context.l10n.settingsLanguageSubtitleEn,
                trailing: EnHiLanguageToggle(
                  language: language,
                  onChanged: (lang) =>
                      unawaited(switchAppLanguage(context, ref, lang)),
                ),
              ),
              const _CardDivider(),
              prefsAsync.when(
                data: (prefs) => _QuickSwitchRow(
                  icon: prefs.darkModeEnabled
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  accent: AppColors.gray800,
                  lightBg: AppColors.gray50,
                  darkBg: AppColors.surfaceTertiaryDark,
                  title: context.l10n.settingsDarkMode,
                  subtitle: context.l10n.settingsDarkModeSubtitle,
                  value: prefs.darkModeEnabled,
                  onChanged: (v) => unawaited(
                    setDarkModeEnabled(ref: ref, darkModeEnabled: v),
                  ),
                ),
                loading: () => const _QuickLoadingRow(),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const _CardDivider(),
              prefsAsync.when(
                data: (prefs) => _QuickSwitchRow(
                  icon: Icons.psychology_alt_rounded,
                  accent: AppColors.primary,
                  lightBg: AppColors.primaryLight,
                  darkBg: AppColors.correctBgDark,
                  title: context.l10n.settingsConfidenceTitle,
                  subtitle: context.l10n.settingsConfidenceSubtitle,
                  value: prefs.confidenceTrackingEnabled,
                  onChanged: (v) async {
                    final s = await ref.read(prefsServiceProvider.future);
                    s.confidenceTrackingEnabled = v;
                    ref.invalidate(prefsServiceProvider);
                    await Analytics.track(
                      ref,
                      ConfidenceTrackingToggledEvent(enabled: v),
                    );
                  },
                ),
                loading: () => const _QuickLoadingRow(),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const _CardDivider(),
              prefsAsync.when(
                data: (prefs) {
                  final android =
                      !kIsWeb &&
                      defaultTargetPlatform == TargetPlatform.android;
                  if (!android) {
                    return _QuickRow(
                      icon: Icons.notifications_active_outlined,
                      accent: AppColors.primary,
                      lightBg: AppColors.primaryLight,
                      darkBg: AppColors.correctBgDark,
                      title: context.l10n.settingsStatusBarReminder,
                      subtitle: context.l10n.settingsAndroidOnly,
                    );
                  }
                  return _QuickSwitchRow(
                    icon: Icons.notifications_active_outlined,
                    accent: AppColors.primary,
                    lightBg: AppColors.primaryLight,
                    darkBg: AppColors.correctBgDark,
                    title: context.l10n.settingsStatusBarReminder,
                    subtitle: context.l10n.settingsStatusBarReminderSubtitle,
                    value: prefs.prelimsPersistentNotificationEnabled,
                    onChanged: (v) async {
                      final s = await ref.read(prefsServiceProvider.future);
                      s.prelimsPersistentNotificationEnabled = v;
                      ref.invalidate(prefsServiceProvider);
                      await PrelimsSurfacesRefresh.refreshAllSurfaces();
                      if (!context.mounted) return;
                      if (v) {
                        await _showStatusBarReminderSheet(context);
                      }
                    },
                  );
                },
                loading: () => const _QuickLoadingRow(),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const _CardDivider(),
              _QuickRow(
                icon: Icons.format_size_rounded,
                accent: AppColors.purple,
                lightBg: AppColors.purpleBg,
                darkBg: AppColors.purpleBgDark,
                title: context.l10n.settingsReadingSize,
                subtitle: context.l10n.settingsReadingSizeSubtitle,
                trailing: Text(
                  _readingSizeLabel(context, readingIndex),
                  style: AppTextStyles.labelSm().copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: ReadingSizeStepper(
                  index: readingIndex,
                  onChanged: (next) {
                    HapticFeedback.selectionClick();
                    ref.read(readingFontScaleProvider.notifier).setIndex(next);
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 72,
      endIndent: AppSpacing.lg,
      color: isDark ? AppColors.borderDark : AppColors.borderLight,
    );
  }
}

class _QuickRow extends StatelessWidget {
  const _QuickRow({
    required this.icon,
    required this.accent,
    required this.lightBg,
    required this.darkBg,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final Color lightBg;
  final Color darkBg;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark && accent == AppColors.gray800
        ? AppColors.gray100
        : accent;
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 12,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isDark ? darkBg : lightBg,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.label()),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySm().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

class _QuickSwitchRow extends StatelessWidget {
  const _QuickSwitchRow({
    required this.icon,
    required this.accent,
    required this.lightBg,
    required this.darkBg,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color accent;
  final Color lightBg;
  final Color darkBg;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: _QuickRow(
        icon: icon,
        accent: accent,
        lightBg: lightBg,
        darkBg: darkBg,
        title: title,
        subtitle: subtitle,
        onTap: () => onChanged(!value),
        trailing: ExcludeSemantics(
          child: IgnorePointer(
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickLoadingRow extends StatelessWidget {
  const _QuickLoadingRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

Future<void> _showStatusBarReminderSheet(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Parked in your notification drawer',
                      style: AppTextStyles.h3().copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'No buzz. No “tap me now” drama. Just a quiet Prelims countdown '
                'sitting with your other notifications — like a sticky note that '
                'refuses to let D-day sneak up on you.',
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Pull down the shade anytime. The days-left count will be waiting.',
                style: AppTextStyles.bodySm().copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Got it — I’ll peek later'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _readingSizeLabel(BuildContext context, int index) {
  final l10n = context.l10n;
  return switch (index) {
    0 => l10n.readingSizeSmall,
    1 => l10n.readingSizeDefault,
    2 => l10n.readingSizeMedium,
    3 => l10n.readingSizeLarge,
    _ => l10n.readingSizeExtraLarge,
  };
}

class _ProfileFooter extends ConsumerWidget {
  const _ProfileFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final style = AppTextStyles.caption().copyWith(
      color: scheme.onSurfaceVariant,
      height: 1.45,
    );
    final l10n = context.l10n;
    final versionLabel = ref
        .watch(packageInfoProvider)
        .maybeWhen(data: appVersionLabel, orElse: () => '');
    return Column(
      children: [
        if (versionLabel.isNotEmpty) ...[
          Text(
            l10n.profileAppVersion(versionLabel),
            textAlign: TextAlign.center,
            style: style,
          ),
          const SizedBox(height: 6),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.profileMadeWithLove, style: style),
            Icon(
              Icons.favorite,
              size: 15,
              color: scheme.error.withValues(alpha: 0.9),
            ),
            Text(l10n.profileInBengaluru, style: style),
          ],
        ),
      ],
    );
  }
}
