import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/providers/app_language_helpers.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../home/domain/daily_rituals.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../data/fomo_pulse_share.dart';
import '../domain/fomo_pulse_models.dart';
import '../fomo_pulse_constants.dart';
import '../providers/fomo_pulse_providers.dart';
import '../widgets/fomo_pulse_mcq_panel.dart';
import '../../../l10n/l10n.dart';

class FomoPulseDetailScreen extends HookConsumerWidget {
  const FomoPulseDetailScreen({
    super.key,
    required this.pulseId,
    this.entrySource = FomoPulseConstants.entryInApp,
  });

  final String pulseId;
  final String entrySource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(fomoPulseDetailProvider(pulseId));
    // From a CA Shot notification, back should land on the list. Share / cold
    // `go` without a stack still falls through to Home so the app does not exit.
    final canPop = context.canPop();
    void leave() {
      if (canPop) {
        context.pop();
        return;
      }
      if (entrySource == FomoPulseConstants.entryPush) {
        context.go(FomoPulseConstants.hubLocation);
        return;
      }
      context.go('/');
    }

    useEffect(() {
      unawaited(markDailyRitualOpened(ref, DailyRitualIds.caShots));
      unawaited(
        Analytics.track(
          ref,
          CaShotOpenedEvent(pulseId: pulseId, source: entrySource),
        ),
      );
      return null;
    }, [pulseId, entrySource]);

    final isLandscapeTablet = AppBreakpoints.isLandscapeTablet(
      MediaQuery.sizeOf(context),
    );
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        leave();
      },
      child: Scaffold(
        backgroundColor: isLandscapeTablet
            ? scheme.surfaceContainerLowest
            : null,
        appBar: AppBar(
          title: const Text('CA Shot'),
          backgroundColor: isLandscapeTablet
              ? scheme.surfaceContainerLowest
              : null,
          surfaceTintColor: isLandscapeTablet ? AppColors.transparent : null,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: leave,
          ),
          actions: [
            async.maybeWhen(
              data: (data) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (data.pulse.sourceUrl.isNotEmpty)
                    IconButton(
                      tooltip: context.l10n.fpReadSource,
                      onPressed: () async {
                        final uri = Uri.tryParse(data.pulse.sourceUrl);
                        if (uri != null) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                      icon: const Icon(Icons.open_in_new),
                    ),
                  IconButton(
                    tooltip: context.l10n.fpShare,
                    onPressed: () => unawaited(
                      shareFomoPulse(
                        data.pulse,
                        stats: data.pulse.communityStats(
                          minAttempts: FomoPulseConstants.minStatsAttempts,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.share_outlined),
                  ),
                ],
              ),
              orElse: () => const SizedBox.shrink(),
            ),
            if (isLandscapeTablet) const SizedBox(width: AppSpacing.sm),
          ],
        ),
        body: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off_rounded, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    context.l10n.fpLoadFailed,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.fpCheckNet,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () =>
                        ref.invalidate(fomoPulseDetailProvider(pulseId)),
                    icon: const Icon(Icons.refresh),
                    label: Text(context.l10n.commonRetry),
                  ),
                ],
              ),
            ),
          ),
          data: (data) => _PulseBody(
            pulse: data.pulse,
            attempt: data.attempt,
            entrySource: entrySource,
          ),
        ),
      ),
    );
  }
}

class _PulseBody extends HookConsumerWidget {
  const _PulseBody({
    required this.pulse,
    required this.attempt,
    required this.entrySource,
  });

  final FomoPulse pulse;
  final FomoPulseAttemptState? attempt;
  final String entrySource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final alreadyAttempted = attempt?.attempted == true;
    final showFullSummary = useState(false);
    final tabController = useTabController(initialLength: 2);

    final isHi = watchAppLanguage(ref) == 'hi';
    final summary = pulse.listBody(preferHindi: isHi);
    final points = isHi && pulse.upscPointsHi.isNotEmpty
        ? pulse.upscPointsHi
        : pulse.upscPoints;
    final summaryText = summary.isNotEmpty ? summary : pulse.body;
    final heading = pulse.displayHeadline(preferHindi: isHi);

    final isLandscapeTablet = AppBreakpoints.isLandscapeTablet(
      MediaQuery.sizeOf(context),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final stats = pulse.communityStats();

    useEffect(() {
      unawaited(
        Analytics.track(
          ref,
          CaShotSummaryViewedEvent(pulseId: pulse.pulseId, source: entrySource),
        ),
      );
      var mcqLogged = false;
      void logMcq() {
        if (mcqLogged) return;
        mcqLogged = true;
        unawaited(
          Analytics.track(
            ref,
            CaShotMcqOpenedEvent(
              pulseId: pulse.pulseId,
              source: entrySource,
              alreadyAttempted: alreadyAttempted,
            ),
          ),
        );
      }

      if (isLandscapeTablet) {
        logMcq();
      }
      void onTab() {
        if (tabController.index != 1) return;
        logMcq();
      }

      tabController.addListener(onTab);
      return () => tabController.removeListener(onTab);
    }, [pulse.pulseId, entrySource, isLandscapeTablet]);

    if (isLandscapeTablet) {
      return SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxl,
                AppSpacing.sm,
                AppSpacing.xxl,
                AppSpacing.lg,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: _LandscapePaneCard(
                      borderColor: borderColor,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _HeaderCard(
                              heading: heading,
                              pulse: pulse,
                              summary: summaryText,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _NewsImage(
                              imageUrl: pulse.imageUrl,
                              imageSource: pulse.imageSource,
                              sourceUrl: pulse.sourceUrl,
                              useAspectRatio: true,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _SectionBlock(
                              title: context.l10n.fpNewsSummary,
                              icon: Icons.article_outlined,
                              headerColor: AppColors.primaryLight,
                              titleColor: AppColors.primaryDark,
                              horizontalPadding: 0,
                              child: Text(
                                summaryText,
                                style: AppTextStyles.bodyMd().copyWith(
                                  height: 1.55,
                                ),
                              ),
                            ),
                            if (points.isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpacing.lg,
                                ),
                                child: Divider(height: 1, thickness: 1),
                              ),
                              _SectionBlock(
                                title: context.l10n.fpWhyRelevant,
                                icon: Icons.track_changes_outlined,
                                headerColor: const Color(0xFFF3E8FF),
                                titleColor: const Color(0xFF6D28D9),
                                horizontalPadding: 0,
                                child: _BulletPoints(lines: points),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    flex: 5,
                    child: _LandscapePaneCard(
                      borderColor: borderColor,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (stats != null && !alreadyAttempted) ...[
                              _SectionBlock(
                                title: 'Challenge',
                                icon: Icons.bolt_outlined,
                                headerColor: AppColors.warningBg,
                                titleColor: AppColors.warningText,
                                horizontalPadding: 0,
                                child: Text(
                                  context.l10n.fpCanYou(stats.breakdownLine),
                                  style: AppTextStyles.label().copyWith(
                                    color: AppColors.warningText,
                                  ),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: AppSpacing.lg,
                                ),
                                child: Divider(height: 1, thickness: 1),
                              ),
                            ],
                            _SectionBlock(
                              title: context.l10n.fpAttemptMcq,
                              icon: Icons.quiz_outlined,
                              headerColor: AppColors.primaryLight,
                              titleColor: AppColors.primaryDark,
                              horizontalPadding: 0,
                              child: FomoPulseMcqPanel(
                                pulse: pulse,
                                existingAttempt: attempt,
                                entrySource: entrySource,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: scheme.onSurfaceVariant,
          labelStyle: AppTextStyles.label().copyWith(
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: AppTextStyles.label(),
          indicatorColor: AppColors.primary,
          indicatorWeight: 2.5,
          dividerColor: scheme.outlineVariant.withValues(alpha: 0.45),
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          tabs: const [
            Tab(text: 'News'),
            Tab(text: 'MCQ'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: tabController,
            children: [
              ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: _HeaderCard(
                      heading: heading,
                      pulse: pulse,
                      summary: summaryText,
                    ),
                  ),
                  _SectionBlock(
                    title: context.l10n.fpNewsSummary,
                    icon: Icons.article_outlined,
                    headerColor: AppColors.primaryLight,
                    titleColor: AppColors.primaryDark,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _NewsImage(
                          imageUrl: pulse.imageUrl,
                          imageSource: pulse.imageSource,
                          sourceUrl: pulse.sourceUrl,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          summaryText,
                          maxLines: showFullSummary.value ? null : 3,
                          overflow: showFullSummary.value
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: AppTextStyles.bodySm().copyWith(height: 1.45),
                        ),
                        if (summaryText.length > 140) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => showFullSummary.value =
                                  !showFullSummary.value,
                              child: Text(
                                showFullSummary.value
                                    ? context.l10n.fpShowLess
                                    : context.l10n.fpReadMore,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (points.isNotEmpty) ...[
                    const _SectionDivider(),
                    _SectionBlock(
                      title: context.l10n.fpWhyRelevant,
                      icon: Icons.track_changes_outlined,
                      headerColor: const Color(0xFFF3E8FF),
                      titleColor: const Color(0xFF6D28D9),
                      child: _BulletPoints(lines: points),
                    ),
                  ],
                  const _SectionDivider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: FilledButton.icon(
                      onPressed: () => tabController.animateTo(1),
                      icon: const Icon(Icons.quiz_outlined),
                      label: Text(
                        alreadyAttempted
                            ? context.l10n.fpReviewAttempt
                            : context.l10n.fpAttemptMcq,
                      ),
                    ),
                  ),
                ],
              ),
              ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                children: [
                  if (stats != null && !alreadyAttempted) ...[
                    _SectionBlock(
                      title: 'Challenge',
                      icon: Icons.bolt_outlined,
                      headerColor: AppColors.warningBg,
                      titleColor: AppColors.warningText,
                      child: Text(
                        context.l10n.fpCanYou(stats.breakdownLine),
                        style: AppTextStyles.label().copyWith(
                          color: AppColors.warningText,
                        ),
                      ),
                    ),
                    const _SectionDivider(),
                  ],
                  _SectionBlock(
                    title: context.l10n.fpAttemptMcq,
                    icon: Icons.quiz_outlined,
                    headerColor: AppColors.primaryLight,
                    titleColor: AppColors.primaryDark,
                    child: FomoPulseMcqPanel(
                      pulse: pulse,
                      existingAttempt: attempt,
                      entrySource: entrySource,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Divider(
        height: 1,
        thickness: 1,
        color: Theme.of(
          context,
        ).colorScheme.outlineVariant.withValues(alpha: 0.45),
      ),
    );
  }
}

class _LandscapePaneCard extends StatelessWidget {
  const _LandscapePaneCard({required this.borderColor, required this.child});

  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: borderColor, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({
    required this.title,
    required this.child,
    required this.icon,
    required this.headerColor,
    required this.titleColor,
    this.horizontalPadding = AppSpacing.lg,
  });

  final String title;
  final Widget child;
  final IconData icon;
  final Color headerColor;
  final Color titleColor;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: titleColor),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyles.label().copyWith(
                      fontWeight: FontWeight.w800,
                      color: titleColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: child,
        ),
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.heading,
    required this.pulse,
    required this.summary,
  });

  final String heading;
  final FomoPulse pulse;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metaLine = _headerMetaLine(pulse, summary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: AppTextStyles.h2().copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          metaLine,
          style: AppTextStyles.caption().copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _NewsImage extends StatelessWidget {
  const _NewsImage({
    required this.imageUrl,
    this.imageSource = '',
    this.sourceUrl = '',
    this.useAspectRatio = false,
  });

  final String imageUrl;
  final String imageSource;
  final String sourceUrl;
  final bool useAspectRatio;
  static const double _height = 168;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final credit = _newsCreditLabel(imageSource, sourceUrl);
    final Widget imageContent = imageUrl.trim().isEmpty
        ? ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Center(
              child: Icon(Icons.image_outlined, color: scheme.onSurfaceVariant),
            ),
          )
        : Image.network(
            imageUrl,
            width: double.infinity,
            height: useAspectRatio ? null : _height,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => ColoredBox(
              color: scheme.surfaceContainerHighest,
              child: Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          );
    final Widget image = ClipRRect(
      borderRadius: BorderRadius.circular(
        useAspectRatio ? AppRadius.md : AppRadius.sm,
      ),
      child: useAspectRatio
          ? AspectRatio(aspectRatio: 16 / 9, child: imageContent)
          : SizedBox(
              width: double.infinity,
              height: _height,
              child: imageContent,
            ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        image,
        if (credit.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          _NewsCreditLine(label: credit, sourceUrl: sourceUrl),
        ],
      ],
    );
  }
}

class _NewsCreditLine extends StatelessWidget {
  const _NewsCreditLine({required this.label, required this.sourceUrl});

  final String label;
  final String sourceUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = AppTextStyles.caption().copyWith(
      color: scheme.onSurfaceVariant,
    );
    final uri = Uri.tryParse(sourceUrl.trim());
    final canOpen = uri != null && uri.hasScheme && sourceUrl.trim().isNotEmpty;
    if (!canOpen) {
      return Text(label, style: style);
    }
    return InkWell(
      onTap: () =>
          unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
      child: Text(
        label,
        style: style.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _BulletPoints extends StatelessWidget {
  const _BulletPoints({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          if (line.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text('• $line', style: AppTextStyles.bodySm()),
            ),
      ],
    );
  }
}

String _newsCreditLabel(String imageSource, String sourceUrl) {
  final photo = imageSource.trim();
  if (photo.isNotEmpty) return appL10n.fpPhoto(photo);
  final host = _sourceHost(sourceUrl);
  if (host.isNotEmpty) return appL10n.fpSource(host);
  return '';
}

String _sourceHost(String sourceUrl) {
  final uri = Uri.tryParse(sourceUrl.trim());
  final host = (uri?.host ?? '').trim();
  if (host.isEmpty) return '';
  return host.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
}

String _headerMetaLine(FomoPulse pulse, String summary) {
  final q = pulse.question;
  final parts = <String>[
    if (q.gsSubject.trim().isNotEmpty) q.gsSubject.trim(),
    if (q.topic.trim().isNotEmpty) q.topic.trim(),
    if (_prettyQuestionType(q.questionType).isNotEmpty)
      _prettyQuestionType(q.questionType),
  ];
  if (parts.isNotEmpty) return parts.join('  ·  ');

  final sentAt = pulse.sentAt;
  final dateLabel = sentAt == null
      ? appL10n.mpToday
      : DateFormat('d MMM y').format(sentAt.toLocal());
  final readMins =
      (summary.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length / 130)
          .ceil()
          .clamp(1, 6);
  return appL10n.fpMetaLine(dateLabel, readMins);
}

String _prettyQuestionType(String raw) {
  final t = raw.trim();
  if (t.isEmpty || t.toLowerCase() == 'direct') return '';
  return t.replaceAll('-', ' ');
}
