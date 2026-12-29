import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../providers/home_pyq_hero_provider.dart';
import '../providers/today_hub_provider.dart';
import 'daily_ca_home_card.dart';
import 'pyq_home_hero_card.dart';

/// Top of Home: swipe between today's Current Affairs card and solved 2025 PYQs.
///
/// The next card peeks. There is no auto-scroll. Height follows the cards.
/// Opening the PYQ explanations hides that card. A finished CA live card
/// becomes the quieter score card. When both are done, only the current CA
/// card remains.
class HomeHeroPager extends HookConsumerWidget {
  const HomeHeroPager({
    super.key,
    this.showStreak = true,
    this.minCardHeight,
    this.onNaturalCardHeight,
  });

  /// False when the streak is shown elsewhere (tablet landscape header).
  final bool showStreak;

  /// When set, the visible hero card grows to at least this height.
  final double? minCardHeight;

  /// Natural height of the taller hero card, before any min-height stretch.
  final ValueChanged<double>? onNaturalCardHeight;

  static const _peekFraction = 0.9;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hub = ref.watch(todayHubProvider);
    final pyqDone = ref.watch(homePyqHeroDoneProvider).asData?.value ?? false;
    final caDone = hub.paperLive && hub.paperCompleted;
    final bothDone = pyqDone && caDone;

    final cards = <Widget>[];
    if (hub.caEnabled) {
      cards.add(
        DailyCaHomeCard(showStreak: showStreak, quietDone: caDone && !bothDone),
      );
    }
    if (!pyqDone) {
      cards.add(const PyqHomeHeroCard());
    }
    if (cards.isEmpty) return const SizedBox.shrink();

    if (cards.length == 1) {
      return _SingleHeroCard(
        minCardHeight: minCardHeight,
        onNaturalCardHeight: onNaturalCardHeight,
        child: cards.first,
      );
    }

    return _HeroPager(
      minCardHeight: minCardHeight,
      onNaturalCardHeight: onNaturalCardHeight,
      cards: cards,
    );
  }
}

class _SingleHeroCard extends HookWidget {
  const _SingleHeroCard({
    required this.child,
    this.minCardHeight,
    this.onNaturalCardHeight,
  });

  final Widget child;
  final double? minCardHeight;
  final ValueChanged<double>? onNaturalCardHeight;

  @override
  Widget build(BuildContext context) {
    final naturalHeight = useState<double?>(null);
    final measured = naturalHeight.value;
    final displayHeight = measured == null
        ? minCardHeight
        : (minCardHeight == null
              ? measured
              : math.max(measured, minCardHeight!));
    final stretch =
        measured != null &&
        displayHeight != null &&
        displayHeight > measured + 0.5;

    useEffect(() {
      if (measured == null) return null;
      var cancelled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!cancelled) onNaturalCardHeight?.call(measured);
      });
      return () => cancelled = true;
    }, [measured]);

    final body = _MeasureSize(
      onChange: (size) {
        if (!stretch && size.height > 0 && naturalHeight.value != size.height) {
          naturalHeight.value = size.height;
        }
      },
      child: child,
    );

    if (displayHeight == null) return body;
    return SizedBox(
      height: displayHeight,
      child: stretch ? SizedBox.expand(child: body) : body,
    );
  }
}

class _HeroPager extends HookWidget {
  const _HeroPager({
    required this.cards,
    this.minCardHeight,
    this.onNaturalCardHeight,
  });

  final List<Widget> cards;
  final double? minCardHeight;
  final ValueChanged<double>? onNaturalCardHeight;

  static const _peekFraction = HomeHeroPager._peekFraction;

  @override
  Widget build(BuildContext context) {
    final controller = usePageController(viewportFraction: _peekFraction);
    final page = useState(0);
    final heights = useState<List<double?>>(
      List<double?>.filled(cards.length, null),
    );
    final scheme = Theme.of(context).colorScheme;

    useEffect(() {
      heights.value = List<double?>.filled(cards.length, null);
      page.value = 0;
      return null;
    }, [cards.length]);

    final measured = heights.value;
    final ready =
        measured.length == cards.length && measured.every((h) => h != null);
    final naturalHeight = ready
        ? measured.cast<double>().reduce(math.max)
        : 240.0;
    final pagerHeight = minCardHeight == null
        ? naturalHeight
        : math.max(naturalHeight, minCardHeight!);
    final stretchCards = ready;

    useEffect(() {
      if (!ready) return null;
      var cancelled = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!cancelled) onNaturalCardHeight?.call(naturalHeight);
      });
      return () => cancelled = true;
    }, [ready, naturalHeight]);

    Widget pageCard({required int index, required Widget child}) {
      final measuredChild = _MeasureSize(
        onChange: (size) {
          if (stretchCards || size.height <= 0) return;
          final next = [...heights.value];
          if (index >= next.length || next[index] == size.height) return;
          next[index] = size.height;
          heights.value = next;
        },
        child: child,
      );
      return Padding(
        padding: const EdgeInsets.only(right: AppSpacing.sm),
        child: stretchCards
            ? SizedBox.expand(child: measuredChild)
            : OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: double.infinity,
                child: measuredChild,
              ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: pagerHeight,
          child: PageView(
            controller: controller,
            padEnds: false,
            allowImplicitScrolling: true,
            onPageChanged: (index) => page.value = index,
            children: [
              for (var i = 0; i < cards.length; i++)
                pageCard(index: i, child: cards[i]),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i != 0) const SizedBox(width: AppSpacing.xs),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: page.value == i ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: page.value == i
                      ? AppColors.primary
                      : scheme.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _MeasureSize extends StatefulWidget {
  const _MeasureSize({required this.onChange, required this.child});

  final ValueChanged<Size> onChange;
  final Widget child;

  @override
  State<_MeasureSize> createState() => _MeasureSizeState();
}

class _MeasureSizeState extends State<_MeasureSize> {
  Size? _oldSize;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = context.size;
      if (size == null || size == _oldSize) return;
      _oldSize = size;
      widget.onChange(size);
    });
    return widget.child;
  }
}
