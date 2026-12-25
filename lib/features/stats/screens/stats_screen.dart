import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/constants/subject_constants.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/subject_icon.dart';
import '../../practice_tests/providers/practice_catalog_provider.dart';
import '../../practice_tests/widgets/practice_insights_view.dart';

/// Season stats in the same shape as a subject or topic: accuracy, Sure and
/// educated guess, traps, then confident mistakes and guess mistakes.
///
/// All subjects rolls ratings and traps across every subject, and lists
/// confident mistakes and guesses by subject. A subject pill keeps only
/// that subject.
class StatsScreen extends HookConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = GoRouterState.of(context).uri.queryParameters['subject'];
    final catalog = ref.watch(practiceCatalogProvider);
    final scheme = Theme.of(context).colorScheme;

    useEffect(() {
      unawaited(
        Analytics.track(ref, StatsViewedEvent(subject: selected ?? 'all')),
      );
      return null;
    }, [selected]);

    final size = MediaQuery.sizeOf(context);
    final portraitTablet = AppBreakpoints.isPortraitTablet(size);
    final landscapeTablet =
        AppBreakpoints.isLandscapeTablet(size) &&
        size.width >= AppBreakpoints.largeTablet;
    final hPad = portraitTablet ? AppSpacing.xl : AppSpacing.lg;

    void selectSubject(String? slug) {
      if (slug == null) {
        context.go('/stats');
      } else {
        context.go('/stats?subject=${Uri.encodeQueryComponent(slug)}');
      }
    }

    Widget insights() {
      return catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(practiceStructureProvider),
            child: Text(context.l10n.commonRetry),
          ),
        ),
        data: (_) {
          if (selected == null) {
            return const PracticeSubjectInsightsView.all();
          }
          return PracticeSubjectInsightsView(
            key: ValueKey(selected),
            subject: selected,
          );
        },
      );
    }

    if (landscapeTablet) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final railWidth = size.width >= 1100 ? 320.0 : 280.0;
      final railFill = Color.lerp(
        scheme.surfaceContainerLowest,
        AppColors.primary,
        isDark ? 0.10 : 0.05,
      )!;
      return Scaffold(
        backgroundColor: scheme.surfaceContainerLowest,
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: railWidth,
                child: ColoredBox(
                  color: railFill,
                  child: _SubjectRail(
                    selected: selected,
                    onSelect: selectSubject,
                  ),
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 0.5,
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
              Expanded(child: insights()),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.md, hPad, 0),
              child: Text(
                context.l10n.statsTitle,
                style: AppTextStyles.h2().copyWith(color: scheme.onSurface),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: _Pills(
                selected: selected,
                wrap: portraitTablet,
                onSelect: selectSubject,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(child: insights()),
          ],
        ),
      ),
    );
  }
}

class _SubjectRail extends StatelessWidget {
  const _SubjectRail({required this.selected, required this.onSelect});

  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: [
        Text(
          context.l10n.statsTitle,
          style: AppTextStyles.h2().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _RailSubject(
          label: context.l10n.statsAllSubjects,
          selected: selected == null,
          onTap: () => onSelect(null),
        ),
        for (final def in SubjectConstants.ordered)
          _RailSubject(
            label: def.displayName,
            slug: def.slug,
            accent: def.accentColor,
            icon: def.materialIcon,
            selected: selected == def.slug,
            onTap: () => onSelect(def.slug),
          ),
      ],
    );
  }
}

class _RailSubject extends StatelessWidget {
  const _RailSubject({
    required this.label,
    required this.selected,
    required this.onTap,
    this.slug,
    this.accent,
    this.icon,
  });

  final String label;
  final String? slug;
  final Color? accent;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = accent ?? AppColors.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Material(
        color: selected
            ? tint.withValues(alpha: isDark ? 0.22 : 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                if (slug == null)
                  Icon(
                    Icons.grid_view_rounded,
                    size: 22,
                    color: selected
                        ? AppColors.primary
                        : scheme.onSurfaceVariant,
                  )
                else
                  SubjectIcon(
                    subjectSlug: slug!,
                    color: tint,
                    fallbackIcon: icon ?? Icons.school_outlined,
                    size: 22,
                  ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelSm().copyWith(
                      color: scheme.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
}

class _Pills extends StatelessWidget {
  const _Pills({
    required this.selected,
    required this.onSelect,
    this.wrap = false,
  });

  final String? selected;
  final ValueChanged<String?> onSelect;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final pills = <Widget>[
      _Pill(
        label: context.l10n.statsAllSubjects,
        selected: selected == null,
        onTap: () => onSelect(null),
      ),
      for (final def in SubjectConstants.ordered)
        _Pill(
          label: def.displayName,
          selected: selected == def.slug,
          onTap: () => onSelect(def.slug),
        ),
    ];
    if (wrap) {
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: pills,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < pills.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            pills[i],
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary.withValues(alpha: 0.16),
      labelStyle: AppTextStyles.caption().copyWith(
        color: selected ? AppColors.primary : scheme.onSurface,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}
