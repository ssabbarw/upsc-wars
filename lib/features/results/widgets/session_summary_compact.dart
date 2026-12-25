import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_global_dispatch.dart';
import '../../../core/analytics/screen_flow_analytics.dart';
import '../../../core/responsive/app_breakpoints.dart';
import '../../../core/domain/entities/session_result.dart';
import '../../../core/domain/entities/test_question.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/providers/prefs_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../home/domain/create_get_started_session_use_case.dart';
import '../../home/domain/demo_diagnostic_ephemeral_store.dart';
import '../../practice_tests/domain/insight_improve.dart';
import '../domain/session_insight_case.dart';
import '../domain/session_insight_metrics.dart';
import '../providers/session_coach_providers.dart';
import '../providers/session_topic_accuracy_provider.dart';
import 'demo_results_review_coach_overlay.dart';
import 'questions_to_review_card.dart';
import 'session_insight_hero_card.dart';
import '../../../l10n/l10n.dart';

void _openSessionHistoryReview(
  BuildContext context,
  String sessionId, {
  bool focusWrong = false,
  String? analyticsFeatureKey,
}) {
  maybeMarkDemoDiagnosticReviewOpened(
    sessionId,
    analyticsFeatureKey: analyticsFeatureKey,
  );
  final loc = focusWrong
      ? '/history/$sessionId?focus=wrong'
      : '/history/$sessionId';
  final path = GoRouter.of(context).state.uri.path;
  if (path.startsWith('/danger-zone/') || path.startsWith('/mistake-review')) {
    context.pushReplacement(loc);
  } else {
    context.push(loc);
  }
}

/// Scales spacing and typography to fit smaller result viewports.
class _SummaryLayoutMetrics {
  const _SummaryLayoutMetrics(this.factor, {this.tablet = false});

  factory _SummaryLayoutMetrics.fromViewport(
    Size size, {
    required bool tablet,
  }) {
    if (tablet) {
      final factor = (size.shortestSide / 720).clamp(1.0, 1.2);
      return _SummaryLayoutMetrics(factor, tablet: true);
    }
    final factor = (size.height / 740).clamp(0.72, 1.0);
    return _SummaryLayoutMetrics(factor);
  }

  final double factor;
  final bool tablet;

  bool get compact => !tablet && factor < 0.88;
  double get sectionGap => (tablet ? AppSpacing.md : AppSpacing.sm) * factor;
  double get cardPadding => (tablet ? AppSpacing.xl : AppSpacing.md) * factor;
  double get scoreFontSize => (tablet ? 40 : 32) * factor;
  double get gaugeWidth => (tablet ? 120 : 96) * factor;
  double get gaugeHeight => (tablet ? 68 : 54) * factor;
  double get gaugeStroke => (7 * factor).clamp(5.0, tablet ? 8.0 : 7.0);
  double get statIconSize => (16 * factor).clamp(12.0, 16.0);
  double get statSubFontSize => (8 * factor).clamp(7.0, 8.0);
  double get statLabelFontSize => (9 * factor).clamp(8.0, 9.0);
  double get revisionIconSize => (28 * factor).clamp(22.0, 28.0);
  double get buttonHeight => tablet ? 52.0 : (48 * factor).clamp(40.0, 48.0);
  int get defaultTopicCount => factor < 0.82 ? 2 : 3;
}

/// Max content width for the phone stacked layout.
const _kPhoneMaxWidth = 560.0;

/// Max content width for a portrait tablet stacked layout.
const _kPortraitTabletMaxWidth = 760.0;

/// Max content width for a landscape tablet two-column layout.
const _kLandscapeTabletMaxWidth = 1120.0;

/// One-screen session summary: score, insight hero, and pinned actions.
///
/// Must be given a bounded height. Content shrinks to fit that height and only
/// scrolls when extra cards ([leading]) would make it unreadably small.
class SessionSummaryCompactView extends HookConsumerWidget {
  const SessionSummaryCompactView({
    super.key,
    required this.sessionId,
    required this.result,
    required this.displaySubjectName,
    this.leading = const [],
  });

  final String sessionId;
  final SessionResult result;
  final String displaySubjectName;

  /// Feature-specific cards shown above the score (battle, shared leaderboard).
  final List<Widget> leading;

  bool get _canSubjectScope =>
      result.subject.isNotEmpty && result.subject != 'revision_quick';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final insightCaseAsync = ref.watch(_insightCaseProvider(result));
    final topicRowsAsync = ref.watch(sessionTopicAccuracyProvider(sessionId));
    final questionsAsync = ref.watch(_sessionQuestionsProvider(sessionId));
    final historyArg = (
      sessionId: sessionId,
      subject: result.subject,
      topic: result.topic,
    );
    final historyAsync = _canSubjectScope
        ? ref.watch(sessionCoachHistoryProvider(historyArg))
        : const AsyncValue<SessionCoachHistory>.data(
            SessionCoachHistory(chartPoints: []),
          );
    final mistakesCtaKey = useMemoized(GlobalKey.new);
    final reviewAllKey = useMemoized(GlobalKey.new);
    final reviewCoachRequested = useRef(false);
    final isDemo =
        result.analyticsFeatureKey ==
        CreateGetStartedSessionUseCase.analyticsKey;
    final insightCase = insightCaseAsync.asData?.value;
    final highlightMistakes =
        insightCase != null &&
        (usesMistakeReviewFlow(insightCase) ||
            insightCase == SessionInsightCase.d);

    useEffect(() {
      if (!isDemo || insightCase == null) return null;
      if (reviewCoachRequested.value) return null;
      reviewCoachRequested.value = true;
      var cancelled = false;
      OverlayEntry? entry;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(() async {
          final prefs = await ref.read(prefsServiceProvider.future);
          if (cancelled || !context.mounted) return;
          if (prefs.demoResultsReviewCoachSeen) return;
          prefs.demoResultsReviewCoachSeen = true;
          void dismiss() {
            final current = entry;
            if (current != null && current.mounted) current.remove();
          }

          entry = OverlayEntry(
            builder: (ctx) => DemoResultsReviewCoachOverlay(
              mistakesKey: highlightMistakes ? mistakesCtaKey : null,
              reviewAllKey: reviewAllKey,
              topicsKey: null,
              onDismiss: dismiss,
            ),
          );
          Overlay.of(context).insert(entry!);
        }());
      });
      return () {
        cancelled = true;
        final current = entry;
        if (current != null && current.mounted) current.remove();
      };
    }, [insightCase]);

    final marksRows = questionsAsync.maybeWhen(
      data: computeTopicMarksLost,
      orElse: () => <TopicMarksLost>[],
    );
    final topRisk = topRiskTopicByMarksLost(marksRows);
    final weak = topicRowsAsync.maybeWhen(
      data: pickWeakestTopicForCoach,
      orElse: () => null,
    );

    final loggedCase = useRef<SessionInsightCase?>(null);

    useEffect(() {
      if (!insightCaseAsync.hasValue) return null;
      final c = insightCaseAsync.requireValue;
      if (loggedCase.value == c) return null;
      loggedCase.value = c;
      logSessionInsightCaseShown(ref, insightCase: c, result: result);
      return null;
    }, [insightCaseAsync]);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final screen = MediaQuery.sizeOf(context);
        final tablet = AppBreakpoints.isTabletSize(screen);
        final landscapeTablet =
            tablet && size.width >= 700 && size.width > size.height;
        final metrics = _SummaryLayoutMetrics.fromViewport(
          screen,
          tablet: tablet,
        );

        Widget scoreCard({required bool fillHeight}) => _CompactScoreRow(
          result: result,
          displaySubjectName: displaySubjectName,
          scheme: scheme,
          isDark: isDark,
          historyAsync: historyAsync,
          canScope: _canSubjectScope,
          metrics: metrics,
          fillHeight: fillHeight,
        );
        Widget heroCard({required bool fillHeight}) => insightCaseAsync.when(
          loading: () {
            const spinner = Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
            if (fillHeight) return const SizedBox.expand(child: spinner);
            return SizedBox(height: 120 * metrics.factor, child: spinner);
          },
          error: (_, _) => const SizedBox.shrink(),
          data: (insightCase) => SessionInsightHeroCard(
            sessionId: sessionId,
            result: result,
            insightCase: insightCase,
            topRiskTopic: topRisk?.topic,
            topRiskPct: topRisk?.pctOfLoss,
            weakestTopicName: weak?.topic,
            compact: metrics.compact,
            fillHeight: fillHeight,
            reviewCtaKey: highlightMistakes ? mistakesCtaKey : null,
          ),
        );
        final reviewAll = _ReviewAllButton(
          sessionId: sessionId,
          questionCount: result.questionCount,
          metrics: metrics,
          highlightKey: reviewAllKey,
          analyticsFeatureKey: result.analyticsFeatureKey,
        );
        final done = _BackToHomeButton(
          sessionId: sessionId,
          scheme: scheme,
          metrics: metrics,
          analyticsFeatureKey: result.analyticsFeatureKey,
        );
        final gap = metrics.sectionGap;

        if (landscapeTablet) {
          return _LandscapeTabletSummaryLayout(
            leading: leading,
            scoreCard: scoreCard(fillHeight: true),
            heroCard: heroCard(fillHeight: true),
            reviewAll: reviewAll,
            done: done,
            gap: gap,
          );
        }
        if (tablet) {
          return _PortraitTabletSummaryLayout(
            leading: leading,
            scoreCard: scoreCard(fillHeight: false),
            heroCard: heroCard(fillHeight: false),
            reviewAll: reviewAll,
            done: done,
            gap: gap,
          );
        }
        return _PhoneSummaryLayout(
          leading: leading,
          scoreCard: scoreCard(fillHeight: false),
          heroCard: heroCard(fillHeight: false),
          reviewAll: reviewAll,
          done: done,
          gap: gap,
        );
      },
    );
  }
}

/// Phones: stacked cards that shrink to fit the space above pinned actions.
class _PhoneSummaryLayout extends StatelessWidget {
  const _PhoneSummaryLayout({
    required this.leading,
    required this.scoreCard,
    required this.heroCard,
    required this.reviewAll,
    required this.done,
    required this.gap,
  });

  final List<Widget> leading;
  final Widget scoreCard;
  final Widget heroCard;
  final Widget reviewAll;
  final Widget done;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kPhoneMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _FitToHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final w in leading) w,
                    scoreCard,
                    SizedBox(height: gap),
                    heroCard,
                  ],
                ),
              ),
            ),
            SizedBox(height: gap),
            reviewAll,
            const SizedBox(height: AppSpacing.sm),
            done,
          ],
        ),
      ),
    );
  }
}

/// Portrait tablets: a wider stacked column, top-aligned, with actions in a row.
class _PortraitTabletSummaryLayout extends StatelessWidget {
  const _PortraitTabletSummaryLayout({
    required this.leading,
    required this.scoreCard,
    required this.heroCard,
    required this.reviewAll,
    required this.done,
    required this.gap,
  });

  final List<Widget> leading;
  final Widget scoreCard;
  final Widget heroCard;
  final Widget reviewAll;
  final Widget done;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kPortraitTabletMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _FitToHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final w in leading) w,
                    scoreCard,
                    SizedBox(height: gap),
                    heroCard,
                  ],
                ),
              ),
            ),
            SizedBox(height: gap),
            Row(
              children: [
                Expanded(child: done),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: reviewAll),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Landscape tablets: score and insight as equal-height columns, actions below.
class _LandscapeTabletSummaryLayout extends StatelessWidget {
  const _LandscapeTabletSummaryLayout({
    required this.leading,
    required this.scoreCard,
    required this.heroCard,
    required this.reviewAll,
    required this.done,
    required this.gap,
  });

  final List<Widget> leading;
  final Widget scoreCard;
  final Widget heroCard;
  final Widget reviewAll;
  final Widget done;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kLandscapeTabletMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (leading.isNotEmpty) ...[
              for (final w in leading) w,
              SizedBox(height: gap),
            ],
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: scoreCard),
                  SizedBox(width: gap + AppSpacing.sm),
                  Expanded(child: heroCard),
                ],
              ),
            ),
            SizedBox(height: gap),
            Row(
              children: [
                Expanded(child: done),
                const SizedBox(width: AppSpacing.md),
                Expanded(flex: 2, child: reviewAll),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shrinks [child] uniformly so it fits the available height without
/// scrolling. Below 78% text gets too small to read, so the child keeps that
/// scale and scrolls instead.
class _FitToHeight extends StatelessWidget {
  const _FitToHeight({required this.child});

  static const minScale = 0.78;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Align(
              alignment: Alignment.topCenter,
              child: _ScaleDownToHeight(
                availableHeight: constraints.maxHeight,
                minScale: minScale,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScaleDownToHeight extends SingleChildRenderObjectWidget {
  const _ScaleDownToHeight({
    required this.availableHeight,
    required this.minScale,
    required Widget super.child,
  });

  final double availableHeight;
  final double minScale;

  @override
  _RenderScaleDownToHeight createRenderObject(BuildContext context) =>
      _RenderScaleDownToHeight(
        availableHeight: availableHeight,
        minScale: minScale,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScaleDownToHeight renderObject,
  ) {
    renderObject
      ..availableHeight = availableHeight
      ..minScale = minScale;
  }
}

/// Lays the child out wider than the slot by `1 / scale` and paints it scaled
/// down, so the shrunk result still spans the full width.
class _RenderScaleDownToHeight extends RenderProxyBox {
  _RenderScaleDownToHeight({
    required double availableHeight,
    required double minScale,
  }) : _availableHeight = availableHeight,
       _minScale = minScale;

  double _availableHeight;
  set availableHeight(double value) {
    if (value == _availableHeight) return;
    _availableHeight = value;
    markNeedsLayout();
  }

  double _minScale;
  set minScale(double value) {
    if (value == _minScale) return;
    _minScale = value;
    markNeedsLayout();
  }

  double _scale = 1;

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  double _childHeightAt(double width) {
    child!.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    return child!.size.height;
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    if (child == null || !width.isFinite) {
      size = constraints.smallest;
      return;
    }
    var scale = 1.0;
    var height = _childHeightAt(width);
    // Text reflows at the wider layout width, so refine the scale a few times.
    for (var i = 0; i < 3 && height * scale > _availableHeight + 0.5; i++) {
      final next = (_availableHeight / height).clamp(_minScale, 1.0);
      if ((next - scale).abs() < 0.005) break;
      scale = next;
      height = _childHeightAt(width / scale);
    }
    _scale = scale;
    size = constraints.constrain(Size(width, height * scale));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final childSize = child?.getDryLayout(
      BoxConstraints.tightFor(width: constraints.maxWidth),
    );
    if (childSize == null) return constraints.smallest;
    return constraints.constrain(childSize);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_scale == 1) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: layer is TransformLayer ? layer! as TransformLayer : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child!.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }
}

final _insightCaseProvider = FutureProvider.autoDispose
    .family<SessionInsightCase, SessionResult>((ref, result) async {
      final prefs = await ref.watch(prefsServiceProvider.future);
      final base = classifySessionInsight(
        result: result,
        confidenceTrackingEnabled: prefs.confidenceTrackingEnabled,
      );
      if (base == SessionInsightCase.fLockedSettings ||
          base == SessionInsightCase.fLockedSkipped) {
        if (!prefs.confidenceTrackingEnabled) {
          return SessionInsightCase.fLockedSettings;
        }
        return SessionInsightCase.fLockedSkipped;
      }
      return base;
    });

final _sessionQuestionsProvider = FutureProvider.autoDispose
    .family<List<TestQuestion>, String>((ref, sessionId) async {
      final load = await ref.watch(loadSessionUseCaseProvider.future);
      final active = await load.execute(sessionId);
      return active.questions;
    });

/// Reusable Net marks + Attempt accuracy + question breakdown card.
class SessionScoreSummaryCard extends StatelessWidget {
  const SessionScoreSummaryCard({
    super.key,
    required this.correct,
    required this.wrong,
    required this.skipped,
    required this.total,
    this.netScore,
    this.trend,
    this.factor = 1.0,
    this.fillHeight = false,
  });

  final int correct;
  final int wrong;
  final int skipped;
  final int total;
  final double? netScore;
  final Widget? trend;
  final double factor;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metrics = _SummaryLayoutMetrics(factor);
    final positiveMarks = correct * 2.0;
    final negativeMarks = wrong * 0.66;
    final net = netScore ?? (positiveMarks - negativeMarks);
    final netColor = net >= 0 ? AppColors.coachTrendEmerald : AppColors.wrong;
    final attempted = correct + wrong;
    final accuracy = attempted == 0 ? 0.0 : (correct / attempted) * 100.0;
    final accLabel = attempted == 0 ? '—' : '${accuracy.round()}%';
    final accColor = attempted == 0
        ? scheme.onSurfaceVariant
        : accuracy >= 50
        ? AppColors.coachTrendEmerald
        : AppColors.wrong;

    final marksBreakdown = attempted == 0
        ? context.l10n.resultsAttemptToEarn
        : context.l10n.resultsMarksBreakdown(
            positiveMarks.toStringAsFixed(2),
            negativeMarks == 0
                ? context.l10n.resultsZeroLost
                : context.l10n.resultsMarksLost(
                    negativeMarks.toStringAsFixed(2),
                  ),
          );

    final card = _SummarySurfaceCard(
      scheme: scheme,
      isDark: isDark,
      child: Padding(
        padding: EdgeInsets.all(metrics.cardPadding),
        child: _maybeScroll(
          fillHeight: fillHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.resultsNetMarks,
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          net.toStringAsFixed(2),
                          style: AppTextStyles.h2().copyWith(
                            fontSize: metrics.scoreFontSize,
                            fontWeight: FontWeight.w900,
                            color: netColor,
                            height: 1.05,
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          marksBreakdown,
                          style: AppTextStyles.caption().copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _SemiCircularAccuracyGauge(
                    accuracy: accuracy,
                    correct: correct,
                    attempted: attempted,
                    accLabel: accLabel,
                    accColor: accColor,
                    scheme: scheme,
                    isDark: isDark,
                    metrics: metrics,
                  ),
                ],
              ),
              SizedBox(height: AppSpacing.md * metrics.factor),
              _SessionAttemptBar(
                correct: correct,
                wrong: wrong,
                skipped: skipped,
                total: total,
                scheme: scheme,
                isDark: isDark,
                metrics: metrics,
              ),
              if (trend != null) ...[
                SizedBox(height: AppSpacing.sm * metrics.factor),
                trend!,
              ],
            ],
          ),
        ),
      ),
    );
    if (!fillHeight) return card;
    return SizedBox.expand(child: card);
  }
}

class _CompactScoreRow extends StatelessWidget {
  const _CompactScoreRow({
    required this.result,
    required this.displaySubjectName,
    required this.scheme,
    required this.isDark,
    required this.historyAsync,
    required this.canScope,
    required this.metrics,
    this.fillHeight = false,
  });

  final SessionResult result;
  final String displaySubjectName;
  final ColorScheme scheme;
  final bool isDark;
  final AsyncValue<SessionCoachHistory> historyAsync;
  final bool canScope;
  final _SummaryLayoutMetrics metrics;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    Widget? trend;
    if (!metrics.compact && canScope) {
      trend = historyAsync.when(
        data: (h) {
          if (h.vsImmediatePrevious == null) return null;
          final d = h.vsImmediatePrevious!;
          final rounded = d.round();
          final sign = rounded > 0 ? '+' : '';
          return Text(
            context.l10n.resultsAccuracyVsLast(sign, rounded),
            style: AppTextStyles.caption().copyWith(
              color: scheme.onSurfaceVariant,
            ),
          );
        },
        loading: () => null,
        error: (_, _) => null,
      );
    }

    return SessionScoreSummaryCard(
      correct: result.correct,
      wrong: result.wrong,
      skipped: result.unattempted,
      total: result.questionCount,
      netScore: result.netScore,
      trend: trend,
      factor: metrics.factor,
      fillHeight: fillHeight,
    );
  }
}

class _SessionAttemptBar extends StatelessWidget {
  const _SessionAttemptBar({
    required this.correct,
    required this.wrong,
    required this.skipped,
    required this.total,
    required this.scheme,
    required this.isDark,
    required this.metrics,
  });

  final int correct;
  final int wrong;
  final int skipped;
  final int total;
  final ColorScheme scheme;
  final bool isDark;
  final _SummaryLayoutMetrics metrics;

  @override
  Widget build(BuildContext context) {
    if (total <= 0) return const SizedBox.shrink();

    final attempted = correct + wrong;
    final trackColor = isDark
        ? AppColors.gray600.withValues(alpha: 0.35)
        : AppColors.gray200;

    Widget segment({required int flex, required Color color}) {
      if (flex <= 0) return const SizedBox.shrink();
      return Expanded(
        flex: flex,
        child: Container(height: 8, color: color),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              context.l10n.resultsAllQuestions(total),
              style: AppTextStyles.caption().copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            Text(
              attempted == 0
                  ? context.l10n.resultsNoneAttempted
                  : context.l10n.resultsAttemptedSkipped(attempted, skipped),
              style: AppTextStyles.caption().copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Row(
            children: [
              segment(flex: correct, color: AppColors.correct),
              segment(flex: wrong, color: AppColors.wrong),
              segment(flex: skipped, color: trackColor),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          children: [
            _AttemptLegendItem(
              color: AppColors.correct,
              label: context.l10n.resultsCountCorrect(correct),
            ),
            _AttemptLegendItem(
              color: AppColors.wrong,
              label: context.l10n.resultsCountWrong(wrong),
            ),
            _AttemptLegendItem(
              color: trackColor,
              label: context.l10n.resultsCountSkipped(skipped),
            ),
          ],
        ),
      ],
    );
  }
}

class _AttemptLegendItem extends StatelessWidget {
  const _AttemptLegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppTextStyles.caption()),
      ],
    );
  }
}

class _SemiCircularAccuracyGauge extends StatelessWidget {
  const _SemiCircularAccuracyGauge({
    required this.accuracy,
    required this.correct,
    required this.attempted,
    required this.accLabel,
    required this.accColor,
    required this.scheme,
    required this.isDark,
    required this.metrics,
  });

  final double accuracy;
  final int correct;
  final int attempted;
  final String accLabel;
  final Color accColor;
  final ColorScheme scheme;
  final bool isDark;
  final _SummaryLayoutMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final trackColor = isDark
        ? AppColors.gray600.withValues(alpha: 0.35)
        : AppColors.gray200;
    final progress = attempted == 0 ? 0.0 : (accuracy / 100).clamp(0.0, 1.0);
    final attemptedLabel = attempted == 0
        ? context.l10n.resultsNoAttemptsYet
        : context.l10n.resultsCorrectOfAttempted(correct, attempted);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          context.l10n.resultsAttemptAccuracy,
          style: AppTextStyles.caption().copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontSize: (11 * metrics.factor).clamp(10.0, 11.0),
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          width: metrics.gaugeWidth,
          height: metrics.gaugeHeight,
          child: CustomPaint(
            painter: _SemiArcPainter(
              progress: progress,
              progressColor: accColor,
              trackColor: trackColor,
              strokeWidth: metrics.gaugeStroke,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  accLabel,
                  style: AppTextStyles.labelSm().copyWith(
                    fontWeight: FontWeight.w800,
                    color: accColor,
                  ),
                ),
              ),
            ),
          ),
        ),
        Text(
          attemptedLabel,
          style: AppTextStyles.caption().copyWith(
            color: scheme.onSurfaceVariant,
            fontSize: (10 * metrics.factor).clamp(9.0, 10.0),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _SemiArcPainter extends CustomPainter {
  _SemiArcPainter({
    required this.progress,
    required this.progressColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color progressColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    const startAngle = math.pi;
    const sweepAngle = math.pi;
    final diameter = size.width - strokeWidth;
    final arcRect = Rect.fromLTWH(
      strokeWidth / 2,
      size.height - diameter / 2,
      diameter,
      diameter,
    );

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final progressPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(arcRect, startAngle, sweepAngle, false, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        arcRect,
        startAngle,
        sweepAngle * progress,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SemiArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.progressColor != progressColor ||
      oldDelegate.trackColor != trackColor;
}

Widget _maybeScroll({required bool fillHeight, required Widget child}) {
  if (!fillHeight) return child;
  return SingleChildScrollView(
    physics: const ClampingScrollPhysics(),
    child: child,
  );
}

class _SummarySurfaceCard extends StatelessWidget {
  const _SummarySurfaceCard({
    required this.scheme,
    required this.isDark,
    required this.child,
  });

  final ColorScheme scheme;
  final bool isDark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: child,
    );
  }
}

Future<void> _confirmBackToHome(
  BuildContext context,
  WidgetRef ref, {
  required String sessionId,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(context.l10n.resultsAreYouSure, style: AppTextStyles.h3()),
      content: Text(
        context.l10n.resultsReturnHome,
        style: AppTextStyles.bodyMd(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(context.l10n.commonCancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(context.l10n.resultsGoToHome),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  clearDemoDiagnosticEphemeral(sessionId);
  ScreenFlow.logAction(
    ref,
    screenName: ScreenFlow.sessionResults,
    actionId: 'back_to_home_cta',
    actionKind: 'back',
  );
  if (!context.mounted) return;
  context.go('/');
}

class _BackToHomeButton extends ConsumerWidget {
  const _BackToHomeButton({
    required this.sessionId,
    required this.scheme,
    required this.metrics,
    this.analyticsFeatureKey,
  });

  final String sessionId;
  final ColorScheme scheme;
  final _SummaryLayoutMetrics metrics;
  final String? analyticsFeatureKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final returnToCaller =
        isInsightImproveFeature(analyticsFeatureKey) && context.canPop();
    return SizedBox(
      height: metrics.buttonHeight,
      width: double.infinity,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
        onPressed: () {
          HapticFeedback.lightImpact();
          logGlobalAnalytics(
            const UspSessionCoachCtaTappedEvent(action: 'back_to_home'),
          );
          if (returnToCaller) {
            ScreenFlow.logAction(
              ref,
              screenName: ScreenFlow.sessionResults,
              actionId: 'back_to_caller_cta',
              actionKind: 'back',
            );
            clearDemoDiagnosticEphemeral(sessionId);
            context.pop();
            return;
          }
          unawaited(_confirmBackToHome(context, ref, sessionId: sessionId));
        },
        child: Text(
          returnToCaller
              ? context.l10n.commonDone
              : context.l10n.resultsBackToHome,
          style: AppTextStyles.label().copyWith(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
            fontSize: (14 * metrics.factor).clamp(12.0, 14.0),
          ),
        ),
      ),
    );
  }
}

class _ReviewAllButton extends StatelessWidget {
  const _ReviewAllButton({
    required this.sessionId,
    required this.questionCount,
    required this.metrics,
    this.highlightKey,
    this.analyticsFeatureKey,
  });

  final String sessionId;
  final int questionCount;
  final _SummaryLayoutMetrics metrics;
  final GlobalKey? highlightKey;
  final String? analyticsFeatureKey;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: highlightKey,
      height: metrics.buttonHeight,
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.summaryCtaBlue,
          foregroundColor: AppColors.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
        onPressed: () {
          HapticFeedback.lightImpact();
          logGlobalAnalytics(
            const UspSessionCoachCtaTappedEvent(action: 'review_all'),
          );
          _openSessionHistoryReview(
            context,
            sessionId,
            analyticsFeatureKey: analyticsFeatureKey,
          );
        },
        icon: Icon(Icons.menu_book_outlined, size: 20 * metrics.factor),
        label: Text(
          context.l10n.resultsReviewAll(questionCount),
          style: AppTextStyles.label().copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.onPrimary,
            fontSize: (14 * metrics.factor).clamp(12.0, 14.0),
          ),
        ),
      ),
    );
  }
}
