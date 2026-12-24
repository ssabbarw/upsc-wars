import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/app_language_helpers.dart';
import '../../../core/review/app_review_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../notifications/long_html_document.dart';
import '../providers/notice_board_provider.dart';

/// App-bar bell button shown only when the active notice has `bell: true`
/// and hasn't been opened yet. Tapping hides the bell and opens the message
/// in a bottom sheet.
class NoticeBoardBellButton extends ConsumerWidget {
  const NoticeBoardBellButton({super.key, required this.borderColor});

  final Color borderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(noticeBoardBellVisibleProvider);
    final notice = ref.watch(noticeBoardProvider).asData?.value;
    if (!visible || notice == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: () {
          unawaited(markNoticeBoardSeen(ref, notice.id));
          unawaited(showNoticeBoardBottomSheet(context, ref, notice));
        },
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          margin: const EdgeInsets.only(right: AppSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: borderColor, width: 0.5),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                Icons.notifications_outlined,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.wrong,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: scheme.surfaceContainerLow,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom-of-home Notice Board card. Renders nothing when no active notice
/// is configured.
class NoticeBoardHomeSection extends ConsumerWidget {
  const NoticeBoardHomeSection({super.key, required this.borderColor});

  final Color borderColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(noticeBoardProvider).asData?.value;
    if (notice == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final lang = watchAppLanguage(ref);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark
        ? scheme.surfaceContainerLow
        : Color.lerp(scheme.surface, AppColors.primary, 0.04)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.lg),
        Divider(height: 1, color: borderColor),
        const SizedBox(height: AppSpacing.lg),
        Text(
          lang == 'hi' ? NoticeBoardMessage.defaultTitleHi : 'Notice board',
          style: AppTextStyles.h2().copyWith(color: scheme.onSurface),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: borderColor, width: 0.5),
          ),
          child: _NoticeBoardContent(notice: notice),
        ),
      ],
    );
  }
}

/// Opens the Notice Board message in a modal bottom sheet.
Future<void> showNoticeBoardBottomSheet(
  BuildContext context,
  WidgetRef ref,
  NoticeBoardMessage notice,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) {
      final maxHeight = MediaQuery.sizeOf(ctx).height * 0.75;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: _NoticeBoardContent(
            notice: notice,
            onCtaComplete: () {
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
          ),
        ),
      );
    },
  );
}

class _NoticeBoardContent extends ConsumerWidget {
  const _NoticeBoardContent({required this.notice, this.onCtaComplete});

  final NoticeBoardMessage notice;
  final VoidCallback? onCtaComplete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final lang = watchAppLanguage(ref);
    final resolvedTitle = notice.resolveTitle(lang);
    final resolvedHtml = notice.resolveHtml(lang);
    final resolvedCtaLabel = notice.resolveCtaLabel(lang);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (resolvedTitle != null) ...[
          Row(
            children: [
              Icon(Icons.campaign_outlined, size: 20, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  resolvedTitle,
                  style: AppTextStyles.h2().copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        HtmlWidget(
          LongHtmlDocument.forHtmlWidget(resolvedHtml),
          textStyle: AppTextStyles.bodyMd().copyWith(color: scheme.onSurface),
          customStylesBuilder: (element) {
            if (element.localName == 'title' || element.localName == 'head') {
              return {'display': 'none'};
            }
            return null;
          },
          onTapUrl: (url) async {
            final uri = Uri.tryParse(url.trim());
            if (uri == null ||
                !(uri.scheme == 'http' || uri.scheme == 'https')) {
              return false;
            }
            return launchUrl(uri, mode: LaunchMode.externalApplication);
          },
        ),
        if (notice.hasCta) ...[
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => _handleCta(ref),
              child: Text(resolvedCtaLabel),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _handleCta(WidgetRef ref) async {
    switch (notice.type) {
      case NoticeBoardType.message:
        return;
      case NoticeBoardType.link:
        final uri = notice.parsedLinkUri;
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      case NoticeBoardType.review:
        await ref.read(appReviewServiceProvider).requestReviewOrOpenStore();
    }
    onCtaComplete?.call();
  }
}
