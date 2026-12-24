import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/daily_ca_schedule.dart';
import '../../../l10n/l10n.dart';

/// Snaps the strip to the nearest date item when a drag or flick settles.
/// A tap animates on its own via [ScrollController.animateTo].
class _DateSnapPhysics extends ScrollPhysics {
  const _DateSnapPhysics({
    required this.itemExtent,
    super.parent,
  });

  final double itemExtent;

  @override
  _DateSnapPhysics applyTo(ScrollPhysics? ancestor) {
    return _DateSnapPhysics(
      itemExtent: itemExtent,
      parent: buildParent(ancestor),
    );
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (itemExtent <= 0) {
      return super.createBallisticSimulation(position, velocity);
    }
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }

    final tolerance = toleranceFor(position);
    final maxIndex = position.maxScrollExtent <= 0
        ? 0
        : (position.maxScrollExtent / itemExtent).round();

    double projectedPixels = position.pixels;
    if (velocity.abs() >= tolerance.velocity) {
      final simulation = super.createBallisticSimulation(position, velocity);
      if (simulation != null) {
        projectedPixels = simulation.x(double.infinity);
      }
    }

    final page = position.pixels / itemExtent;
    int target = (projectedPixels / itemExtent).round().clamp(0, maxIndex);
    if (target == page.round() && velocity.abs() >= tolerance.velocity) {
      target = (velocity > 0 ? page.floor() + 1 : page.ceil() - 1).clamp(
        0,
        maxIndex,
      );
    }

    final targetPixels = target * itemExtent;
    if ((targetPixels - position.pixels).abs() < tolerance.distance) {
      return null;
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      targetPixels,
      velocity,
      tolerance: tolerance,
    );
  }
}

/// Horizontal quiz-morning strip. Seven dates are visible. A highlight stays
/// in the center while the dates slide under it, one date per gesture.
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

  /// News dates (`YYYY-MM-DD`) with a completed session on this device.
  final Set<String> attemptedContentDates;

  final ValueChanged<DateTime> onSelected;

  /// Quiz morning that should read TODAY. Sundays are never in [days].
  final DateTime? today;

  @override
  State<DailyCaDateStrip> createState() => DailyCaDateStripState();
}

class DailyCaDateStripState extends State<DailyCaDateStrip> {
  final ScrollController _scroll = ScrollController();
  int _index = 0;
  int? _committed;
  double _itemWidth = 0;
  bool _positioned = false;

  @override
  void initState() {
    super.initState();
    _index = widget.days.isEmpty ? 0 : widget.days.length - 1;
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(DailyCaDateStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.days.isEmpty) return;
    final rangeChanged =
        oldWidget.days.length != widget.days.length ||
        (oldWidget.days.isNotEmpty && oldWidget.days.last != widget.days.last);
    if (!rangeChanged || _itemWidth <= 0) return;
    _index = widget.days.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_offsetFor(_index));
      _commit(_index);
    });
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  double _offsetFor(int index) => index * _itemWidth;

  void _onScroll() {
    if (!_scroll.hasClients || _itemWidth <= 0 || widget.days.isEmpty) return;
    final next = (_scroll.offset / _itemWidth).round().clamp(
      0,
      widget.days.length - 1,
    );
    if (next == _index) return;
    setState(() => _index = next);
  }

  void _commit(int index) {
    if (!mounted || widget.days.isEmpty) return;
    final safe = index.clamp(0, widget.days.length - 1);
    if (_committed == safe) return;
    _committed = safe;
    widget.onSelected(widget.days[safe]);
  }

  void _settleOnScrollEnd() {
    if (!_scroll.hasClients || _itemWidth <= 0 || widget.days.isEmpty) return;
    final index = (_scroll.offset / _itemWidth).round().clamp(
      0,
      widget.days.length - 1,
    );
    if (index != _index) setState(() => _index = index);
    _commit(index);
  }

  void jumpToLatest() {
    if (widget.days.isEmpty || _itemWidth <= 0 || !_scroll.hasClients) return;
    final last = widget.days.length - 1;
    _scroll.animateTo(
      _offsetFor(last),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _centerOn(int index) {
    if (_itemWidth <= 0 || !_scroll.hasClients || widget.days.isEmpty) return;
    final safe = index.clamp(0, widget.days.length - 1);
    _scroll.animateTo(
      _offsetFor(safe),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) return false;
    if (notification is ScrollEndNotification) {
      _settleOnScrollEnd();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.days.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final monthLabel = DateFormat(
      'MMMM yyyy',
    ).format(widget.days[_index.clamp(0, widget.days.length - 1)]);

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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / 7;
              if (itemWidth != _itemWidth) {
                _itemWidth = itemWidth;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_scroll.hasClients) return;
                  final target = _offsetFor(_index);
                  if ((_scroll.offset - target).abs() > 1) {
                    _scroll.jumpTo(target);
                  }
                  if (!_positioned) setState(() => _positioned = true);
                  _commit(_index);
                });
              }
              return NotificationListener<ScrollNotification>(
                onNotification: _onNotification,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: const {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                      PointerDeviceKind.stylus,
                    },
                  ),
                  child: Opacity(
                    opacity: _positioned ? 1 : 0,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const IgnorePointer(
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                        ListView.builder(
                          controller: _scroll,
                          scrollDirection: Axis.horizontal,
                          physics: _DateSnapPhysics(itemExtent: itemWidth),
                          padding: EdgeInsets.symmetric(
                            horizontal: itemWidth * 3,
                          ),
                          itemExtent: itemWidth,
                          itemCount: widget.days.length,
                          itemBuilder: (context, index) {
                            final day = widget.days[index];
                            final content =
                                DailyCaSchedule.calendarTapContentDate(day);
                            final attempted =
                                content != null &&
                                widget.attemptedContentDates.contains(
                                  DailyCaSchedule.formatIsoDate(content),
                                );
                            final isToday =
                                widget.today != null &&
                                DailyCaSchedule.dateOnly(day) ==
                                    DailyCaSchedule.dateOnly(widget.today!);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _centerOn(index),
                              child: _DayChip(
                                day: day,
                                inCenter: index == _index,
                                attempted: attempted,
                                isToday: isToday,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.inCenter,
    required this.attempted,
    required this.isToday,
  });

  final DateTime day;
  final bool inCenter;
  final bool attempted;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final weekday = DateFormat('EEE').format(day);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          weekday,
          style: AppTextStyles.caption().copyWith(
            color: inCenter ? AppColors.primary : scheme.onSurfaceVariant,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Text(
              '${day.day}',
              style: AppTextStyles.h3().copyWith(
                fontWeight: FontWeight.w800,
                color: inCenter ? AppColors.onPrimary : scheme.onSurface,
              ),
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
