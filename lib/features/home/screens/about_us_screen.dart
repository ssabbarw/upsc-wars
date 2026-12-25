import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/creator_contact.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';

class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key});

  static const _iosAppStoreId = '1550273627';

  Future<void> _launchExternal(BuildContext context, Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.aboutLinkFailed)));
    }
  }

  Future<void> _openStoreListing(BuildContext context) async {
    final inApp = InAppReview.instance;
    try {
      await inApp.openStoreListing(
        appStoreId: _iosAppStoreId,
        microsoftStoreId: null,
      );
      return;
    } catch (_) {
      // Fall back to external URL.
    }

    if (!context.mounted) return;
    final url = defaultTargetPlatform == TargetPlatform.iOS
        ? AppConstants.appStoreUrl
        : AppConstants.playStoreUrl;
    await _launchExternal(context, Uri.parse(url));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final landscape =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final portraitTablet = AppBreakpoints.isPortraitTablet(size);

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(context.l10n.settingsAboutUs),
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: AppColors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: landscape
            ? _LandscapeAbout(
                onRate: () => _openStoreListing(context),
                onEmail: () => _launchExternal(
                  context,
                  CreatorContact.mailtoFeedbackUri(),
                ),
                onTelegram: () => _launchExternal(
                  context,
                  Uri.parse(CreatorContact.telegramDirectUrl),
                ),
              )
            : _StackedAbout(
                portraitTablet: portraitTablet,
                onRate: () => _openStoreListing(context),
                onEmail: () => _launchExternal(
                  context,
                  CreatorContact.mailtoFeedbackUri(),
                ),
                onTelegram: () => _launchExternal(
                  context,
                  Uri.parse(CreatorContact.telegramDirectUrl),
                ),
              ),
      ),
    );
  }
}

class _StackedAbout extends StatelessWidget {
  const _StackedAbout({
    required this.portraitTablet,
    required this.onRate,
    required this.onEmail,
    required this.onTelegram,
  });

  final bool portraitTablet;
  final VoidCallback onRate;
  final VoidCallback onEmail;
  final VoidCallback onTelegram;

  @override
  Widget build(BuildContext context) {
    final hPad = portraitTablet ? AppSpacing.xxl : AppSpacing.lg;
    final maxWidth = portraitTablet ? 760.0 : double.infinity;

    return Align(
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
            _ProfileHero(wide: portraitTablet),
            const SizedBox(height: AppSpacing.lg),
            const _StoryCard(),
            const SizedBox(height: AppSpacing.lg),
            _InsightGrid(columns: portraitTablet ? 3 : 1),
            const SizedBox(height: AppSpacing.lg),
            const _GoalCard(),
            const SizedBox(height: AppSpacing.xl),
            _ConnectSection(
              stackedActions: !portraitTablet,
              onRate: onRate,
              onEmail: onEmail,
              onTelegram: onTelegram,
            ),
          ],
        ),
      ),
    );
  }
}

class _LandscapeAbout extends StatelessWidget {
  const _LandscapeAbout({
    required this.onRate,
    required this.onEmail,
    required this.onTelegram,
  });

  final VoidCallback onRate;
  final VoidCallback onEmail;
  final VoidCallback onTelegram;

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
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                const _ProfileHero(wide: false, compact: true),
                const SizedBox(height: AppSpacing.xl),
                _ConnectSection(
                  stackedActions: true,
                  showIntro: true,
                  onRate: onRate,
                  onEmail: onEmail,
                  onTelegram: onTelegram,
                ),
              ],
            ),
          ),
        ),
        VerticalDivider(width: 1, thickness: 0.5, color: borderColor),
        Expanded(
          child: ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            children: const [
              _StoryCard(),
              SizedBox(height: AppSpacing.lg),
              _InsightGrid(columns: 1),
              SizedBox(height: AppSpacing.lg),
              _GoalCard(),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({required this.wide, this.compact = false});

  final bool wide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final photo = compact ? 88.0 : (wide ? 104.0 : 92.0);
    final avatar = _ProfileAvatar(size: photo);

    final identity = Column(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          'Sachin Sabbarwal',
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: AppTextStyles.h1().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.primaryDeep.withValues(alpha: 0.45)
                : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            context.l10n.aboutExAspirant.replaceAll(RegExp(r'[()]'), ''),
            style: AppTextStyles.labelSm().copyWith(
              color: isDark ? AppColors.primaryLight : AppColors.primaryDark,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.l10n.settingsAboutUsSubtitle,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: AppTextStyles.bodySm().copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(wide ? AppSpacing.xl : AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: wide
          ? Row(
              children: [
                avatar,
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: identity),
              ],
            )
          : Column(
              children: [
                avatar,
                const SizedBox(height: AppSpacing.md),
                identity,
              ],
            ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.primary, width: 2.5),
      ),
      padding: const EdgeInsets.all(3),
      child: ClipOval(
        child: Image.asset(
          'assets/images/dev_pic.jpeg',
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => ColoredBox(
            color: scheme.surfaceContainerLow,
            child: Center(
              child: Text(
                'S',
                style: AppTextStyles.h2().copyWith(color: scheme.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryCard extends StatelessWidget {
  const _StoryCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paragraphs = _paragraphs(context.l10n.aboutWhyBody);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.aboutWhyTitle,
            style: AppTextStyles.h2().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < paragraphs.length; i++) ...[
            Text(
              paragraphs[i],
              style: AppTextStyles.body().copyWith(
                color: i == paragraphs.length - 1
                    ? scheme.onSurface
                    : scheme.onSurfaceVariant,
                fontWeight: i == paragraphs.length - 1
                    ? FontWeight.w600
                    : FontWeight.w400,
                height: 1.5,
              ),
            ),
            if (i < paragraphs.length - 1)
              const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }
}

class _InsightGrid extends StatelessWidget {
  const _InsightGrid({required this.columns});

  final int columns;

  @override
  Widget build(BuildContext context) {
    final items = [
      _InsightItem(
        icon: Icons.report_gmailerrorred_rounded,
        accent: AppColors.wrong,
        title: _cleanBullet(context.l10n.aboutBullet1),
        detail: _cleanArrow(context.l10n.aboutArrow1),
      ),
      _InsightItem(
        icon: Icons.trending_up_rounded,
        accent: AppColors.correct,
        title: _cleanBullet(context.l10n.aboutBullet2),
        detail: _cleanArrow(context.l10n.aboutArrow2),
      ),
      _InsightItem(
        icon: Icons.psychology_alt_rounded,
        accent: AppColors.warning,
        title: _cleanBullet(context.l10n.aboutBullet3),
        detail: _cleanArrow(context.l10n.aboutArrow3),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.xs),
          child: Text(
            context.l10n.aboutHelpsFind,
            style: AppTextStyles.label().copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (columns <= 1)
          Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                _InsightCard(item: items[i]),
                if (i < items.length - 1) const SizedBox(height: AppSpacing.sm),
              ],
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(child: _InsightCard(item: items[i], tall: true)),
              ],
            ],
          ),
      ],
    );
  }
}

class _InsightItem {
  const _InsightItem({
    required this.icon,
    required this.accent,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String detail;
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.item, this.tall = false});

  final _InsightItem item;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = item.accent.withValues(alpha: isDark ? 0.22 : 0.1);

    final iconWell = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      alignment: Alignment.center,
      child: Icon(item.icon, size: 20, color: item.accent),
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          style: AppTextStyles.label().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          item.detail,
          style: AppTextStyles.bodySm().copyWith(
            color: item.accent,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: tall
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                iconWell,
                const SizedBox(height: AppSpacing.sm),
                text,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                iconWell,
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: text),
              ],
            ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paragraphs = _paragraphs(context.l10n.aboutGoalBody);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.primaryDeep.withValues(alpha: 0.35)
            : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < paragraphs.length; i++) ...[
            Text(
              paragraphs[i],
              style: AppTextStyles.body().copyWith(
                color: scheme.onSurface,
                fontWeight: i == 2 ? FontWeight.w700 : FontWeight.w400,
                height: 1.5,
              ),
            ),
            if (i < paragraphs.length - 1)
              const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

class _ConnectSection extends StatelessWidget {
  const _ConnectSection({
    required this.stackedActions,
    required this.onRate,
    required this.onEmail,
    required this.onTelegram,
    this.showIntro = true,
  });

  final bool stackedActions;
  final bool showIntro;
  final VoidCallback onRate;
  final VoidCallback onEmail;
  final VoidCallback onTelegram;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final connectCopy = _paragraphs(
      context.l10n.aboutConnectBody,
    ).where((p) => !p.contains(AppConstants.supportEmail)).join('\n\n');
    final reviewCopy = _paragraphs(context.l10n.aboutReviewBody).join('\n\n');

    final actions = [
      _ActionSpec(
        icon: Icons.star_rate_rounded,
        accent: AppColors.warning,
        title: context.l10n.aboutRateReview,
        subtitle: context.l10n.aboutReviews,
        onTap: onRate,
        emphasized: true,
      ),
      _ActionSpec(
        icon: Icons.mark_email_unread_outlined,
        accent: AppColors.info,
        title: context.l10n.aboutFeedbackEmail,
        subtitle: AppConstants.supportEmail,
        onTap: onEmail,
      ),
      _ActionSpec(
        icon: Icons.send_rounded,
        accent: AppColors.primary,
        title: context.l10n.aboutFeedbackTelegram,
        subtitle: 't.me/upsc_wars_sachin',
        onTap: onTelegram,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.aboutConnect,
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (showIntro) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            connectCopy,
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            reviewCopy,
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (stackedActions)
          Column(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                _ActionTile(spec: actions[i]),
                if (i < actions.length - 1)
                  const SizedBox(height: AppSpacing.sm),
              ],
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(child: _ActionTile(spec: actions[i], compact: true)),
              ],
            ],
          ),
      ],
    );
  }
}

class _ActionSpec {
  const _ActionSpec({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.emphasized = false,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool emphasized;
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.spec, this.compact = false});

  final _ActionSpec spec;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = spec.accent.withValues(alpha: isDark ? 0.22 : 0.12);

    return Material(
      color: spec.emphasized
          ? (isDark
                ? AppColors.primaryDeep.withValues(alpha: 0.4)
                : AppColors.primaryLight)
          : scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: spec.onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: spec.emphasized
                  ? AppColors.primary.withValues(alpha: 0.35)
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              width: 0.5,
            ),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      alignment: Alignment.center,
                      child: Icon(spec.icon, size: 20, color: spec.accent),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      spec.title,
                      style: AppTextStyles.label().copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      spec.subtitle,
                      style: AppTextStyles.caption().copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      alignment: Alignment.center,
                      child: Icon(spec.icon, size: 20, color: spec.accent),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.title,
                            style: AppTextStyles.label().copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            spec.subtitle,
                            style: AppTextStyles.caption().copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

List<String> _paragraphs(String body) => body
    .split(RegExp(r'\n\s*\n'))
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty)
    .toList();

String _cleanBullet(String raw) =>
    raw.replaceFirst(RegExp(r'^[•\-\s]+'), '').trim();

String _cleanArrow(String raw) =>
    raw.replaceFirst(RegExp(r'^[\s→\-]+'), '').trim();
