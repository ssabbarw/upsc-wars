import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../home/providers/notice_board_provider.dart';
import '../../notifications/long_html_document.dart';

/// Optional prefill passed when launching [NoticeBoardAdminScreen] from another
/// admin tool (for example, pushing a Long HTML announcement to Notice Board).
final class NoticeBoardDraftPrefill {
  const NoticeBoardDraftPrefill({this.html = '', this.title = ''});

  final String html;
  final String title;
}

/// Super-user screen to compose, preview, save, and publish Notice Board
/// messages (`notice_board/{id}` + Remote Config `notice_board_id`).
class NoticeBoardAdminScreen extends HookConsumerWidget {
  const NoticeBoardAdminScreen({super.key, this.prefill});

  final NoticeBoardDraftPrefill? prefill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final currentRcId = useState<String>(
      FirebaseRemoteConfig.instance.getString(noticeBoardRemoteConfigKey).trim(),
    );

    final nextId = useMemoized(() {
      final parsed = int.tryParse(currentRcId.value);
      return parsed != null ? '${parsed + 1}' : '1';
    }, [currentRcId.value]);

    final idCtrl = useTextEditingController(text: nextId);
    final titleEnCtrl = useTextEditingController(text: prefill?.title ?? '');
    final titleHiCtrl = useTextEditingController();
    final htmlEnCtrl = useTextEditingController(text: prefill?.html ?? '');
    final htmlHiCtrl = useTextEditingController();
    final linkCtrl = useTextEditingController();
    final linkIosCtrl = useTextEditingController();
    final ctaEnCtrl = useTextEditingController();
    final ctaHiCtrl = useTextEditingController();

    final isReview = useState(false);
    final showBell = useState(true);
    final previewLang = useState('en');
    final busy = useState(false);
    final loadingDoc = useState(false);

    // Rebuild live preview as text fields change.
    useListenable(titleEnCtrl);
    useListenable(titleHiCtrl);
    useListenable(htmlEnCtrl);
    useListenable(htmlHiCtrl);
    useListenable(linkCtrl);
    useListenable(linkIosCtrl);
    useListenable(ctaEnCtrl);
    useListenable(ctaHiCtrl);

    Future<void> loadDocument(String docId) async {
      final trimmed = docId.trim();
      if (trimmed.isEmpty) {
        AppToast.showText(context, 'Enter a document ID to load.');
        return;
      }
      loadingDoc.value = true;
      try {
        final snap = await FirebaseFirestore.instance
            .collection(noticeBoardCollection)
            .doc(trimmed)
            .get();
        if (!context.mounted) return;
        if (!snap.exists || snap.data() == null) {
          AppToast.showText(context, 'No document found at notice_board/$trimmed.');
          return;
        }
        final d = snap.data()!;
        final title = LocalizedNoticeText.fromMap(d, 'title');
        final html = LocalizedNoticeText.fromMap(d, 'html');
        final cta = LocalizedNoticeText.fromMap(d, 'cta_label');

        idCtrl.text = trimmed;
        titleEnCtrl.text = title.en ?? '';
        titleHiCtrl.text = title.hi ?? '';
        htmlEnCtrl.text = html.en ?? '';
        htmlHiCtrl.text = html.hi ?? '';
        linkCtrl.text = (d['link'] is String) ? (d['link'] as String).trim() : '';
        linkIosCtrl.text =
            (d['link_ios'] is String) ? (d['link_ios'] as String).trim() : '';
        ctaEnCtrl.text = cta.en ?? '';
        ctaHiCtrl.text = cta.hi ?? '';
        isReview.value =
            d['type'] is String &&
            (d['type'] as String).trim().toLowerCase() == 'review';
        showBell.value = d['bell'] == true;
        AppToast.showText(context, 'Loaded notice_board/$trimmed.');
      } catch (e) {
        if (context.mounted) {
          AppToast.showText(context, 'Load failed: $e');
        }
      } finally {
        if (context.mounted) loadingDoc.value = false;
      }
    }

    Future<void> save({required bool publish}) async {
      final docId = idCtrl.text.trim();
      if (docId.isEmpty || docId.contains('/')) {
        AppToast.showText(context, 'Enter a valid document ID (e.g. 2).');
        return;
      }
      if (htmlEnCtrl.text.trim().isEmpty && htmlHiCtrl.text.trim().isEmpty) {
        AppToast.showText(context, 'Enter HTML in English or Hindi.');
        return;
      }
      busy.value = true;
      try {
        final callable = FirebaseFunctions.instance.httpsCallable(
          'saveNoticeBoardMessage',
        );
        await callable.call<Map<String, dynamic>>({
          'id': docId,
          'title': titleEnCtrl.text.trim(),
          'title_hi': titleHiCtrl.text.trim(),
          'html': htmlEnCtrl.text.trim(),
          'html_hi': htmlHiCtrl.text.trim(),
          'link': linkCtrl.text.trim(),
          'link_ios': linkIosCtrl.text.trim(),
          'cta_label': ctaEnCtrl.text.trim(),
          'cta_label_hi': ctaHiCtrl.text.trim(),
          'type': isReview.value ? 'review' : '',
          'bell': showBell.value,
          'publishToRemoteConfig': publish,
        });
        if (publish) {
          currentRcId.value = docId;
          await FirebaseRemoteConfig.instance.fetchAndActivate();
          ref.invalidate(noticeBoardProvider);
        }
        if (context.mounted) {
          AppToast.showText(
            context,
            publish
                ? 'Saved & published notice #$docId live.'
                : 'Saved draft notice #$docId.',
          );
        }
      } on FirebaseFunctionsException catch (e) {
        if (context.mounted) {
          AppToast.showText(context, e.message ?? e.code);
        }
      } catch (e) {
        if (context.mounted) {
          AppToast.showText(context, 'Save failed: $e');
        }
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Future<void> turnOffNoticeBoard() async {
      busy.value = true;
      try {
        final callable = FirebaseFunctions.instance.httpsCallable(
          'setActiveNoticeBoardId',
        );
        await callable.call<Map<String, dynamic>>({'id': ''});
        currentRcId.value = '';
        await FirebaseRemoteConfig.instance.fetchAndActivate();
        ref.invalidate(noticeBoardProvider);
        if (context.mounted) {
          AppToast.showText(context, 'Notice Board turned off.');
        }
      } on FirebaseFunctionsException catch (e) {
        if (context.mounted) {
          AppToast.showText(context, e.message ?? e.code);
        }
      } catch (e) {
        if (context.mounted) {
          AppToast.showText(context, 'Failed: $e');
        }
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    final previewNotice = NoticeBoardMessage.fromFirestore(
      idCtrl.text.trim().isEmpty ? 'preview' : idCtrl.text.trim(),
      {
        'title': titleEnCtrl.text.trim(),
        'title_hi': titleHiCtrl.text.trim(),
        'html': htmlEnCtrl.text.trim(),
        'html_hi': htmlHiCtrl.text.trim(),
        'link': linkCtrl.text.trim(),
        'link_ios': linkIosCtrl.text.trim(),
        'cta_label': ctaEnCtrl.text.trim(),
        'cta_label_hi': ctaHiCtrl.text.trim(),
        'type': isReview.value ? 'review' : '',
        'bell': showBell.value,
      },
    );

    final isLive = currentRcId.value.isNotEmpty && currentRcId.value != '0';

    return Scaffold(
      appBar: AppBar(title: const Text('Notice Board Admin')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            // Active status card
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    isLive ? Icons.campaign : Icons.campaign_outlined,
                    color: isLive ? AppColors.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      isLive
                          ? 'Live notice ID: ${currentRcId.value}'
                          : 'Notice Board is currently OFF',
                      style: AppTextStyles.label().copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (isLive) ...[
                    TextButton(
                      onPressed: busy.value || loadingDoc.value
                          ? null
                          : () => unawaited(loadDocument(currentRcId.value)),
                      child: const Text('Load Live'),
                    ),
                    TextButton(
                      onPressed: busy.value
                          ? null
                          : () => unawaited(turnOffNoticeBoard()),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.wrong,
                      ),
                      child: const Text('Turn Off'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Document ID + Load
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Message ID (Firestore doc name)',
                      hintText: 'e.g. 2',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  height: 56,
                  child: OutlinedButton(
                    onPressed: loadingDoc.value || busy.value
                        ? null
                        : () => unawaited(loadDocument(idCtrl.text)),
                    child: loadingDoc.value
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Load'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Titles
            TextField(
              controller: titleEnCtrl,
              decoration: const InputDecoration(
                labelText: 'Title (English, optional)',
                hintText: 'Defaults to Notice Board',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: titleHiCtrl,
              decoration: const InputDecoration(
                labelText: 'Title (Hindi, optional)',
                hintText: 'Defaults to नोटिस बोर्ड',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // HTML bodies
            TextField(
              controller: htmlEnCtrl,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(
                labelText: 'HTML Body (English)',
                hintText: '<p>Dear Aspirants, ...</p>',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: htmlHiCtrl,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(
                labelText: 'HTML Body (Hindi, optional)',
                hintText: '<p>प्रिय अभ्यर्थियों, ...</p>',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Links
            TextField(
              controller: linkCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Link (Android & default, optional)',
                hintText: 'https://...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: linkIosCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Link for iOS (optional override)',
                hintText: 'https://apps.apple.com/...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // CTA labels
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: ctaEnCtrl,
                    decoration: const InputDecoration(
                      labelText: 'CTA Label (EN)',
                      hintText: 'Open',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: ctaHiCtrl,
                    decoration: const InputDecoration(
                      labelText: 'CTA Label (HI)',
                      hintText: 'खोलें',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            // Switches
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show Bell in Home App Bar'),
              subtitle: const Text(
                'Users see an unread bell until they tap to open this message',
              ),
              value: showBell.value,
              onChanged: (v) => showBell.value = v,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Rate App CTA (review mode)'),
              subtitle: const Text(
                'Opens OS in-app review / store listing instead of a URL',
              ),
              value: isReview.value,
              onChanged: (v) => isReview.value = v,
            ),

            // Live preview
            if (previewNotice != null) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Text(
                    'Preview',
                    style: AppTextStyles.label().copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('EN')),
                      ButtonSegment(value: 'hi', label: Text('हि')),
                    ],
                    selected: {previewLang.value},
                    onSelectionChanged: (s) => previewLang.value = s.first,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (previewNotice.resolveTitle(previewLang.value)
                        case final previewTitle?) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.campaign_outlined,
                            size: 20,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              previewTitle,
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
                      LongHtmlDocument.forHtmlWidget(
                        previewNotice.resolveHtml(previewLang.value),
                      ),
                      textStyle: AppTextStyles.bodyMd().copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    if (previewNotice.hasCta) ...[
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () {},
                          child: Text(
                            previewNotice.resolveCtaLabel(previewLang.value),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: busy.value
                  ? null
                  : () => unawaited(save(publish: true)),
              child: busy.value
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save & Publish Live'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              onPressed: busy.value
                  ? null
                  : () => unawaited(save(publish: false)),
              child: const Text('Save Draft Only'),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
