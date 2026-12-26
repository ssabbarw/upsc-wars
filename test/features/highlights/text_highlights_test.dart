import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upsc_wars/core/database/user_db.dart';
import 'package:upsc_wars/features/highlights/text_highlights.dart';
import 'package:upsc_wars/shared/widgets/selectable_copy_search_text.dart';

SavedHighlight _hl(
  int start,
  int end,
  String text, {
  String? prefix,
  String? suffix,
}) => SavedHighlight(
  questionUuid: 'q1',
  language: 'en',
  section: 'final_explanation',
  range: (start: start, end: end),
  highlightedText: text,
  prefixText: prefix,
  suffixText: suffix,
);

void main() {
  group('displayPlainText', () {
    test('strips bold markers and keeps the text', () {
      expect(displayPlainText('a **bold** c'), 'a bold c');
    });

    test('unclosed marker is stripped', () {
      expect(displayPlainText('a **bold'), 'a bold');
    });

    test('markdown hyphens become bullets', () {
      expect(
        displayPlainText('- Statement 1 is correct'),
        '• Statement 1 is correct',
      );
    });

    test('plain text unchanged', () {
      expect(displayPlainText('plain text'), 'plain text');
    });
  });

  group('normalizeHighlightRanges', () {
    test('sorts, merges overlaps and adjacency, drops empties', () {
      final out = normalizeHighlightRanges([
        (start: 8, end: 12),
        (start: 0, end: 5),
        (start: 5, end: 8),
        (start: 20, end: 20),
        (start: 3, end: 4),
      ], 30);
      expect(out, [(start: 0, end: 12)]);
    });

    test('clamps to text length', () {
      final out = normalizeHighlightRanges([(start: -2, end: 99)], 10);
      expect(out, [(start: 0, end: 10)]);
    });

    test('empty text yields no ranges', () {
      expect(normalizeHighlightRanges([(start: 0, end: 1)], 0), isEmpty);
    });
  });

  group('subtractHighlightRange', () {
    test('cutting the middle splits the range', () {
      final out = subtractHighlightRange(
        [(start: 0, end: 20)],
        (start: 5, end: 10),
        20,
      );
      expect(out, [(start: 0, end: 5), (start: 10, end: 20)]);
    });

    test('cutting past the edges trims without splitting', () {
      expect(
        subtractHighlightRange([(start: 5, end: 10)], (start: 0, end: 7), 20),
        [(start: 7, end: 10)],
      );
      expect(
        subtractHighlightRange([(start: 5, end: 10)], (start: 8, end: 20), 20),
        [(start: 5, end: 8)],
      );
    });

    test('disjoint cut leaves ranges untouched; covering cut removes all', () {
      expect(
        subtractHighlightRange([(start: 0, end: 5)], (start: 8, end: 9), 20),
        [(start: 0, end: 5)],
      );
      expect(
        subtractHighlightRange([(start: 5, end: 10)], (start: 0, end: 20), 20),
        isEmpty,
      );
    });
  });

  group('overlap / coverage', () {
    test('overlap detects intersection only', () {
      expect(highlightRangesOverlap([(start: 5, end: 10)], 9, 12), isTrue);
      expect(highlightRangesOverlap([(start: 5, end: 10)], 10, 12), isFalse);
      expect(highlightRangesOverlap([(start: 5, end: 10)], 0, 5), isFalse);
    });

    test('fully-cover accounts for touching ranges', () {
      final ranges = [(start: 0, end: 5), (start: 5, end: 12)];
      expect(highlightRangesFullyCover(ranges, 2, 11, 20), isTrue);
      expect(highlightRangesFullyCover(ranges, 2, 13, 20), isFalse);
    });
  });

  group('highlightedInlineSpans', () {
    const base = TextStyle(fontSize: 12);
    const color = Color(0xFFFFF59D);

    String concat(List<InlineSpan> spans) =>
        spans.map((s) => (s as TextSpan).text ?? '').join();

    test('span texts reproduce the plain text', () {
      final spans = highlightedInlineSpans('a **bold word** here', base, [
        (start: 2, end: 13),
      ], color);
      expect(concat(spans), 'a bold word here');
    });

    test('highlighted pieces carry the background, others do not', () {
      final spans = highlightedInlineSpans('hello world', base, [
        (start: 6, end: 11),
      ], color);
      final pieces = spans.cast<TextSpan>().toList();
      final highlighted = pieces.where(
        (s) => s.style?.backgroundColor == color,
      );
      expect(highlighted.map((s) => s.text), ['world']);
      expect(pieces.first.style?.backgroundColor, isNull);
    });

    test('bold inside a highlight keeps its weight', () {
      final spans = highlightedInlineSpans('**key fact** rest', base, [
        (start: 0, end: 8),
      ], color);
      final piece = spans.cast<TextSpan>().firstWhere(
        (s) => s.text == 'key fact',
      );
      expect(piece.style?.backgroundColor, color);
      expect(piece.style?.fontWeight, FontWeight.w700);
    });

    test('highlight spanning a bold boundary splits correctly', () {
      final spans = highlightedInlineSpans('x **y** z', base, [
        (start: 1, end: 4),
      ], color);
      expect(concat(spans), 'x y z');
      final highlightedTexts = spans
          .cast<TextSpan>()
          .where((s) => s.style?.backgroundColor == color)
          .map((s) => s.text)
          .join();
      expect(highlightedTexts, ' y ');
    });
  });

  group('resolveSavedHighlight', () {
    test('stored offsets win when they still match', () {
      final h = _hl(6, 11, 'world');
      expect(resolveSavedHighlight(h, 'hello world'), (start: 6, end: 11));
    });

    test('re-anchors when surrounding text shifted', () {
      final h = _hl(6, 11, 'world', prefix: 'hello ', suffix: '!');
      expect(resolveSavedHighlight(h, 'say hello world!'), (
        start: 10,
        end: 15,
      ));
    });

    test('repeated text resolves to the occurrence with matching context', () {
      // 'cat' occurs twice; stored context points at the second one.
      final h = _hl(0, 3, 'cat', prefix: 'the fat ', suffix: ' sat');
      expect(resolveSavedHighlight(h, 'cat led. the fat cat sat.'), (
        start: 17,
        end: 20,
      ));
    });

    test('returns null when the text no longer exists', () {
      final h = _hl(0, 5, 'gone!');
      expect(resolveSavedHighlight(h, 'nothing here'), isNull);
    });
  });

  group('buildSelectionToolbarItems', () {
    ContextMenuButtonItem item(
      String label, [
      ContextMenuButtonType type = ContextMenuButtonType.custom,
    ]) => ContextMenuButtonItem(onPressed: () {}, label: label, type: type);

    List<String?> labels(List<ContextMenuButtonItem> items) =>
        items.map((i) => i.label).toList();

    test('keeps only Highlight, Copy, and Search Google', () {
      final items = buildSelectionToolbarItems(
        systemItems: [
          item('Copy', ContextMenuButtonType.copy),
          item('Share', ContextMenuButtonType.share),
          item('Select all', ContextMenuButtonType.selectAll),
          item('Read aloud'),
          item('Save to Samsung Pass'),
          item('Ask Gemini'),
        ],
        highlightItems: [item('Highlight')],
        searchGoogleItem: item('Search Google'),
      );
      expect(labels(items), ['Highlight', 'Copy', 'Search Google']);
    });

    test('includes both Highlight and Remove highlight when overlapping', () {
      final items = buildSelectionToolbarItems(
        systemItems: [
          item('Copy', ContextMenuButtonType.copy),
          item('Share', ContextMenuButtonType.share),
        ],
        highlightItems: [item('Highlight'), item('Remove highlight')],
        searchGoogleItem: item('Search Google'),
      );
      expect(labels(items), [
        'Highlight',
        'Remove highlight',
        'Copy',
        'Search Google',
      ]);
    });

    test('omits Copy when system provides none', () {
      final items = buildSelectionToolbarItems(
        systemItems: [item('Share'), item('Select all')],
        highlightItems: [item('Highlight')],
        searchGoogleItem: item('Search Google'),
      );
      expect(labels(items), ['Highlight', 'Search Google']);
    });

    test('non-explanation text shows Copy and Search Google only', () {
      final items = buildSelectionToolbarItems(
        systemItems: [
          item('Copy', ContextMenuButtonType.copy),
          item('Share', ContextMenuButtonType.share),
        ],
        highlightItems: const [],
        searchGoogleItem: item('Search Google'),
      );
      expect(labels(items), ['Copy', 'Search Google']);
    });
  });

  group('resolveHighlightRanges', () {
    test('resolves, drops stale rows, and merges overlaps', () {
      final ranges = resolveHighlightRanges([
        _hl(0, 5, 'hello'),
        _hl(3, 8, 'lo wo'),
        _hl(0, 4, 'gone'),
      ], 'hello world');
      expect(ranges, [(start: 0, end: 8)]);
    });
  });

  group('TextHighlightsRepository (in-memory Drift)', () {
    late UserDatabase db;
    late TextHighlightsRepository repo;
    const plain = 'hello brave new world';

    setUp(() {
      db = UserDatabase(NativeDatabase.memory());
      repo = TextHighlightsRepository(db);
    });

    tearDown(() async => db.close());

    Future<void> add(
      int start,
      int end, {
      String section = 'final_explanation',
      String language = 'en',
    }) => repo.addHighlight(
      questionUuid: 'q1',
      language: language,
      section: section,
      range: (start: start, end: end),
      plainText: plain,
    );

    test('add persists range, text and context', () async {
      await add(6, 11);
      final rows = await repo.getHighlights('q1', 'en');
      expect(rows, hasLength(1));
      expect(rows.single.range, (start: 6, end: 11));
      expect(rows.single.highlightedText, 'brave');
      expect(rows.single.prefixText, 'hello ');
      expect(rows.single.suffixText, ' new world');
      expect(rows.single.section, 'final_explanation');
    });

    test('overlapping adds merge into a single stored range', () async {
      await add(6, 11);
      await add(9, 14);
      final rows = await repo.getHighlights('q1', 'en');
      expect(rows.map((r) => r.range), [(start: 6, end: 14)]);
      expect(rows.single.highlightedText, 'brave ne');
    });

    test('partial remove splits the stored range', () async {
      await add(6, 14);
      await repo.removeHighlight(
        questionUuid: 'q1',
        language: 'en',
        section: 'final_explanation',
        range: (start: 8, end: 10),
        plainText: plain,
      );
      final rows = await repo.getHighlights('q1', 'en');
      expect(rows.map((r) => r.range), [
        (start: 6, end: 8),
        (start: 10, end: 14),
      ]);
      expect(rows.map((r) => r.highlightedText), ['br', 'e ne']);
    });

    test(
      'full remove clears only that section; languages stay separate',
      () async {
        await add(6, 11);
        await add(0, 5, section: 'trap_explanation');
        await add(6, 11, language: 'hi');
        await repo.removeHighlight(
          questionUuid: 'q1',
          language: 'en',
          section: 'final_explanation',
          range: (start: 0, end: plain.length),
          plainText: plain,
        );
        final en = await repo.getHighlights('q1', 'en');
        expect(en.map((r) => r.section), ['trap_explanation']);
        expect(await repo.getHighlights('q1', 'hi'), hasLength(1));
      },
    );

    test('watch stream emits updates after add and remove', () async {
      final seen = <int>[];
      final sub = repo
          .watchHighlights('q1', 'en')
          .listen((rows) => seen.add(rows.length));
      // Let the initial (empty) emission land before writing.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await add(6, 11);
      await repo.removeHighlight(
        questionUuid: 'q1',
        language: 'en',
        section: 'final_explanation',
        range: (start: 6, end: 11),
        plainText: plain,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      expect(seen, containsAllInOrder([0, 1, 0]));
    });
  });
}
