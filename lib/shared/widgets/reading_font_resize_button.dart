import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/reading_font_scale.dart';

/// Compact `Aa` top-bar button that opens an anchored `A- / A+` popover for
/// adjusting [readingFontScaleProvider] live while reading a question.
class ReadingFontResizeButton extends ConsumerWidget {
  const ReadingFontResizeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final scale = ref.watch(readingFontScaleProvider);
    final index = ReadingFontScale.indexFor(scale);
    final last = ReadingFontScale.steps.length - 1;
    final notifier = ref.read(readingFontScaleProvider.notifier);

    return MenuAnchor(
      alignmentOffset: const Offset(-140, 4),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
              width: 0.8,
            ),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
        ),
      ),
      menuChildren: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Decrease text size',
              onPressed: index > 0 ? () => notifier.setIndex(index - 1) : null,
              visualDensity: VisualDensity.compact,
              icon: Text(
                'A−',
                style: AppTextStyles.label().copyWith(
                  color: index > 0
                      ? scheme.onSurface
                      : scheme.onSurface.withValues(alpha: 0.35),
                ),
              ),
            ),
            SizedBox(
              width: 84,
              child: Text(
                ReadingFontScale.labels[index],
                textAlign: TextAlign.center,
                style: AppTextStyles.caption().copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Increase text size',
              onPressed: index < last
                  ? () => notifier.setIndex(index + 1)
                  : null,
              visualDensity: VisualDensity.compact,
              icon: Text(
                'A+',
                style: AppTextStyles.label().copyWith(
                  color: index < last
                      ? scheme.onSurface
                      : scheme.onSurface.withValues(alpha: 0.35),
                ),
              ),
            ),
          ],
        ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: 'Text size',
        child: InkWell(
          onTap: () =>
              controller.isOpen ? controller.close() : controller.open(),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(
              'Aa',
              style: AppTextStyles.label().copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
