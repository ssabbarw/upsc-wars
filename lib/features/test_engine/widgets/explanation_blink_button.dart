import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/prefs_provider.dart';

/// Text button that draws attention with a staged blink until the user taps it
/// once and sees the explanation. After that, later appearances stay still.
class ExplanationBlinkButton extends HookConsumerWidget {
  const ExplanationBlinkButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  static const _blinkDuration = Duration(milliseconds: 420);
  static const _pause = Duration(seconds: 2);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final prefs = ref.watch(prefsServiceProvider).value;
    final shouldBlink = prefs != null && !prefs.explanationBlinkLearned;
    final blinkController = useAnimationController(
      duration: _blinkDuration,
      initialValue: 1,
    );
    final blinkOpacity = useMemoized(
      () => Tween<double>(begin: 0.2, end: 1.0).animate(
        CurvedAnimation(parent: blinkController, curve: Curves.easeInOut),
      ),
      [blinkController],
    );

    useEffect(() {
      if (!shouldBlink) {
        blinkController.stop();
        blinkController.value = 1;
        return null;
      }
      var cancelled = false;

      Future<void> blinkTimes(int count) async {
        for (var i = 0; i < count; i++) {
          if (cancelled) return;
          try {
            await blinkController.reverse();
            if (cancelled) return;
            await blinkController.forward();
          } on TickerCanceled {
            return;
          }
        }
      }

      unawaited(() async {
        await blinkTimes(3);
        if (cancelled) return;
        await Future<void>.delayed(_pause);
        if (cancelled) return;
        await blinkTimes(2);
        if (cancelled) return;
        await Future<void>.delayed(_pause);
        if (cancelled) return;
        unawaited(blinkController.repeat(reverse: true));
      }());

      return () {
        cancelled = true;
        blinkController.stop();
      };
    }, [shouldBlink, blinkController]);

    void handlePressed() {
      final current = ref.read(prefsServiceProvider).value;
      if (current != null && !current.explanationBlinkLearned) {
        current.explanationBlinkLearned = true;
        ref.invalidate(prefsServiceProvider);
      }
      onPressed();
    }

    final button = SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: handlePressed,
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          foregroundColor: scheme.onSurfaceVariant,
        ),
        child: Text(label),
      ),
    );

    if (!shouldBlink) return button;
    return FadeTransition(opacity: blinkOpacity, child: button);
  }
}
