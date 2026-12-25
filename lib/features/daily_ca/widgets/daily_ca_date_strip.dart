import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/daily_ca_schedule.dart';
import '../../../l10n/l10n.dart';

/// Horizontal quiz-morning strip. Days keep a fixed chip size and fill the
/// row, so the latest morning sits at the trailing edge instead of leaving
/// an empty half-strip.
class DailyCaDateStrip extends StatefulWidget {
  const DailyCaDateStrip({
    super.key,
    required this.days,
    required this.attemptedContentDates,
    required this.onSelected,
    this.today,
  });

  /// Quiz mornings, oldest first. Sundays are already omitted.
  final List<DateTime> days;

  /// Paper ids with a completed session on this device.
  final Set<String> attemptedContentDates;

  final ValueChanged<DateTime> onSelected;

  /// Quiz morning that should read TODAY. Sundays are never in [days].
  final DateTime? today;

  @override
  State<DailyCaDateStrip> createState() => DailyCaDateStripState();
}

class DailyCaDateStripState extends State<DailyCaDateStrip> {
  static const _chipWidth = 56.0;

  final ScrollController _scroll = ScrollController();
  int _index = 0;
  bool _positioned = false;

  @override
  void initState() {
    super.initState();
    _index = widget.days.isEmpty ? 0 : widget.days.length - 1;
  }

  @override
  void didUpdateWidget(DailyCaDateStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.days.isEmpty) return;
    final rangeChanged =
        oldWidget.days.length != widget.days.length ||
        (oldWidget.days.isNotEmpty && oldWidget.days.last != widget.days.last);
    if (!rangeChanged) return;
    _index = widget.days.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      jumpToLatest();
      widget.onSelected(widget.days[_index]);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void jumpToLatest() {
    if (widget.days.isEmpty) return;
    _select(widget.days.length - 1, animate: true);
    _scrollTo(_index, animate: true);
  }

  void _select(int index, {bool animate = false}) {
    if (widget.days.isEmpty) return;
    final safe = index.clamp(0, widget.days.length - 1);
    if (_index != safe) setState(() => _index = safe);
    widget.onSelected(widget.days[safe]);
    _scrollTo(safe, animate: animate);
  }

  void _scrollTo(int index, {required bool animate}) {
    if (!_scroll.hasClients) return;
    final viewport = _scroll.position.viewportDimension;
    final target = (index * _chipWidth) - (viewport - _chipWidth) / 2;
    final offset = target.clamp(0.0, _scroll.position.maxScrollExtent);
    if (animate) {
      _scroll.animateTo(
        offset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scroll.jumpTo(offset);
    }
  }

  void _ensureLatestVisible() {
    if (_positioned || !_scroll.hasClients || widget.days.isEmpty) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
    setState(() => _positioned = true);
    widget.onSelected(widget.days[_index]);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.days.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.days[_index.clamp(0, widget.days.length - 1)];
    final monthLabel = DateFormat('MMMM yyyy', 'en').format(selected);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ensureLatestVisible();
    });

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            monthLabel,
            style: AppTextStyles.label().copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 92,
          child: Opacity(
            opacity: _positioned ? 1 : 0,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: ListView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemExtent: _chipWidth,
                itemCount: widget.days.length,
                itemBuilder: (context, index) {
                  final day = widget.days[index];
                  final paperId = DailyCaSchedule.paperIdForQuizMorning(day);
                  final attempted =
                      paperId != null &&
                      widget.attemptedContentDates.contains(paperId);
                  final isToday =
                      widget.today != null &&
                      DailyCaSchedule.dateOnly(day) ==
                          DailyCaSchedule.dateOnly(widget.today!);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _select(index, animate: true),
                    child: _DayChip(
                      day: day,
                      selected: index == _index,
                      attempted: attempted,
                      isToday: isToday,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.selected,
    required this.attempted,
    required this.isToday,
  });

  final DateTime day;
  final bool selected;
  final bool attempted;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final weekday = DateFormat('EEE', 'en').format(day);
    final idleFill = isDark
        ? AppColors.surfaceSecondaryDark
        : AppColors.surfacePrimaryLight;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          weekday,
          style: AppTextStyles.caption().copyWith(
            color: selected ? AppColors.primary : scheme.onSurfaceVariant,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : idleFill,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(
            '${day.day}',
            style: AppTextStyles.h3().copyWith(
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.onPrimary : scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 14,
          child: isToday
              ? Text(
                  context.l10n.dcaEyebrowToday,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption().copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: AppColors.primary,
                  ),
                )
              : Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: attempted ? AppColors.primary : AppColors.transparent,
                ),
        ),
      ],
    );
  }
}
