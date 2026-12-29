import 'package:flutter_test/flutter_test.dart';
import 'package:upsc_wars/features/notifications/long_html_document.dart';

void main() {
  group('LongHtmlDocument.forWebView', () {
    test('wraps a fragment with viewport and padding', () {
      final out = LongHtmlDocument.forWebView(
        '<h1>Daily War</h1>',
        backgroundCss: '#ffffff',
      );
      expect(out, contains('<!DOCTYPE html>'));
      expect(out, contains(LongHtmlDocument.viewportMeta));
      expect(out, contains('<h1>Daily War</h1>'));
      expect(out, contains('overflow-x: hidden'));
      expect(out, contains('padding: 16px 16px 32px'));
      expect(out, isNot(contains('<title>')));
    });

    test(
      'injects viewport into an existing document without showing title as body',
      () {
        const raw = '''
<!DOCTYPE html>
<html>
<head>
  <title>Daily War is live</title>
  <style>body { color: red; }</style>
</head>
<body>
  <p>Hello</p>
</body>
</html>''';
        final out = LongHtmlDocument.forWebView(raw, backgroundCss: '#f5f5f3');
        expect(out, contains(LongHtmlDocument.viewportMeta));
        expect(out, contains('overflow-x: hidden'));
        expect(out, contains('<p>Hello</p>'));
        expect(out, contains('<title>Daily War is live</title>'));
        expect(out, contains('--accent:'));
        expect(out, isNot(contains('.cta-card {')));
      },
    );

    test('applies dark mode variables and editorial fragment styles', () {
      final out = LongHtmlDocument.forWebView(
        LongHtmlDocument.starterTemplate,
        backgroundCss: '#1c1c1e',
        textCss: '#eaeaea',
        surfaceCss: '#2c2c2e',
        surfaceMutedCss: '#3a3a3c',
        borderCss: 'rgba(255,255,255,0.12)',
        accentCss: '#1d9e75',
        accentSoftCss: '#085041',
        isDark: true,
      );
      expect(out, contains('color-scheme: dark;'));
      expect(out, contains('--text: #eaeaea;'));
      expect(out, contains('--surface: #2c2c2e;'));
      expect(out, contains('--accent-soft: #085041;'));
      expect(out, contains('class="hero"'));
      expect(out, contains('.cta-card {'));
    });
  });

  group('LongHtmlDocument.forHtmlWidget', () {
    test('drops title and keeps body plus styles', () {
      const raw = '''
<!DOCTYPE html>
<html>
<head>
  <title>Daily War is live</title>
  <style>h1 { color: #c2103a; }</style>
</head>
<body>
  <h1>Entire syllabus</h1>
</body>
</html>''';
      final out = LongHtmlDocument.forHtmlWidget(raw);
      expect(out, isNot(contains('Daily War is live')));
      expect(out, contains('Entire syllabus'));
      expect(out, contains('h1 { color: #c2103a; }'));
    });

    test('passes a fragment through', () {
      expect(LongHtmlDocument.forHtmlWidget('<p>Hi</p>'), '<p>Hi</p>');
    });
  });
}
