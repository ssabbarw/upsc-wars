import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

/// Scrolls a horizontal row so the item for [selected] sits centred, without
/// moving any vertical scroll view around it.
///
/// Attach the returned controller to the row and give each item
/// `keyFor(id)`. The first reveal jumps so the screen opens on the selection;
/// later ones animate. Every item must be built (a plain `Row`, not a lazy
/// list) or off-screen keys have no context to reveal.
({ScrollController controller, GlobalKey Function(String id) keyFor})
useRevealSelectedInRow(String selected) {
  final controller = useScrollController();
  final keys = useMemoized(() => <String, GlobalKey>{});
  final revealedOnce = useRef(false);

  useEffect(() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ro = keys[selected]?.currentContext?.findRenderObject();
      if (ro == null || !controller.hasClients) return;
      final viewport = RenderAbstractViewport.maybeOf(ro);
      if (viewport == null) return;
      final position = controller.position;
      final target = viewport
          .getOffsetToReveal(ro, 0.5)
          .offset
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      if (revealedOnce.value) {
        controller.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      } else {
        revealedOnce.value = true;
        controller.jumpTo(target);
      }
    });
    return null;
  }, [selected]);

  return (
    controller: controller,
    keyFor: (id) => keys.putIfAbsent(id, GlobalKey.new),
  );
}
