import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/daily_ca_schedule.dart';
import '../../../l10n/l10n.dart';

/// Drag start index, and a date the finger tapped so a snap cannot pull
/// the previous selection back.
class _DragOrigin {
  int? index;
  int? tapTarget;
}

/// Snaps the strip by one date. A flick or a drag lands on the next date,
/// never several dates past where the finger started. A tap animates on its
/// own and is not limited by this.
class _OneStepSnapPhysics extends ScrollPhysics {
  const _OneStepSnapPhysics({
    required this.itemExtent,
    required this.origin,
    super.parent,
  });

  final double itemExtent;
  final _DragOrigin origin;

  @override
  _OneStepSnapPhysics applyTo(ScrollPhysics? ancestor) {
    return _OneStepSnapPhysics(
      itemExtent: itemExtent,
      origin: origin,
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
    final page = position.pixels / itemExtent;
    final maxIndex = position.maxScrollExtent <= 0
        ? 0
        : (position.maxScrollExtent / itemExtent).round();
    final tapped = origin.tapTarget;
    if (tapped != null) {
      final targetPixels = tapped.clamp(0, maxIndex).toDouble() * itemExtent;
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
    final start = (origin.index ?? page.round()).toDouble();
    final int raw;
    if (velocity > tolerance.velocity) {
      raw = start.floor() + 1;
    } else if (velocity < -tolerance.velocity) {
      raw = start.ceil() - 1;
    } else {
      raw = page.round();
    }
    final low = (start - 1).floor().clamp(0, maxIndex);
    final high = (start + 1).ceil().clamp(0, maxIndex);
    final target = raw.clamp(low, high);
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
  final _DragOrigin _origin = _DragOrigin();
  int _index = 0;
  int? _committed;
  double _itemWidth = 0;
  bool _positioned = false;
  double? _dragStartPixels;
  int? _pointerIndex;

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

  void _settleIfAligned() {
    if (!_scroll.hasClients || _itemWidth <= 0 || widget.days.isEmpty) return;
    final page = _scroll.offset / _itemWidth;
    if ((page - page.round()).abs() > 0.02) return;
    final index = page.round().clamp(0, widget.days.length - 1);
    if (_origin.tapTarget == index) _origin.tapTarget = null;
    if (index != _index) setState(() => _index = index);
    _commit(index);
  }

  void jumpToLatest() {
    if (widget.days.isEmpty || _itemWidth <= 0 || !_scroll.hasClients) return;
    final last = widget.days.length - 1;
    _origin.tapTarget = last;
    _origin.index = last;
    _scroll.animateTo(
      _offsetFor(last),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _centerOn(int index) {
    if (_itemWidth <= 0 || !_scroll.hasClients || widget.days.isEmpty) return;
    final safe = index.clamp(0, widget.days.length - 1);
    _origin.tapTarget = safe;
    _origin.index = safe;
    _scroll.animateTo(
      _offsetFor(safe),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  int? _indexAt(Offset local) {
    if (_itemWidth <= 0 || !_scroll.hasClients || widget.days.isEmpty) {
      return null;
    }
    final contentX = _scroll.offset + local.dx;
    final index = ((contentX - _itemWidth * 3) / _itemWidth).floor();
    if (index < 0 || index >= widget.days.length) return null;
    return index;
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _origin.index = _index;
      _dragStartPixels = notification.metrics.pixels;
    }
    if (notification is ScrollEndNotification) {
      _settleIfAligned();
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
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    _pointerIndex = _indexAt(event.localPosition);
                    _origin.tapTarget = null;
                  },
                  onPointerUp: (event) {
                    final index = _pointerIndex;
                    _pointerIndex = null;
                    final start = _dragStartPixels;
                    _dragStartPixels = null;
                    if (index == null || _itemWidth <= 0) return;
                    final moved = start != null && _scroll.hasClients
                        ? (_scroll.offset - start).abs()
                        : 0.0;
                    if (moved > _itemWidth * 0.35) return;
                    _centerOn(index);
                  },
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
                          physics: _OneStepSnapPhysics(
                            itemExtent: itemWidth,
                            origin: _origin,
                          ),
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
                            return _DayChip(
                              day: day,
                              inCenter: index == _index,
                              attempted: attempted,
                              isToday: isToday,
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
