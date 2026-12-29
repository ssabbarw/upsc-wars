import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/providers/super_user_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../internal/screens/broadcast_announcement_screen.dart';
import '../../internal/screens/notice_board_admin_screen.dart';
import '../long_html_document.dart';
import '../long_html_notification_constants.dart';
import '../../../l10n/l10n.dart';

enum _AdminHtmlAction { edit, newMessage, pushToNoticeBoard, refresh }

final class _LongHtmlPayload {
  const _LongHtmlPayload({
    required this.exists,
    required this.html,
    required this.title,
    this.ctaLabel = '',
    this.ctaUrl = '',
  });

  final bool exists;
  final String html;
  final String title;
  final String ctaLabel;
  final String ctaUrl;

  Uri? get parsedCtaUri {
    final trimmed = ctaUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return null;
    }
    return uri;
  }
}

/// Full-screen announcement loaded from Firestore
/// `Long_Html_Message` / `message` field `message` (HTML).
///
/// Mobile uses a theme-aware WebView so both simple formatted HTML and custom
/// full HTML pages render crisply. Web falls back to [HtmlWidget].
/// Super-users also get AppBar actions to edit the message, post a new one,
/// or push it to the home Notice Board.
class LongHtmlNotificationScreen extends ConsumerStatefulWidget {
  const LongHtmlNotificationScreen({super.key});

  @override
  ConsumerState<LongHtmlNotificationScreen> createState() =>
      _LongHtmlNotificationScreenState();
}

class _LongHtmlNotificationScreenState
    extends ConsumerState<LongHtmlNotificationScreen> {
  late Future<_LongHtmlPayload> _docFuture;
  String _loadedHtml = '';
  String _loadedTitle = '';

  @override
  void initState() {
    super.initState();
    _docFuture = _fetchDoc();
  }

  Future<_LongHtmlPayload> _fetchDoc() async {
    _loadedHtml = '';
    _loadedTitle = '';
    final doc = await FirebaseFirestore.instance
        .collection(LongHtmlNotificationConstants.collection)
        .doc(LongHtmlNotificationConstants.documentId)
        .get();
    final data = doc.data();
    final rawHtml = data?[LongHtmlNotificationConstants.fieldMessage];
    final rawTitle = data?['title'];
    final rawCtaLabel = data?['cta_label'];
    final rawCtaUrl = data?['cta_url'];
    final html = rawHtml is String ? rawHtml.trim() : '';
    final title = rawTitle is String ? rawTitle.trim() : '';
    final ctaLabel = rawCtaLabel is String ? rawCtaLabel.trim() : '';
    final ctaUrl = rawCtaUrl is String ? rawCtaUrl.trim() : '';
    _loadedHtml = html;
    _loadedTitle = title;
    if (mounted) {
      setState(() {});
    }
    return _LongHtmlPayload(
      exists: doc.exists,
      html: html,
      title: title,
      ctaLabel: ctaLabel,
      ctaUrl: ctaUrl,
    );
  }

  void _reload() {
    setState(() {
      _docFuture = _fetchDoc();
    });
  }

  Future<void> _openEditor({required bool startBlank}) async {
    await context.push(
      '/internal/broadcast',
      extra: BroadcastAnnouncementArgs(startBlank: startBlank, initialTab: 0),
    );
    if (mounted) _reload();
  }

  Future<void> _pushToNoticeBoard() async {
    final html = _loadedHtml.trim();
    if (html.isEmpty) {
      AppToast.showText(context, 'No HTML message to push yet.');
      return;
    }
    await context.push(
      '/internal/notice-board',
      extra: NoticeBoardDraftPrefill(html: html, title: _loadedTitle.trim()),
    );
  }

  void _onAdminAction(_AdminHtmlAction action) {
    switch (action) {
      case _AdminHtmlAction.edit:
        unawaited(_openEditor(startBlank: false));
      case _AdminHtmlAction.newMessage:
        unawaited(_openEditor(startBlank: true));
      case _AdminHtmlAction.pushToNoticeBoard:
        unawaited(_pushToNoticeBoard());
      case _AdminHtmlAction.refresh:
        _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isSuperUser = ref.watch(isSuperUserProvider);
    final appBarTitle = _loadedTitle.isNotEmpty
        ? _loadedTitle
        : context.l10n.notifScreenTitle;
    final dividerColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: AppColors.transparent,
        scrolledUnderElevation: 0,
        title: Text(
          appBarTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.h3().copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.6, color: dividerColor),
        ),
        actions: [
          if (isSuperUser) ...[
            IconButton(
              tooltip: 'Edit HTML message',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => unawaited(_openEditor(startBlank: false)),
            ),
            PopupMenuButton<_AdminHtmlAction>(
              tooltip: 'HTML message actions',
              onSelected: _onAdminAction,
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _AdminHtmlAction.edit,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Edit HTML message'),
                  ),
                ),
                PopupMenuItem(
                  value: _AdminHtmlAction.newMessage,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.add_box_outlined),
                    title: Text('New HTML message'),
                  ),
                ),
                PopupMenuItem(
                  value: _AdminHtmlAction.pushToNoticeBoard,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.campaign_outlined),
                    title: Text('Push to Notice Board'),
                  ),
                ),
                PopupMenuItem(
                  value: _AdminHtmlAction.refresh,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.refresh),
                    title: Text('Refresh preview'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: FutureBuilder<_LongHtmlPayload>(
        future: _docFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _AnnouncementSkeleton(isDark: isDark);
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                context.l10n.notifLoadFailed(snapshot.error.toString()),
                style: AppTextStyles.bodyMd().copyWith(color: scheme.error),
              ),
            );
          }
          final payload = snapshot.data;
          if (payload == null || !payload.exists) {
            return _EmptyAnnouncementView(
              message: context.l10n.notifNoAnnouncement,
              isSuperUser: isSuperUser,
              onPostNew: () => unawaited(_openEditor(startBlank: true)),
            );
          }
          if (payload.html.isEmpty) {
            return _EmptyAnnouncementView(
              message: context.l10n.notifEmptyAnnouncement,
              isSuperUser: isSuperUser,
              onPostNew: () => unawaited(_openEditor(startBlank: true)),
            );
          }
          return Column(
            children: [
              Expanded(
                child: kIsWeb
                    ? _HtmlWidgetView(html: payload.html, scheme: scheme)
                    : _HtmlWebView(
                        key: ValueKey('${payload.html}|$isDark'),
                        html: payload.html,
                        scheme: scheme,
                        isDark: isDark,
                      ),
              ),
              _BottomActionBar(
                payload: payload,
                borderColor: dividerColor,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({required this.payload, required this.borderColor});

  final _LongHtmlPayload payload;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ctaUri = payload.parsedCtaUri;
    final hasExternalCta = ctaUri != null;
    final label = hasExternalCta
        ? (payload.ctaLabel.isNotEmpty ? payload.ctaLabel : 'Learn more')
        : 'Got it';

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: borderColor, width: 0.6)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              if (hasExternalCta) {
                unawaited(
                  launchUrl(ctaUri, mode: LaunchMode.externalApplication),
                );
              } else {
                Navigator.of(context).maybePop();
              }
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label, style: AppTextStyles.label()),
                if (hasExternalCta) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(Icons.open_in_new_rounded, size: 16),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnnouncementSkeleton extends StatelessWidget {
  const _AnnouncementSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final fill = isDark
        ? AppColors.surfaceSecondaryDark
        : AppColors.surfaceSecondaryLight;
    final card = isDark
        ? AppColors.surfacePrimaryDark
        : AppColors.surfacePrimaryLight;
    final border = isDark ? AppColors.borderDark : AppColors.borderLight;

    Widget bar({double width = double.infinity, double height = 14}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: border, width: 0.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(width: 96, height: 10),
                const SizedBox(height: AppSpacing.md),
                bar(height: 24),
                const SizedBox(height: AppSpacing.sm),
                bar(width: 220, height: 24),
                const SizedBox(height: AppSpacing.md),
                bar(height: 14),
                const SizedBox(height: AppSpacing.xs),
                bar(width: 240, height: 14),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: border, width: 0.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(width: 140, height: 16),
                const SizedBox(height: AppSpacing.md),
                bar(height: 44),
                const SizedBox(height: AppSpacing.sm),
                bar(height: 44),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyAnnouncementView extends StatelessWidget {
  const _EmptyAnnouncementView({
    required this.message,
    required this.isSuperUser,
    required this.onPostNew,
  });

  final String message;
  final bool isSuperUser;
  final VoidCallback onPostNew;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: AppTextStyles.bodyMd()),
          if (isSuperUser) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onPostNew,
              icon: const Icon(Icons.add_box_outlined),
              label: const Text('Post new HTML message'),
            ),
          ],
        ],
      ),
    );
  }
}

class _HtmlWebView extends StatefulWidget {
  const _HtmlWebView({
    super.key,
    required this.html,
    required this.scheme,
    required this.isDark,
  });

  final String html;
  final ColorScheme scheme;
  final bool isDark;

  @override
  State<_HtmlWebView> createState() => _HtmlWebViewState();
}

class _HtmlWebViewState extends State<_HtmlWebView> {
  late final WebViewController _controller;
  var _loading = true;
  var _progress = 0;

  @override
  void initState() {
    super.initState();
    final isDark = widget.isDark;
    final page = LongHtmlDocument.forWebView(
      widget.html,
      backgroundCss: _cssHex(widget.scheme.surface),
      textCss: _cssHex(widget.scheme.onSurface),
      mutedCss: _cssHex(widget.scheme.onSurfaceVariant),
      surfaceCss: _cssHex(
        isDark ? AppColors.surfaceSecondaryDark : AppColors.surfacePrimaryLight,
      ),
      surfaceMutedCss: _cssHex(
        isDark
            ? AppColors.surfaceTertiaryDark
            : AppColors.surfaceSecondaryLight,
      ),
      borderCss: isDark ? 'rgba(255,255,255,0.12)' : 'rgba(0,0,0,0.09)',
      accentCss: _cssHex(AppColors.primary),
      accentSoftCss: _cssHex(
        isDark ? AppColors.correctBgDark : AppColors.correctBg,
      ),
      isDark: isDark,
    );
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(widget.scheme.surface)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageFinished: (_) {
            if (mounted) {
              setState(() {
                _loading = false;
                _progress = 100;
              });
            }
          },
          onNavigationRequest: (request) {
            if (_isDocumentLoad(request.url)) {
              return NavigationDecision.navigate;
            }
            final uri = Uri.tryParse(request.url);
            if (uri != null &&
                (uri.scheme == 'http' || uri.scheme == 'https')) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadHtmlString(page);
  }

  static bool _isDocumentLoad(String url) {
    return url == 'about:blank' ||
        url.startsWith('about:srcdoc') ||
        url.startsWith('data:');
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AnimatedOpacity(
          opacity: _loading ? 0 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: WebViewWidget(controller: _controller),
        ),
        if (_loading) ...[
          _AnnouncementSkeleton(isDark: widget.isDark),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress > 0 && _progress < 100 ? _progress / 100 : null,
              minHeight: 2.5,
              backgroundColor: AppColors.transparent,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    );
  }
}

class _HtmlWidgetView extends StatelessWidget {
  const _HtmlWidgetView({required this.html, required this.scheme});

  final String html;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: HtmlWidget(
            LongHtmlDocument.forHtmlWidget(html),
            textStyle: AppTextStyles.bodyMd().copyWith(color: scheme.onSurface),
            customStylesBuilder: (element) {
              if (element.localName == 'title' || element.localName == 'head') {
                return {'display': 'none'};
              }
              return null;
            },
            onTapUrl: (url) async {
              if (url.isEmpty) return false;
              final uri = Uri.tryParse(url);
              if (uri == null) return false;
              return launchUrl(uri, mode: LaunchMode.externalApplication);
            },
          ),
        ),
      ),
    );
  }
}

String _cssHex(Color color) {
  final argb = color.toARGB32();
  return '#${(argb & 0x00FFFFFF).toRadixString(16).padLeft(6, '0')}';
}
