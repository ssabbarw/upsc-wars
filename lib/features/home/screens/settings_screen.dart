import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/constants/prelims_countdown.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/providers/prelims_date_provider.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/services/prelims_surfaces_refresh.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/reading_font_scale.dart';
import '../../../core/constants/creator_contact.dart';
import '../../../shared/widgets/contact_us_entry.dart';
import '../../../core/providers/super_user_provider.dart';
import '../../community/providers/user_block_providers.dart';
import '../../question_editor/widgets/question_editor_access.dart';
import '../providers/auth_providers.dart';
import '../../test_series/providers/test_series_providers.dart';
import '../../daily_ca/daily_ca_admin_constants.dart';
import '../../daily_ca/data/daily_ca_firestore.dart';
import '../../daily_ca/domain/daily_ca_generate_config.dart';
import '../../daily_ca/providers/daily_ca_admin_providers.dart';
import '../../daily_ca/widgets/daily_ca_generate_action.dart';
import '../../daily_ca/widgets/daily_ca_review_access.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../shared/theme/dark_mode_toggle.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/en_hi_language_toggle.dart';
import '../../../shared/widgets/reading_size_stepper.dart';
import '../../../l10n/l10n.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final portraitTablet = AppBreakpoints.isPortraitTablet(size);
    final isSuperUser = ref.watch(isSuperUserProvider);
    final generateConfig =
        ref.watch(dailyCaGenerateConfigProvider).asData?.value ??
        DailyCaGenerateConfig.fromMap(null);
    final showQuestionEditor = canAccessQuestionEditor(
      isSuperUser: isSuperUser,
    );
    final isSignedIn = AuthSession.isAccountSignedIn(
      ref.watch(authStateChangesProvider).asData?.value,
    );
    final showAdmin = kDebugMode || showQuestionEditor || isSuperUser;

    final sections = _SettingsSections(
      isSuperUser: isSuperUser,
      showQuestionEditor: showQuestionEditor,
      showAdmin: showAdmin,
      isSignedIn: isSignedIn,
      generateConfig: generateConfig,
    );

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
          title: Text(context.l10n.settingsTitle),
          backgroundColor: scheme.surfaceContainerLowest,
          surfaceTintColor: AppColors.transparent,
        ),
        body: SafeArea(
          top: false,
          child: landscape
              ? _LandscapeSettings(sections: sections)
              : _StackedSettings(
                  sections: sections,
                  portraitTablet: portraitTablet,
                ),
        ),
      ),
    );
  }
}

class _SettingsSections {
  const _SettingsSections({
    required this.isSuperUser,
    required this.showQuestionEditor,
    required this.showAdmin,
    required this.isSignedIn,
    required this.generateConfig,
  });

  final bool isSuperUser;
  final bool showQuestionEditor;
  final bool showAdmin;
  final bool isSignedIn;
  final DailyCaGenerateConfig generateConfig;

  List<Widget> left({required bool includeHeader}) {
    return [
      if (includeHeader) ...[
        const _Header(),
        const SizedBox(height: AppSpacing.lg),
      ],
      const _PreferencesSection(),
      const SizedBox(height: AppSpacing.lg),
      const _Section(
        title: 'Prelims',
        children: [_PrelimsPersistentNotificationTile()],
      ),
      const _MyTestSeriesSection(),
      if (isSignedIn) ...[
        const SizedBox(height: AppSpacing.lg),
        const _PrivacySection(),
        const SizedBox(height: AppSpacing.lg),
        const _AccountSection(),
      ],
    ];
  }

  List<Widget> right({bool includeFooter = true}) {
    return [
      const _SupportSection(),
      const SizedBox(height: AppSpacing.lg),
      const _AboutSection(),
      if (showAdmin) ...[
        const SizedBox(height: AppSpacing.lg),
        _AdminSection(
          isSuperUser: isSuperUser,
          showQuestionEditor: showQuestionEditor,
          generateConfig: generateConfig,
        ),
      ],
      if (includeFooter) ...[
        const SizedBox(height: AppSpacing.xl),
        const _Footer(),
      ],
    ];
  }

  List<Widget> stacked() {
    return [
      ...left(includeHeader: true),
      const SizedBox(height: AppSpacing.lg),
      ...right(),
    ];
  }
}

class _StackedSettings extends StatelessWidget {
  const _StackedSettings({
    required this.sections,
    required this.portraitTablet,
  });

  final _SettingsSections sections;
  final bool portraitTablet;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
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
            AppSpacing.xxxl + bottomInset,
          ),
          children: sections.stacked(),
        ),
      ),
    );
  }
}

class _LandscapeSettings extends StatelessWidget {
  const _LandscapeSettings({required this.sections});

  final _SettingsSections sections;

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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final paneWidth = MediaQuery.sizeOf(context).width - railWidth;
    final twoColumns = paneWidth >= 720;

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
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xl + bottomInset,
              ),
              children: [
                const _Header(compact: true),
                const SizedBox(height: AppSpacing.xl),
                const _Footer(),
              ],
            ),
          ),
        ),
        VerticalDivider(width: 1, thickness: 0.5, color: borderColor),
        Expanded(
          child: ListView(
            primary: false,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.xxl + bottomInset,
            ),
            children: [
              if (twoColumns)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: sections.left(includeHeader: false),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: sections.right(includeFooter: false),
                      ),
                    ),
                  ],
                )
              else ...[
                ...sections.left(includeHeader: false),
                const SizedBox(height: AppSpacing.lg),
                ...sections.right(includeFooter: false),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _openStore(BuildContext context) async {
  await HapticFeedback.lightImpact();
  final ios = defaultTargetPlatform == TargetPlatform.iOS;
  final appStore = AppConstants.appStoreUrl.trim();
  final url = ios
      ? (appStore.isNotEmpty
            ? appStore
            : 'https://apps.apple.com/search?term=${Uri.encodeComponent(AppConstants.appDisplayName)}')
      : AppConstants.playStoreUrl;
  final uri = Uri.parse(url);
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    AppToast.showText(context, context.l10n.settingsStoreOpenFailed);
  }
}

Uri _telegramDirectUri() => Uri.parse(CreatorContact.telegramDirectUrl);
Uri _telegramGroupUri() => Uri.parse(CreatorContact.telegramGroupUrl);

class _Header extends StatelessWidget {
  const _Header({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconSize = compact ? 48.0 : 52.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? AppSpacing.lg : AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HeaderMark(size: iconSize),
                const SizedBox(height: AppSpacing.md),
                _HeaderCopy(scheme: scheme),
              ],
            )
          : Row(
              children: [
                _HeaderMark(size: iconSize),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: _HeaderCopy(scheme: scheme)),
              ],
            ),
    );
  }
}

class _HeaderMark extends StatelessWidget {
  const _HeaderMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        color: AppColors.primary,
      ),
      child: Icon(
        Icons.tune_rounded,
        color: AppColors.onPrimary,
        size: size * 0.5,
      ),
    );
  }
}

class _HeaderCopy extends StatelessWidget {
  const _HeaderCopy({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppConstants.appDisplayName.toUpperCase(),
          style: AppTextStyles.labelSm().copyWith(
            color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
            letterSpacing: 1.0,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.settingsHeaderTagline,
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _PreferencesSection extends StatelessWidget {
  const _PreferencesSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: context.l10n.settingsSectionPreferences,
      children: const [
        _ContentLanguageTile(),
        _DarkModeTile(),
        _ReadingSizeTile(),
        _ConfidenceTrackingTile(),
      ],
    );
  }
}

class _SupportSection extends StatelessWidget {
  const _SupportSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: context.l10n.settingsSectionSupport,
      children: [
        _ExternalLinkTile(
          icon: Icons.mark_email_unread_outlined,
          accent: AppColors.info,
          lightBg: AppColors.infoBg,
          darkBg: AppColors.infoBgDark,
          title: context.l10n.settingsSendFeedback,
          subtitle: CreatorContact.email,
          uriBuilder: CreatorContact.mailtoFeedbackUri,
        ),
        _ExternalLinkTile(
          icon: Icons.send_rounded,
          accent: AppColors.info,
          lightBg: AppColors.infoBg,
          darkBg: AppColors.infoBgDark,
          title: context.l10n.settingsTelegramDirect,
          subtitle: 't.me/upsc_wars_sachin',
          uriBuilder: _telegramDirectUri,
        ),
        _ExternalLinkTile(
          icon: Icons.groups_2_rounded,
          accent: AppColors.primary,
          lightBg: AppColors.primaryLight,
          darkBg: AppColors.correctBgDark,
          title: context.l10n.settingsTelegramGroup,
          subtitle: 't.me/upsc_wars_group',
          uriBuilder: _telegramGroupUri,
        ),
      ],
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: context.l10n.settingsSectionAbout,
      children: [
        _NavTile(
          icon: Icons.info_outline_rounded,
          accent: AppColors.purple,
          lightBg: AppColors.purpleBg,
          darkBg: AppColors.purpleBgDark,
          title: context.l10n.settingsAboutUs,
          subtitle: context.l10n.settingsAboutUsSubtitle,
          onTap: () => context.push('/about-us'),
        ),
        _NavTile(
          icon: Icons.star_rate_rounded,
          accent: AppColors.warning,
          lightBg: AppColors.warningBg,
          darkBg: AppColors.warningBgDark,
          title: context.l10n.settingsRateApp,
          subtitle: defaultTargetPlatform == TargetPlatform.iOS
              ? context.l10n.settingsOpenAppStore
              : context.l10n.settingsOpenPlayStore,
          onTap: () => _openStore(context),
        ),
      ],
    );
  }
}

class _PrivacySection extends StatelessWidget {
  const _PrivacySection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: context.l10n.settingsSectionPrivacy,
      children: const [_BlockedUsersTile()],
    );
  }
}

class _AccountSection extends StatelessWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: context.l10n.settingsSectionAccount,
      children: const [_LogoutTile()],
    );
  }
}

class _AdminSection extends ConsumerWidget {
  const _AdminSection({
    required this.isSuperUser,
    required this.showQuestionEditor,
    required this.generateConfig,
  });

  final bool isSuperUser;
  final bool showQuestionEditor;
  final DailyCaGenerateConfig generateConfig;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Section(
      title: isSuperUser && !kDebugMode ? 'Admin tools' : 'Internal',
      children: [
        const _ShowCorrectAnswerTile(),
        if (canAccessDailyCaReview(isSuperUser: isSuperUser)) ...[
          _NavTile(
            icon: Icons.bolt_rounded,
            accent: AppColors.warning,
            lightBg: AppColors.warningBg,
            darkBg: AppColors.warningBgDark,
            title: 'Pulse composer',
            subtitle: 'Breaking news push MCQs',
            onTap: () => context.push('/internal/fomo-pulse-composer'),
          ),
          if (isSuperUser)
            _NavTile(
              icon: Icons.smart_toy_outlined,
              accent: AppColors.purple,
              lightBg: AppColors.purpleBg,
              darkBg: AppColors.purpleBgDark,
              title: 'LLM & API keys',
              subtitle: 'Models and Anthropic keys for Shots and Daily CA',
              onTap: () => context.push('/internal/llm-settings'),
            ),
          _NavTile(
            icon: Icons.newspaper_outlined,
            accent: AppColors.info,
            lightBg: AppColors.infoBg,
            darkBg: AppColors.infoBgDark,
            title: 'Daily CA review',
            subtitle: 'Pick 5–10 questions and publish',
            onTap: () => context.push(
              DailyCaAdminConstants.reviewPath(
                dailyCaReviewDateForNow(
                  generateHourIst: generateConfig.hourIst,
                  generateMinuteIst: generateConfig.minuteIst,
                ),
              ),
            ),
          ),
          _NavTile(
            icon: Icons.schedule_outlined,
            accent: AppColors.info,
            lightBg: AppColors.infoBg,
            darkBg: AppColors.infoBgDark,
            title: 'CA generate time',
            subtitle: generateConfig.labelIst,
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: generateConfig.hourIst,
                  minute: generateConfig.minuteIst,
                ),
              );
              if (picked == null) return;
              await DailyCaFirestore.saveGenerateClock(
                hourIst: picked.hour,
                minuteIst: picked.minute,
              );
              if (context.mounted) {
                AppToast.showText(
                  context,
                  'Generates at ${DailyCaGenerateConfig(hourIst: picked.hour, minuteIst: picked.minute).labelIst}',
                );
              }
            },
          ),
          _NavTile(
            icon: Icons.play_circle_outline_rounded,
            accent: AppColors.primary,
            lightBg: AppColors.primaryLight,
            darkBg: AppColors.correctBgDark,
            title: 'Generate CA test',
            subtitle: 'Run now if the scheduled draft is missing',
            onTap: () async {
              final date = dailyCaReviewDateForNow(
                generateHourIst: generateConfig.hourIst,
                generateMinuteIst: generateConfig.minuteIst,
              );
              final result = await confirmAndGenerateDailyCa(
                context: context,
                cloud: ref.read(dailyCaAdminCloudServiceProvider),
                isoDate: date,
              );
              if (!context.mounted || result == null) return;
              AppToast.showText(context, result.userMessage);
              if (result.wroteDraft || result.reason == 'already_exists') {
                context.push(DailyCaAdminConstants.reviewPath(date));
              }
            },
          ),
        ],
        if (isSuperUser)
          _NavTile(
            icon: Icons.military_tech_outlined,
            accent: AppColors.info,
            lightBg: AppColors.infoBg,
            darkBg: AppColors.infoBgDark,
            title: 'Static War',
            subtitle: 'Generate, review, and publish tonight’s paper',
            onTap: () => context.push('/internal/daily-war-admin'),
          ),
        if (isSuperUser)
          _NavTile(
            icon: Icons.sports_kabaddi_outlined,
            accent: AppColors.gray800,
            lightBg: AppColors.gray50,
            darkBg: AppColors.surfaceTertiaryDark,
            title: 'Bot battles',
            subtitle: 'People who joined or finished vs Recents bots',
            onTap: () => context.push('/internal/bot-battles'),
          ),
        if (isSuperUser)
          _NavTile(
            icon: Icons.campaign_outlined,
            accent: AppColors.wrong,
            lightBg: AppColors.wrongBg,
            darkBg: AppColors.wrongBgDark,
            title: 'Broadcast',
            subtitle: 'Notify everyone — update the app or a custom message',
            onTap: () => context.push('/internal/broadcast'),
          ),
        if (isSuperUser)
          _NavTile(
            icon: Icons.campaign_outlined,
            accent: AppColors.info,
            lightBg: AppColors.infoBg,
            darkBg: AppColors.infoBgDark,
            title: 'Notice Board',
            subtitle: 'Post or edit home Notice Board messages & bell alerts',
            onTap: () => context.push('/internal/notice-board'),
          ),
        if (isSuperUser)
          _NavTile(
            icon: Icons.card_giftcard_rounded,
            accent: AppColors.primaryDark,
            lightBg: AppColors.primaryLight,
            darkBg: AppColors.correctBgDark,
            title: 'Offer codes',
            subtitle:
                'Free test series codes for influencers, with limits and expiry',
            onTap: () => context.push('/internal/test-series-promos'),
          ),
        if (isSuperUser)
          _NavTile(
            icon: Icons.html_rounded,
            accent: AppColors.warning,
            lightBg: AppColors.warningBg,
            darkBg: AppColors.warningBgDark,
            title: 'HTML message preview',
            subtitle: 'Preview, edit, post new, or push to Notice Board',
            onTap: () => context.push('/notification/long-html'),
          ),
        if (kDebugMode || isSuperUser)
          _NavTile(
            icon: Icons.science_outlined,
            accent: AppColors.primary,
            lightBg: AppColors.primaryLight,
            darkBg: AppColors.correctBgDark,
            title: 'Seed practice data',
            subtitle: 'Fill Stats with sample answers, or clear all',
            onTap: () => context.push('/internal/practice-seed'),
          ),
        if (kDebugMode || isSuperUser)
          _NavTile(
            icon: Icons.notifications_outlined,
            accent: AppColors.info,
            lightBg: AppColors.infoBg,
            darkBg: AppColors.infoBgDark,
            title: 'Push debug',
            subtitle: 'Memory Pairs, revision game, and spot test launch',
            onTap: () => context.push('/internal/push-debug'),
          ),
        if (kDebugMode)
          _NavTile(
            icon: Icons.analytics_outlined,
            accent: AppColors.gray800,
            lightBg: AppColors.gray50,
            darkBg: AppColors.surfaceTertiaryDark,
            title: 'Feature health',
            subtitle: 'Local usage aggregates (SQLite)',
            onTap: () => context.push('/internal/feature-health'),
          ),
        if (kDebugMode)
          _NavTile(
            icon: Icons.notifications_active_outlined,
            accent: AppColors.warning,
            lightBg: AppColors.warningBg,
            darkBg: AppColors.warningBgDark,
            title: 'Spot test composer',
            subtitle: 'Pick MCQ and send push to this device',
            onTap: () => context.push('/internal/spot-composer'),
          ),
        if (kDebugMode)
          _NavTile(
            icon: Icons.movie_creation_outlined,
            accent: AppColors.wrong,
            lightBg: AppColors.wrongBg,
            darkBg: AppColors.wrongBgDark,
            title: 'Play Store demo',
            subtitle: 'Swipe-through promo for screen recording',
            onTap: () => context.push('/internal/play-store-demo'),
          ),
        if (showQuestionEditor)
          _NavTile(
            icon: Icons.edit_note_outlined,
            accent: AppColors.primary,
            lightBg: AppColors.primaryLight,
            darkBg: AppColors.correctBgDark,
            title: 'Question editor',
            subtitle: 'Search, fix, and publish corrections',
            onTap: () => context.push('/internal/question-editor'),
          ),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        const Center(child: ContactUsTextButton()),
        const SizedBox(height: AppSpacing.md),
        Text(
          context.l10n.settingsFooter,
          textAlign: TextAlign.center,
          style: AppTextStyles.caption().copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: AppSpacing.sm),
          child: Text(
            title.toUpperCase(),
            style: AppTextStyles.labelSm().copyWith(
              color: scheme.onSurfaceVariant,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _CardGroup(children: children),
      ],
    );
  }
}

class _CardGroup extends StatelessWidget {
  const _CardGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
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
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1)
              Divider(
                height: 1,
                thickness: 0.5,
                indent: 72,
                endIndent: AppSpacing.lg,
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
          ],
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.accent,
    required this.lightBg,
    required this.darkBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final Color lightBg;
  final Color darkBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: () async {
        await HapticFeedback.selectionClick();
        onTap();
      },
      leading: _LeadingIcon(
        icon: icon,
        accent: accent,
        lightBg: lightBg,
        darkBg: darkBg,
      ),
      title: Text(title, style: AppTextStyles.label()),
      subtitle: Text(
        subtitle,
        style: AppTextStyles.bodySm().copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 10,
      ),
    );
  }
}

/// Shown only when the user owns at least one test series.
class _MyTestSeriesSection extends ConsumerWidget {
  const _MyTestSeriesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owned = ref.watch(ownedSeriesIdsProvider).asData?.value ?? const {};
    if (owned.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const SizedBox(height: AppSpacing.lg),
        _Section(
          title: 'Test series',
          children: [
            _NavTile(
              icon: Icons.workspace_premium_outlined,
              accent: AppColors.warning,
              lightBg: AppColors.warningBg,
              darkBg: AppColors.warningBgDark,
              title: 'My Test Series',
              subtitle: context.l10n.settingsSeriesUnlocked(owned.length),
              onTap: () => context.push('/my-test-series'),
            ),
          ],
        ),
      ],
    );
  }
}

class _BlockedUsersTile extends ConsumerWidget {
  const _BlockedUsersTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(blockedUserEmailsProvider).value?.length ?? 0;
    final subtitle = count == 0
        ? context.l10n.settingsNoOneBlocked
        : context.l10n.settingsBlockedCount(count);
    return _NavTile(
      icon: Icons.block_outlined,
      accent: AppColors.wrong,
      lightBg: AppColors.wrongBg,
      darkBg: AppColors.wrongBgDark,
      title: context.l10n.settingsBlockedUsers,
      subtitle: subtitle,
      onTap: () => context.push('/settings/blocked-users'),
    );
  }
}

class _LogoutTile extends ConsumerWidget {
  const _LogoutTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isBusy = ref.watch(authActionsProvider).isLoading;

    return ListTile(
      onTap: isBusy
          ? null
          : () async {
              await HapticFeedback.selectionClick();
              if (!context.mounted) return;
              final shouldLogout = await _confirmLogout(context);
              if (!shouldLogout) return;
              await ref.read(authActionsProvider.notifier).signOut();
            },
      leading: const _LeadingIcon(
        icon: Icons.logout_rounded,
        accent: AppColors.wrong,
        lightBg: AppColors.wrongBg,
        darkBg: AppColors.wrongBgDark,
      ),
      title: Text(
        isBusy ? context.l10n.settingsLoggingOut : context.l10n.commonLogOut,
        style: AppTextStyles.label(),
      ),
      subtitle: Text(
        context.l10n.settingsSignOutSubtitle,
        style: AppTextStyles.bodySm().copyWith(color: scheme.onSurfaceVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 10,
      ),
    );
  }
}

Future<bool> _confirmLogout(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(context.l10n.settingsLogOutConfirmTitle),
        content: Text(context.l10n.settingsLogOutConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.commonLogOut),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

class _ExternalLinkTile extends StatelessWidget {
  const _ExternalLinkTile({
    required this.icon,
    required this.accent,
    required this.lightBg,
    required this.darkBg,
    required this.title,
    required this.subtitle,
    required this.uriBuilder,
  });

  final IconData icon;
  final Color accent;
  final Color lightBg;
  final Color darkBg;
  final String title;
  final String subtitle;
  final Uri Function() uriBuilder;

  Future<void> _launch(BuildContext context) async {
    await HapticFeedback.selectionClick();
    final ok = await launchUrl(
      uriBuilder(),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      AppToast.showText(context, context.l10n.settingsLinkOpenFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: () => _launch(context),
      leading: _LeadingIcon(
        icon: icon,
        accent: accent,
        lightBg: lightBg,
        darkBg: darkBg,
      ),
      title: Text(title, style: AppTextStyles.label()),
      subtitle: Text(
        subtitle,
        style: AppTextStyles.bodySm().copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: Icon(
        Icons.open_in_new_rounded,
        size: 20,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 10,
      ),
    );
  }
}

class _LeadingIcon extends StatelessWidget {
  const _LeadingIcon({
    required this.icon,
    required this.accent,
    required this.lightBg,
    required this.darkBg,
  });

  final IconData icon;
  final Color accent;
  final Color lightBg;
  final Color darkBg;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark && accent == AppColors.gray800
        ? AppColors.gray100
        : accent;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: isDark ? darkBg : lightBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: iconColor, size: 22),
    );
  }
}

class _ContentLanguageTile extends ConsumerWidget {
  const _ContentLanguageTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final language = watchAppLanguage(ref);
    final isHindi = language == 'hi';

    return ListTile(
      leading: const _LeadingIcon(
        icon: Icons.translate_rounded,
        accent: AppColors.primaryDark,
        lightBg: AppColors.primaryLight,
        darkBg: AppColors.correctBgDark,
      ),
      title: Text(
        context.l10n.settingsLanguageTitle,
        style: AppTextStyles.label(),
      ),
      subtitle: Text(
        isHindi
            ? context.l10n.settingsLanguageSubtitleHi
            : context.l10n.settingsLanguageSubtitleEn,
        style: AppTextStyles.bodySm().copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: EnHiLanguageToggle(
        language: language,
        onChanged: (lang) => unawaited(switchAppLanguage(context, ref, lang)),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 10,
      ),
    );
  }
}

class _DarkModeTile extends ConsumerWidget {
  const _DarkModeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ref
        .watch(prefsServiceProvider)
        .when(
          data: (prefs) {
            return SwitchListTile(
              value: prefs.darkModeEnabled,
              onChanged: (v) async {
                await setDarkModeEnabled(ref: ref, darkModeEnabled: v);
              },
              secondary: _LeadingIcon(
                icon: prefs.darkModeEnabled
                    ? Icons.dark_mode_rounded
                    : Icons.light_mode_rounded,
                accent: AppColors.gray800,
                lightBg: AppColors.gray50,
                darkBg: AppColors.surfaceTertiaryDark,
              ),
              title: Text(
                context.l10n.settingsDarkMode,
                style: AppTextStyles.label(),
              ),
              subtitle: Text(
                context.l10n.settingsDarkModeSubtitle,
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 10,
              ),
            );
          },
          loading: () => const _SettingsLoadingTile(),
          error: (_, _) => const SizedBox.shrink(),
        );
  }
}

class _ReadingSizeTile extends ConsumerWidget {
  const _ReadingSizeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final index = ReadingFontScale.indexFor(
      ref.watch(readingFontScaleProvider),
    );
    final last = ReadingFontScale.steps.length - 1;

    void setIndex(int next) {
      if (next == index || next < 0 || next > last) return;
      HapticFeedback.selectionClick();
      ref.read(readingFontScaleProvider.notifier).setIndex(next);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 12, AppSpacing.lg, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _LeadingIcon(
                icon: Icons.format_size_rounded,
                accent: AppColors.purple,
                lightBg: AppColors.purpleBg,
                darkBg: AppColors.purpleBgDark,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.settingsReadingSize,
                      style: AppTextStyles.label(),
                    ),
                    Text(
                      context.l10n.settingsReadingSizeSubtitle,
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                readingSizeLabel(context, index),
                style: AppTextStyles.labelSm().copyWith(color: scheme.primary),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ReadingSizeStepper(index: index, onChanged: setIndex),
          const SizedBox(height: AppSpacing.md),
          const _ReadingSizePreview(),
        ],
      ),
    );
  }
}

class _ReadingSizePreview extends StatelessWidget {
  const _ReadingSizePreview();

  static const _question =
      'Which of the following statements about the Indian monsoon is correct?';
  static const _explanation =
      'The southwest monsoon reaches the Kerala coast in early June. That onset marks the usual start of the rainy season.';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final caption = AppTextStyles.caption().copyWith(
      color: scheme.onSurfaceVariant,
      letterSpacing: 0.4,
      fontWeight: FontWeight.w600,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.settingsPreview, style: caption),
          const SizedBox(height: 8),
          Text(
            _question,
            style: context.readingFont(
              AppTextStyles.question().copyWith(color: scheme.onSurface),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _explanation,
            style: context
                .readingFont(const TextStyle(fontSize: 13, height: 1.65))
                .copyWith(color: scheme.onSurface),
          ),
        ],
      ),
    );
  }
}

class _ShowCorrectAnswerTile extends ConsumerWidget {
  const _ShowCorrectAnswerTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ref
        .watch(prefsServiceProvider)
        .when(
          data: (prefs) {
            return SwitchListTile(
              value: prefs.showCorrectAnswerOnQuestion,
              onChanged: (v) async {
                final s = await ref.read(prefsServiceProvider.future);
                s.showCorrectAnswerOnQuestion = v;
                ref.invalidate(prefsServiceProvider);
              },
              secondary: const _LeadingIcon(
                icon: Icons.fact_check_outlined,
                accent: AppColors.warning,
                lightBg: AppColors.warningBg,
                darkBg: AppColors.warningBgDark,
              ),
              title: Text('Show correct option', style: AppTextStyles.label()),
              subtitle: Text(
                'Reveal the keyed answer on the question screen',
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 10,
              ),
            );
          },
          loading: () => const _SettingsLoadingTile(),
          error: (_, _) => const SizedBox.shrink(),
        );
  }
}

class _ConfidenceTrackingTile extends ConsumerWidget {
  const _ConfidenceTrackingTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ref
        .watch(prefsServiceProvider)
        .when(
          data: (prefs) {
            return SwitchListTile(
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
              secondary: const _LeadingIcon(
                icon: Icons.psychology_alt_rounded,
                accent: AppColors.primary,
                lightBg: AppColors.primaryLight,
                darkBg: AppColors.correctBgDark,
              ),
              title: Text(
                context.l10n.settingsConfidenceTitle,
                style: AppTextStyles.label(),
              ),
              subtitle: Text(
                context.l10n.settingsConfidenceSubtitle,
                style: AppTextStyles.bodySm().copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 10,
              ),
            );
          },
          loading: () => const _SettingsLoadingTile(),
          error: (_, _) => const SizedBox.shrink(),
        );
  }
}

class _PrelimsPersistentNotificationTile extends ConsumerWidget {
  const _PrelimsPersistentNotificationTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return ListTile(
        leading: const _LeadingIcon(
          icon: Icons.notifications_active_outlined,
          accent: AppColors.primary,
          lightBg: AppColors.primaryLight,
          darkBg: AppColors.correctBgDark,
        ),
        title: Text(
          context.l10n.settingsStatusBarReminder,
          style: AppTextStyles.label(),
        ),
        subtitle: Text(
          context.l10n.settingsAndroidOnly,
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 10,
        ),
      );
    }

    return ref
        .watch(prefsServiceProvider)
        .when(
          data: (prefs) {
            final enabled = prefs.prelimsPersistentNotificationEnabled;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                children: [
                  SwitchListTile(
                    value: enabled,
                    onChanged: (v) async {
                      final s = await ref.read(prefsServiceProvider.future);
                      s.prelimsPersistentNotificationEnabled = v;
                      ref.invalidate(prefsServiceProvider);
                      await PrelimsSurfacesRefresh.refreshAllSurfaces();
                    },
                    secondary: const _LeadingIcon(
                      icon: Icons.notifications_active_outlined,
                      accent: AppColors.primary,
                      lightBg: AppColors.primaryLight,
                      darkBg: AppColors.correctBgDark,
                    ),
                    title: Text(
                      context.l10n.settingsStatusBarReminder,
                      style: AppTextStyles.label(),
                    ),
                    subtitle: Text(
                      context.l10n.settingsStatusBarReminderSubtitle,
                      style: AppTextStyles.bodySm().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: 10,
                    ),
                  ),
                  AnimatedCrossFade(
                    firstChild: const SizedBox.shrink(),
                    secondChild: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.xs,
                        AppSpacing.lg,
                        0,
                      ),
                      child: Opacity(
                        opacity: enabled ? 1 : 0.55,
                        child: const _AndroidPrelimsNotificationPreview(),
                      ),
                    ),
                    crossFadeState: enabled
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    duration: const Duration(milliseconds: 180),
                  ),
                ],
              ),
            );
          },
          loading: () => const _SettingsLoadingTile(),
          error: (_, _) => const SizedBox.shrink(),
        );
  }
}

class _SettingsLoadingTile extends StatelessWidget {
  const _SettingsLoadingTile();

  @override
  Widget build(BuildContext context) {
    return const ListTile(
      contentPadding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      title: SizedBox(
        height: 18,
        child: Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
  }
}

class _AndroidPrelimsNotificationPreview extends ConsumerWidget {
  const _AndroidPrelimsNotificationPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targetDate =
        ref.watch(prelimsDateProvider).value ?? PrelimsCountdown.prelimsDate;
    final title = PrelimsCountdown.persistentNotificationTitle(
      targetDate: targetDate,
    );
    final body = PrelimsCountdown.persistentNotificationBody(
      targetDate: targetDate,
    );
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      elevation: 4,
      shadowColor: AppColors.gray900.withValues(alpha: 0.38),
      borderRadius: BorderRadius.circular(22),
      color: AppColors.gray900,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primary,
                    Color.lerp(primary, AppColors.gray900, 0.22)!,
                  ],
                ),
              ),
              child: const Icon(
                Icons.event_available_rounded,
                color: AppColors.onPrimary,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UPSC Prelims',
                    style: TextStyle(
                      color: AppColors.onPrimary.withValues(alpha: 0.55),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.onPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    body,
                    style: TextStyle(
                      color: AppColors.onPrimary.withValues(alpha: 0.9),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String readingSizeLabel(BuildContext context, int index) {
  final l10n = context.l10n;
  return switch (index) {
    0 => l10n.readingSizeSmall,
    1 => l10n.readingSizeDefault,
    2 => l10n.readingSizeMedium,
    3 => l10n.readingSizeLarge,
    _ => l10n.readingSizeExtraLarge,
  };
}
