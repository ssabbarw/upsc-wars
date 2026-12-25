import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../mini_games/shared/revision_games_theme.dart';
import 'onboarding_scale.dart';

class _Promise {
  const _Promise({
    required this.title,
    required this.body,
    required this.icon,
    required this.accent,
    required this.tint,
  });

  final String title;
  final String body;
  final IconData icon;
  final Color accent;
  final Color tint;
}

List<_Promise> _kPromises(AppLocalizations l10n) => [
  _Promise(
    title: l10n.onbPromiseFreeTitle,
    body: l10n.onbPromiseFreeBody,
    icon: Icons.workspace_premium_rounded,
    accent: RgColors.tealDeep,
    tint: AppColors.correctBg,
  ),
  _Promise(
    title: l10n.onbPromiseAdsTitle,
    body: l10n.onbPromiseAdsBody,
    icon: Icons.block_rounded,
    accent: RgColors.info,
    tint: AppColors.infoBg,
  ),
  _Promise(
    title: l10n.onbPromiseOfflineTitle,
    body: l10n.onbPromiseOfflineBody,
    icon: Icons.offline_pin_rounded,
    accent: RgColors.warning,
    tint: AppColors.warningBg,
  ),
  _Promise(
    title: l10n.onbPromiseSignInTitle,
    body: l10n.onbPromiseSignInBody,
    icon: Icons.lock_open_rounded,
    accent: AppColors.purple,
    tint: AppColors.purpleBg,
  ),
  _Promise(
    title: l10n.onbPromiseBankTitle,
    body: l10n.onbPromiseBankBody,
    icon: Icons.quiz_rounded,
    accent: RgColors.tealDeep,
    tint: AppColors.correctBg,
  ),
];

/// First page after language: free, no ads, offline, no sign-in, large bank.
class OnboardingPromisesPage extends HookWidget {
  const OnboardingPromisesPage({super.key, required this.onContinue});

  final VoidCallback onContinue;

  static const _firstDelayMs = 140;
  static const _staggerMs = 110;

  @override
  Widget build(BuildContext context) {
    final promises = _kPromises(context.l10n);
    final shown = useState(0);
    final showCta = useState(false);

    useEffect(() {
      final timers = <Timer>[];
      for (var i = 0; i < promises.length; i++) {
        timers.add(
          Timer(Duration(milliseconds: _firstDelayMs + _staggerMs * i), () {
            shown.value = i + 1;
          }),
        );
      }
      timers.add(
        Timer(
          Duration(
            milliseconds: _firstDelayMs + _staggerMs * promises.length + 80,
          ),
          () => showCta.value = true,
        ),
      );
      return () {
        for (final t in timers) {
          t.cancel();
        }
      };
    }, const []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: OnboardingFit(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.l10n.onbPromiseEyebrow,
                  style: RgText.mono(
                    size: onb(context, 11),
                    letterSpacingEm: 0.14,
                    color: RgColors.tealDeep,
                  ),
                ),
                SizedBox(height: onb(context, 10)),
                Text(
                  context.l10n.onbPromiseTitle,
                  style: RgText.display(
                    size: onb(context, 26),
                    weight: FontWeight.w800,
                    height: 1.18,
                  ),
                ),
                SizedBox(height: onb(context, 8)),
                Text(
                  context.l10n.onbPromiseSubtitle,
                  style: RgText.body(
                    size: onb(context, 14),
                    height: 1.4,
                    color: RgColors.muted,
                  ),
                ),
                SizedBox(height: onb(context, 16)),
                for (var i = 0; i < promises.length; i++) ...[
                  if (i > 0) SizedBox(height: onb(context, 8)),
                  _PromiseCard(promise: promises[i], visible: shown.value > i),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: onb(context, 12)),
        AnimatedOpacity(
          opacity: showCta.value ? 1 : 0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          child: IgnorePointer(
            ignoring: !showCta.value,
            child: FilledButton(
              onPressed: onContinue,
              style:
                  RgText.pillButton(
                    fill: RgColors.tealDeep,
                    verticalPadding: onb(context, 15),
                  ).copyWith(
                    minimumSize: WidgetStatePropertyAll(
                      Size(double.infinity, onb(context, 54)),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(onb(context, 14)),
                      ),
                    ),
                  ),
              child: Text(
                context.l10n.onbNext,
                style: RgText.body(
                  size: onb(context, 16),
                  weight: FontWeight.w700,
                  color: RgColors.onDark,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PromiseCard extends StatelessWidget {
  const _PromiseCard({required this.promise, required this.visible});

  final _Promise promise;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, 0.08),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: RgColors.card,
            borderRadius: BorderRadius.circular(onb(context, 16)),
            border: Border.all(color: RgColors.border12),
            boxShadow: [
              BoxShadow(
                color: RgColors.ink.withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: onb(context, 14),
              vertical: onb(context, 12),
            ),
            child: Row(
              children: [
                Container(
                  width: onb(context, 44),
                  height: onb(context, 44),
                  decoration: BoxDecoration(
                    color: promise.tint,
                    borderRadius: BorderRadius.circular(onb(context, 14)),
                  ),
                  child: Icon(
                    promise.icon,
                    color: promise.accent,
                    size: onb(context, 22),
                  ),
                ),
                SizedBox(width: onb(context, 12)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        promise.title,
                        style: RgText.display(
                          size: onb(context, 15),
                          weight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      SizedBox(height: onb(context, 3)),
                      Text(
                        promise.body,
                        style: RgText.body(
                          size: onb(context, 12),
                          height: 1.3,
                          color: RgColors.muted,
                        ),
                      ),
                    ],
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
