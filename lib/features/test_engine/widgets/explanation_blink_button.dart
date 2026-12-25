import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/prefs_provider.dart';

enum ExplanationBlinkTarget { showExplanation, confidenceHint }

/// Shared staged blink used by Show explanation and the confidence hint.
/// Each control blinks until the user has learned that control once.
class ExplanationBlink extends HookConsumerWidget {
  const ExplanationBlink({
    super.key,
    required this.child,
    this.target = ExplanationBlinkTarget.showExplanation,
  });

  final Widget child;
  final ExplanationBlinkTarget target;

  static const _blinkDuration = Duration(milliseconds: 420);
  static const _pause = Duration(seconds: 2);

  static void markLearned(
    WidgetRef ref, {
    ExplanationBlinkTarget target = ExplanationBlinkTarget.showExplanation,
  }) {
    final current = ref.read(prefsServiceProvider).value;
    if (current == null) return;
    switch (target) {
      case ExplanationBlinkTarget.showExplanation:
        if (!current.explanationBlinkLearned) {
          current.explanationBlinkLearned = true;
          ref.invalidate(prefsServiceProvider);
        }
      case ExplanationBlinkTarget.confidenceHint:
        if (!current.confidenceHintBlinkLearned) {
          current.confidenceHintBlinkLearned = true;
          ref.invalidate(prefsServiceProvider);
        }
    }
  }

  bool _isLearned(PrefsService prefs) {
    return switch (target) {
      ExplanationBlinkTarget.showExplanation => prefs.explanationBlinkLearned,
      ExplanationBlinkTarget.confidenceHint => prefs.confidenceHintBlinkLearned,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsServiceProvider).value;
    final shouldBlink = prefs != null && !_isLearned(prefs);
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

    if (!shouldBlink) return child;
    return FadeTransition(opacity: blinkOpacity, child: child);
  }
}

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    void handlePressed() {
      ExplanationBlink.markLearned(ref);
      onPressed();
    }

    return ExplanationBlink(
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: handlePressed,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: scheme.onSurfaceVariant,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}
