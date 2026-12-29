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
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../internal/screens/broadcast_announcement_screen.dart';
import '../../internal/screens/notice_board_admin_screen.dart';
import '../long_html_document.dart';
import '../long_html_notification_constants.dart';
import '../../../l10n/l10n.dart';

enum _AdminHtmlAction { edit, newMessage, pushToNoticeBoard, refresh }

/// Full-screen announcement loaded from Firestore
/// `Long_Html_Message` / `message` field `message` (HTML).
///
/// Mobile uses a WebView so a full HTML page (CSS, viewport, tables) renders
/// as authored. Web falls back to [HtmlWidget] with the document chrome stripped.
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
  late Future<DocumentSnapshot<Map<String, dynamic>>> _docFuture;
  String _loadedHtml = '';
  String _loadedTitle = '';

  @override
  void initState() {
    super.initState();
    _docFuture = _fetchDoc();
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _fetchDoc() async {
    _loadedHtml = '';
    _loadedTitle = '';
    final doc = await FirebaseFirestore.instance
        .collection(LongHtmlNotificationConstants.collection)
        .doc(LongHtmlNotificationConstants.documentId)
        .get();
    final data = doc.data();
    final rawHtml = data?[LongHtmlNotificationConstants.fieldMessage];
    final rawTitle = data?['title'];
    _loadedHtml = rawHtml is String ? rawHtml.trim() : '';
    _loadedTitle = rawTitle is String ? rawTitle.trim() : '';
    return doc;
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
    final scheme = Theme.of(context).colorScheme;
    final isSuperUser = ref.watch(isSuperUserProvider);
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: Text(context.l10n.notifScreenTitle, style: AppTextStyles.h3()),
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
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: _docFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
          final doc = snapshot.data;
          if (doc == null || !doc.exists) {
            return _EmptyAnnouncementView(
              message: context.l10n.notifNoAnnouncement,
              isSuperUser: isSuperUser,
              onPostNew: () => unawaited(_openEditor(startBlank: true)),
            );
          }
          final data = doc.data();
          final raw = data?[LongHtmlNotificationConstants.fieldMessage];
          final html = raw is String ? raw.trim() : '';
          if (html.isEmpty) {
            return _EmptyAnnouncementView(
              message: context.l10n.notifEmptyAnnouncement,
              isSuperUser: isSuperUser,
              onPostNew: () => unawaited(_openEditor(startBlank: true)),
            );
          }
          if (kIsWeb) {
            return _HtmlWidgetView(html: html, scheme: scheme);
          }
          return _HtmlWebView(
            key: ValueKey(html),
            html: html,
            background: scheme.surface,
          );
        },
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
  const _HtmlWebView({super.key, required this.html, required this.background});

  final String html;
  final Color background;

  @override
  State<_HtmlWebView> createState() => _HtmlWebViewState();
}

class _HtmlWebViewState extends State<_HtmlWebView> {
  late final WebViewController _controller;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    final page = LongHtmlDocument.forWebView(
      widget.html,
      backgroundCss: _cssHex(widget.background),
    );
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(widget.background)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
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
        WebViewWidget(controller: _controller),
        if (_loading) const Center(child: CircularProgressIndicator()),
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
    );
  }
}

String _cssHex(Color color) {
  final argb = color.toARGB32();
  return '#${(argb & 0x00FFFFFF).toRadixString(16).padLeft(6, '0')}';
}
