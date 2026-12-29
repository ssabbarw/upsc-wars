/// Turns Firestore HTML (fragment or full document) into a polished,
/// theme-aware mobile WebView page.
abstract final class LongHtmlDocument {
  LongHtmlDocument._();

  static const viewportMeta =
      '<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">';

  /// Clean, dark-mode-aware starter fragment using the built-in classes.
  static const starterTemplate = '''
<div class="hero">
  <div class="eyebrow">Announcement</div>
  <h1>Your bold headline here</h1>
  <p class="lead">One crisp sentence explaining what changed and why it matters.</p>
  <div class="pill-row">
    <span class="pill">Key highlight 1</span>
    <span class="pill">Key highlight 2</span>
  </div>
</div>

<div class="card">
  <div class="eyebrow">What’s new</div>
  <h2>How it works</h2>
  <div class="step"><strong>1. First step</strong><br><span class="muted">Short, helpful description.</span></div>
  <div class="step"><strong>2. Second step</strong><br><span class="muted">Short, helpful description.</span></div>
  <div class="step"><strong>3. Third step</strong><br><span class="muted">Short, helpful description.</span></div>
</div>

<div class="callout">
  <strong>Tip:</strong> Plain tags like <code>&lt;h1&gt;</code>, <code>&lt;p&gt;</code>, <code>&lt;ul&gt;</code>, and <code>&lt;blockquote&gt;</code> are styled automatically in both light and dark mode.
</div>

<div class="cta-card">
  <div class="eyebrow">Ready?</div>
  <h2>Jump back in today</h2>
  <p>Open Upsc Wars and try it right away.</p>
</div>
''';

  static bool isFullDocument(String html) {
    final t = html.trimLeft().toLowerCase();
    return t.startsWith('<!doctype') || t.startsWith('<html');
  }

  /// Theme variables + layout safety rules keeping pasted pages inside a phone.
  static String mobileCss({
    required String backgroundCss,
    String textCss = '#1c1c1e',
    String mutedCss = '#6b6b6b',
    String surfaceCss = '#ffffff',
    String surfaceMutedCss = '#f5f5f3',
    String borderCss = 'rgba(0,0,0,0.09)',
    String accentCss = '#1d9e75',
    String accentSoftCss = '#e1f5ee',
    bool isDark = false,
  }) =>
      '''
:root {
  color-scheme: ${isDark ? 'dark' : 'light'};
  --bg: $backgroundCss;
  --surface: $surfaceCss;
  --surface-muted: $surfaceMutedCss;
  --text: $textCss;
  --muted: $mutedCss;
  --border: $borderCss;
  --accent: $accentCss;
  --accent-soft: $accentSoftCss;
}
html, body {
  margin: 0;
  padding: 0;
  background: $backgroundCss;
  color: $textCss;
  max-width: 100%;
  overflow-x: hidden;
  -webkit-text-size-adjust: 100%;
}
img, video, iframe { max-width: 100% !important; height: auto; }
table { max-width: 100% !important; }
td, th { word-wrap: break-word; overflow-wrap: anywhere; }
* { box-sizing: border-box; }
''';

  /// Editorial typography and card helpers injected for HTML fragments.
  static const _fragmentCss = '''
body {
  padding: 16px 16px 32px;
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
  font-size: 15px;
  line-height: 1.6;
  color: var(--text);
  -webkit-font-smoothing: antialiased;
}
body > *:first-child { margin-top: 0; }
body > *:last-child { margin-bottom: 0; }
h1, h2, h3, h4 {
  color: var(--text);
  line-height: 1.24;
  letter-spacing: -0.02em;
  margin: 22px 0 10px;
}
h1 { font-size: 26px; font-weight: 800; }
h2 { font-size: 19px; font-weight: 700; }
h3 { font-size: 16px; font-weight: 700; }
h4 { font-size: 14px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em; color: var(--muted); }
p { margin: 0 0 12px; color: var(--text); }
.lead { font-size: 15.5px; line-height: 1.5; color: var(--muted); margin-bottom: 14px; }
.muted { color: var(--muted); }
strong, b { font-weight: 700; }
a {
  color: var(--accent);
  font-weight: 600;
  text-decoration: none;
  border-bottom: 1px solid color-mix(in srgb, var(--accent) 35%, transparent);
}
ul, ol { margin: 0 0 14px; padding-left: 20px; }
li { margin: 0 0 7px; line-height: 1.55; }
li::marker { color: var(--accent); font-weight: 700; }
hr {
  border: 0;
  height: 1px;
  background: var(--border);
  margin: 22px 0;
}
blockquote {
  margin: 14px 0;
  padding: 12px 14px;
  background: var(--accent-soft);
  border-left: 3.5px solid var(--accent);
  border-radius: 10px;
  color: var(--text);
}
blockquote > *:last-child { margin-bottom: 0; }
img {
  display: block;
  border-radius: 14px;
  border: 1px solid var(--border);
  margin: 14px 0;
}
figure { margin: 14px 0; }
figcaption { font-size: 12.5px; color: var(--muted); margin-top: 6px; text-align: center; }
code {
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  font-size: 13px;
  background: var(--surface-muted);
  border: 1px solid var(--border);
  border-radius: 6px;
  padding: 2px 6px;
}
pre {
  background: var(--surface-muted);
  border: 1px solid var(--border);
  border-radius: 12px;
  padding: 12px 14px;
  overflow-x: auto;
  margin: 14px 0;
}
pre code { border: 0; padding: 0; background: transparent; }
table {
  width: 100%;
  border-collapse: separate;
  border-spacing: 0;
  margin: 14px 0;
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 12px;
  overflow: hidden;
  font-size: 13.5px;
}
th, td {
  text-align: left;
  padding: 10px 12px;
  border-bottom: 1px solid var(--border);
}
tr:last-child td { border-bottom: 0; }
th {
  background: var(--surface-muted);
  font-weight: 700;
  font-size: 12px;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: var(--muted);
}
.hero, .card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 18px;
  padding: 18px;
  margin: 0 0 14px;
}
.hero {
  background: linear-gradient(160deg, var(--accent-soft) 0%, var(--surface) 62%);
}
.hero h1 { margin: 6px 0 10px; }
.card h2 { margin: 4px 0 10px; }
.eyebrow {
  font-size: 11px;
  font-weight: 800;
  letter-spacing: 0.1em;
  text-transform: uppercase;
  color: var(--accent);
  margin: 0 0 6px;
}
.pill-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-top: 8px;
}
.pill {
  display: inline-block;
  padding: 6px 12px;
  border-radius: 999px;
  background: var(--surface-muted);
  border: 1px solid var(--border);
  font-size: 13px;
  font-weight: 600;
  color: var(--text);
}
.step {
  padding: 10px 12px;
  border-radius: 12px;
  background: var(--surface-muted);
  margin: 0 0 8px;
  line-height: 1.45;
}
.step:last-child { margin-bottom: 0; }
.callout {
  padding: 14px 16px;
  border-radius: 14px;
  background: var(--accent-soft);
  border: 1px solid color-mix(in srgb, var(--accent) 28%, transparent);
  margin: 0 0 14px;
  font-size: 14px;
  line-height: 1.5;
}
.cta-card {
  background: var(--accent);
  color: #ffffff;
  border-radius: 18px;
  padding: 20px 18px;
  text-align: center;
  margin: 14px 0 0;
}
.cta-card .eyebrow { color: rgba(255,255,255,0.82); }
.cta-card h2, .cta-card p { color: #ffffff; margin: 0 0 6px; }
.cta-card p:last-child { margin-bottom: 0; color: rgba(255,255,255,0.9); }
''';

  /// Complete HTML document for [WebViewController.loadHtmlString].
  static String forWebView(
    String raw, {
    required String backgroundCss,
    String textCss = '#1c1c1e',
    String mutedCss = '#6b6b6b',
    String surfaceCss = '#ffffff',
    String surfaceMutedCss = '#f5f5f3',
    String borderCss = 'rgba(0,0,0,0.09)',
    String accentCss = '#1d9e75',
    String accentSoftCss = '#e1f5ee',
    bool isDark = false,
  }) {
    final baseCss = mobileCss(
      backgroundCss: backgroundCss,
      textCss: textCss,
      mutedCss: mutedCss,
      surfaceCss: surfaceCss,
      surfaceMutedCss: surfaceMutedCss,
      borderCss: borderCss,
      accentCss: accentCss,
      accentSoftCss: accentSoftCss,
      isDark: isDark,
    );
    final html = raw.trim();
    if (html.isEmpty) return _wrapFragment('', baseCss: baseCss);
    if (!isFullDocument(html)) {
      return _wrapFragment(html, baseCss: baseCss);
    }
    return _injectIntoExisting(html, baseCss: baseCss);
  }

  /// Inner markup for the web [HtmlWidget] fallback (no `<title>`).
  static String forHtmlWidget(String raw) {
    final html = raw.trim();
    if (html.isEmpty) return '';
    final styles = _headStyles(html);
    final body = _bodyInner(html);
    if (styles.isEmpty) return body;
    return '<style>$styles</style>$body';
  }

  static String _wrapFragment(String inner, {required String baseCss}) {
    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
$viewportMeta
<style>
$baseCss
$_fragmentCss
</style>
</head>
<body>
$inner
</body>
</html>''';
  }

  static String _injectIntoExisting(String html, {required String baseCss}) {
    final extras = StringBuffer()
      ..write(viewportMeta)
      ..write('<style>')
      ..write(baseCss)
      ..write('</style>');
    final head = RegExp('<head[^>]*>', caseSensitive: false).firstMatch(html);
    if (head != null) {
      final at = head.end;
      return '${html.substring(0, at)}$extras${html.substring(at)}';
    }
    final htmlTag = RegExp(
      '<html[^>]*>',
      caseSensitive: false,
    ).firstMatch(html);
    if (htmlTag != null) {
      final at = htmlTag.end;
      return '${html.substring(0, at)}<head>$extras</head>${html.substring(at)}';
    }
    return _wrapFragment(html, baseCss: baseCss);
  }

  static String _bodyInner(String html) {
    final match = RegExp(
      r'<body[^>]*>([\s\S]*)</body>',
      caseSensitive: false,
    ).firstMatch(html);
    if (match != null) return match.group(1)!.trim();
    return html;
  }

  static String _headStyles(String html) {
    final head = RegExp(
      r'<head[^>]*>([\s\S]*)</head>',
      caseSensitive: false,
    ).firstMatch(html);
    if (head == null) return '';
    final buf = StringBuffer();
    for (final style in RegExp(
      r'<style[^>]*>([\s\S]*?)</style>',
      caseSensitive: false,
    ).allMatches(head.group(1)!)) {
      buf.write(style.group(1));
      buf.write('\n');
    }
    return buf.toString().trim();
  }
}
