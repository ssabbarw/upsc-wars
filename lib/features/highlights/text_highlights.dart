import 'package:drift/drift.dart' show Value;
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:upsc_wars/core/database/user_db.dart';
import 'package:upsc_wars/core/providers/user_database_provider.dart';
import 'package:upsc_wars/shared/widgets/selectable_copy_search_text.dart';

/// Chars of surrounding context stored with each highlight so a range can
/// be re-anchored if the explanation text shifts between bank updates.
const int highlightContextLength = 40;

/// One user-saved highlight inside a single explanation block.
///
/// [range] is in plain-text offsets (see `displayPlainText` in
/// `selectable_copy_search_text.dart`); [highlightedText] is the text that
/// was selected, and [prefixText]/[suffixText] the surrounding context at
/// save time.
class SavedHighlight {
  const SavedHighlight({
    required this.questionUuid,
    required this.language,
    required this.section,
    required this.range,
    required this.highlightedText,
    this.prefixText,
    this.suffixText,
    this.id,
  });

  factory SavedHighlight.fromRow(TextHighlight row) => SavedHighlight(
    id: row.id,
    questionUuid: row.questionUuid,
    language: row.language,
    section: row.section,
    range: (start: row.startOffset, end: row.endOffset),
    highlightedText: row.highlightedText,
    prefixText: row.prefixText,
    suffixText: row.suffixText,
  );

  final int? id;
  final String questionUuid;
  final String language;

  /// Explanation block id, e.g. `final_explanation`, `statement_0_reason`,
  /// `elimination_1`, `trap_explanation`.
  final String section;
  final TextHighlightRange range;
  final String highlightedText;
  final String? prefixText;
  final String? suffixText;
}

/// Resolves one stored highlight against the current [plainText] by picking
/// the occurrence of [SavedHighlight.highlightedText] whose surrounding
/// context best matches the context captured at save time; ties (including
/// "no context stored") go to the occurrence closest to the stored offsets —
/// which is the stored range itself when the text hasn't moved. Null when
/// the highlighted text no longer exists.
TextHighlightRange? resolveSavedHighlight(
  SavedHighlight highlight,
  String plainText,
) {
  final stored = highlight.range;
  final needle = highlight.highlightedText;
  if (needle.isEmpty || needle.length > plainText.length) return null;

  var activeNeedle = needle;
  final candidates = <int>[];
  var from = 0;
  while (true) {
    final i = plainText.indexOf(activeNeedle, from);
    if (i < 0) break;
    candidates.add(i);
    from = i + 1;
  }
  if (candidates.isEmpty) {
    final alt = _bulletEquivalent(needle);
    if (alt != null) {
      activeNeedle = alt;
      from = 0;
      while (true) {
        final i = plainText.indexOf(activeNeedle, from);
        if (i < 0) break;
        candidates.add(i);
        from = i + 1;
      }
    }
  }
  if (candidates.isEmpty) return null;

  int contextScore(int start) {
    var s = 0;
    final prefix = highlight.prefixText;
    if (prefix != null && prefix.isNotEmpty) {
      final actual = plainText.substring(
        (start - prefix.length).clamp(0, plainText.length),
        start,
      );
      s += _commonSuffixLength(actual, prefix);
    }
    final suffix = highlight.suffixText;
    if (suffix != null && suffix.isNotEmpty) {
      final actualEnd = start + needle.length;
      final actual = plainText.substring(
        actualEnd,
        (actualEnd + suffix.length).clamp(0, plainText.length),
      );
      s += _commonPrefixLength(actual, suffix);
    }
    return s;
  }

  var best = candidates.first;
  var bestScore = contextScore(best);
  var bestDistance = (best - stored.start).abs();
  for (final c in candidates.skip(1)) {
    final sc = contextScore(c);
    final dist = (c - stored.start).abs();
    if (sc > bestScore || (sc == bestScore && dist < bestDistance)) {
      best = c;
      bestScore = sc;
      bestDistance = dist;
    }
  }
  return (start: best, end: best + activeNeedle.length);
}

String? _bulletEquivalent(String needle) {
  if (needle.startsWith('- ')) return '• ${needle.substring(2)}';
  if (needle.startsWith('• ')) return '- ${needle.substring(2)}';
  return null;
}

int _commonPrefixLength(String a, String b) {
  final n = a.length < b.length ? a.length : b.length;
  var i = 0;
  while (i < n && a.codeUnitAt(i) == b.codeUnitAt(i)) {
    i++;
  }
  return i;
}

int _commonSuffixLength(String a, String b) {
  final n = a.length < b.length ? a.length : b.length;
  var i = 0;
  while (i < n &&
      a.codeUnitAt(a.length - 1 - i) == b.codeUnitAt(b.length - 1 - i)) {
    i++;
  }
  return i;
}

/// The ranges of [highlights] (all from one explanation block) as they apply
/// to the current [plainText] — resolved and normalized for painting.
List<TextHighlightRange> resolveHighlightRanges(
  Iterable<SavedHighlight> highlights,
  String plainText,
) {
  final resolved = <TextHighlightRange>[];
  for (final h in highlights) {
    final r = resolveSavedHighlight(h, plainText);
    if (r != null) resolved.add(r);
  }
  return normalizeHighlightRanges(resolved, plainText.length);
}

/// Local-only persistence for explanation highlights (Drift `text_highlights`
/// table). Highlights are keyed by question/pulse id + language + section.
class TextHighlightsRepository {
  const TextHighlightsRepository(this._db);

  final UserDatabase _db;

  Stream<List<SavedHighlight>> watchHighlights(
    String questionUuid,
    String language,
  ) => _db.textHighlightsDao
      .watchByQuestionAndLanguage(questionUuid, language)
      .map((rows) => [for (final r in rows) SavedHighlight.fromRow(r)]);

  Future<List<SavedHighlight>> getHighlights(
    String questionUuid,
    String language,
  ) async {
    final rows = await _db.textHighlightsDao.getByQuestionAndLanguage(
      questionUuid,
      language,
    );
    return [for (final r in rows) SavedHighlight.fromRow(r)];
  }

  /// Adds [range] to the section's highlights, merging overlaps. Existing
  /// rows of the section are rewritten from their pieces as resolved
  /// against the current [plainText], so anchors stay accurate.
  Future<void> addHighlight({
    required String questionUuid,
    required String language,
    required String section,
    required TextHighlightRange range,
    required String plainText,
  }) => _rewriteSection(
    questionUuid: questionUuid,
    language: language,
    section: section,
    range: range,
    plainText: plainText,
    transform: (existing) =>
        normalizeHighlightRanges([...existing, range], plainText.length),
  );

  /// Removes [range] from the section's highlights, splitting ranges that
  /// straddle it.
  Future<void> removeHighlight({
    required String questionUuid,
    required String language,
    required String section,
    required TextHighlightRange range,
    required String plainText,
  }) => _rewriteSection(
    questionUuid: questionUuid,
    language: language,
    section: section,
    range: range,
    plainText: plainText,
    transform: (existing) =>
        subtractHighlightRange(existing, range, plainText.length),
  );

  Future<void> _rewriteSection({
    required String questionUuid,
    required String language,
    required String section,
    required TextHighlightRange range,
    required String plainText,
    required List<TextHighlightRange> Function(
      List<TextHighlightRange> resolvedExisting,
    )
    transform,
  }) async {
    final validRange = rangeIsValid(range, plainText);
    if (!validRange) return;
    await _db.transaction(() async {
      final rows = await _db.textHighlightsDao.getByQuestionAndLanguage(
        questionUuid,
        language,
      );
      final sectionRows = [
        for (final r in rows)
          if (r.section == section) SavedHighlight.fromRow(r),
      ];
      // Only rows that still resolve against the current text are rewritten;
      // unresolved rows are kept untouched (they may match again later).
      final resolvedRows = <SavedHighlight>[];
      final resolvedRanges = <TextHighlightRange>[];
      for (final h in sectionRows) {
        final r = resolveSavedHighlight(h, plainText);
        if (r == null) continue;
        resolvedRows.add(h);
        resolvedRanges.add(r);
      }
      final dao = _db.textHighlightsDao;
      await dao.deleteByIds([for (final h in resolvedRows) h.id!]);
      final now = DateTime.now();
      for (final r in transform(resolvedRanges)) {
        await dao.insertHighlight(
          _companion(
            questionUuid: questionUuid,
            language: language,
            section: section,
            range: r,
            plainText: plainText,
            createdAt: now,
          ),
        );
      }
    });
  }

  bool rangeIsValid(TextHighlightRange range, String plainText) =>
      range.start >= 0 &&
      range.end > range.start &&
      range.end <= plainText.length;

  TextHighlightsCompanion _companion({
    required String questionUuid,
    required String language,
    required String section,
    required TextHighlightRange range,
    required String plainText,
    required DateTime createdAt,
  }) {
    final prefixStart = (range.start - highlightContextLength).clamp(
      0,
      plainText.length,
    );
    final prefix = plainText.substring(prefixStart, range.start);
    final suffixEnd = (range.end + highlightContextLength).clamp(
      0,
      plainText.length,
    );
    final suffix = plainText.substring(range.end, suffixEnd);
    return TextHighlightsCompanion.insert(
      questionUuid: questionUuid,
      language: language,
      section: section,
      startOffset: range.start,
      endOffset: range.end,
      highlightedText: plainText.substring(range.start, range.end),
      prefixText: Value(prefix.isEmpty ? null : prefix),
      suffixText: Value(suffix.isEmpty ? null : suffix),
      createdAt: createdAt,
    );
  }
}

final textHighlightsRepositoryProvider = Provider<TextHighlightsRepository>(
  (ref) => TextHighlightsRepository(ref.watch(userDatabaseProvider)),
);

typedef ExplanationHighlightKey = ({String questionUuid, String language});

/// Live highlights for one question in one content language. A Drift watch
/// stream, so Highlight/Remove actions repaint instantly and the persisted
/// ranges are there again on the next visit.
final explanationHighlightsProvider = StreamProvider.autoDispose
    .family<List<SavedHighlight>, ExplanationHighlightKey>((ref, key) {
      return ref
          .watch(textHighlightsRepositoryProvider)
          .watchHighlights(key.questionUuid, key.language);
    });
