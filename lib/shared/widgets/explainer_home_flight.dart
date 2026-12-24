import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../utils/youtube_thumb_cache.dart';

enum ExplainerFlightPhase { idle, flying, landed }

/// Hero-style flight of the explainer video from the first-run sheet into the
/// Home video card's thumbnail.
///
/// A real [Hero] can't be used: the sheet is a popup route on the root
/// navigator while the card lives inside a nested shell navigator.
abstract final class ExplainerHomeFlight {
  /// Attached to the Home explainer card's thumbnail (the landing spot).
  static final targetKey = GlobalKey(debugLabel: 'explainerHomeThumb');

  /// The Home card hides its thumbnail while [ExplainerFlightPhase.flying] and
  /// pulses on [ExplainerFlightPhase.landed].
  static final phase = ValueNotifier<ExplainerFlightPhase>(
    ExplainerFlightPhase.idle,
  );

  static const targetRadius = AppRadius.md;

  static bool get hasTarget => _rectOf(targetKey.currentContext) != null;

  /// Scrolls Home (behind the sheet) so the landing card is on screen.
  static Future<void> revealTarget() async {
    final ctx = targetKey.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(
      ctx,
      alignment: 0.35,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// Inserts the flight synchronously (so the caller can pop its route right
  /// after) and completes once the poster has landed on the Home card.
  static Future<void> fly({
    required BuildContext context,
    required GlobalKey sourceKey,
    required double sourceRadius,
    required String? imageUrl,
  }) {
    final from = _rectOf(sourceKey.currentContext);
    final to = _rectOf(targetKey.currentContext);
    if (from == null || to == null) return Future.value();

    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final origin = overlayBox?.localToGlobal(Offset.zero) ?? Offset.zero;

    final done = Completer<void>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        from: from.shift(-origin),
        to: to.shift(-origin),
        fromRadius: sourceRadius,
        imageUrl: imageUrl,
        onLanded: () {
          entry.remove();
          phase.value = ExplainerFlightPhase.landed;
          done.complete();
        },
      ),
    );
    phase.value = ExplainerFlightPhase.flying;
    overlay.insert(entry);
    return done.future;
  }

  /// Reverse hero flight: lifts the poster from the Home card's thumbnail and
  /// arcs it into the bottom sheet's video container.
  static Future<void> flyFromTarget({
    required BuildContext context,
    required GlobalKey destinationKey,
    required double destinationRadius,
    required String? imageUrl,
  }) {
    final from = _rectOf(targetKey.currentContext);
    final to = _rectOf(destinationKey.currentContext);
    if (from == null || to == null) return Future.value();

    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final origin = overlayBox?.localToGlobal(Offset.zero) ?? Offset.zero;

    final done = Completer<void>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        from: from.shift(-origin),
        to: to.shift(-origin),
        fromRadius: targetRadius,
        toRadius: destinationRadius,
        imageUrl: imageUrl,
        onLanded: () {
          entry.remove();
          phase.value = ExplainerFlightPhase.idle;
          done.complete();
        },
      ),
    );
    phase.value = ExplainerFlightPhase.flying;
    overlay.insert(entry);
    return done.future;
  }

  static Rect? _rectOf(BuildContext? ctx) {
    final box = ctx?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

class _Flight extends StatefulWidget {
  const _Flight({
    required this.from,
    required this.to,
    required this.fromRadius,
    this.toRadius = ExplainerHomeFlight.targetRadius,
    required this.imageUrl,
    required this.onLanded,
  });

  final Rect from;
  final Rect to;
  final double fromRadius;
  final double toRadius;
  final String? imageUrl;
  final VoidCallback onLanded;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeInOutCubicEmphasized,
  );
  late final RectTween _rect = MaterialRectArcTween(
    begin: widget.from,
    end: widget.to,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_c.forward().whenComplete(widget.onLanded));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final t = _t.value;
          final rect = _rect.lerp(t)!;
          final radius = ui.lerpDouble(
            widget.fromRadius,
            widget.toRadius,
            t,
          )!;
          // Lift off, then settle onto the card.
          final lift = (t < 0.5 ? t : 1 - t) * 2;
          return Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: 0.18 + 0.22 * lift,
                        ),
                        blurRadius: 12 + 28 * lift,
                        offset: Offset(0, 6 + 14 * lift),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: _FlightFace(imageUrl: widget.imageUrl, t: t),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FlightFace extends StatelessWidget {
  const _FlightFace({required this.imageUrl, required this.t});

  final String? imageUrl;
  final double t;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (imageUrl != null)
          CachedNetworkImage(
            cacheManager: youtubeThumbCacheManager,
            imageUrl: imageUrl!,
            fit: BoxFit.cover,
            fadeInDuration: Duration.zero,
            errorWidget: (_, _, _) => const _FlightFallback(),
          )
        else
          const _FlightFallback(),
        ColoredBox(color: AppColors.gray900.withValues(alpha: 0.15 + 0.2 * t)),
        Center(
          child: Opacity(
            opacity: Curves.easeIn.transform(t),
            child: const Icon(
              Icons.play_circle_fill_rounded,
              color: Colors.white,
              size: 40,
            ),
          ),
        ),
      ],
    );
  }
}

class _FlightFallback extends StatelessWidget {
  const _FlightFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
      ),
    );
  }
}
