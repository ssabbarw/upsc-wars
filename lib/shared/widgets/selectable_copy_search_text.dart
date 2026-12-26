import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:upsc_wars/core/parsers/question_text_emphasis.dart';
import 'package:upsc_wars/l10n/l10n.dart';

export 'package:upsc_wars/core/parsers/question_text_emphasis.dart';

/// A character range `[start, end)` in the *displayed* (plain) text — i.e.
/// the text after `**bold**` markers are stripped, which is exactly the
/// coordinate space Flutter text selections use. Used for persistent
/// highlights in explanations.
typedef TextHighlightRange = ({int start, int end});

/// Called with the user's current selection (plain-text offsets) and the
/// selected substring when they tap Highlight / Remove highlight.
typedef TextSelectionAction =
    void Function(TextSelection selection, String selectedText);

/// Default persistent-highlight background (a light marker yellow; the
/// highlighted glyphs switch to near-black so they stay readable on it in
/// both light and dark themes).
const Color defaultTextHighlightColor = Color(0xFFFFF59D);
const Color _highlightedTextColor = Color(0xFF212121);

class _BoldSegment {
  const _BoldSegment(this.text, this.bold, this.start);
  final String text;
  final bool bold;

  /// Offset of [text] within the plain (markers-stripped) string.
  final int start;
}

/// Splits [data] into plain/bold segments, mirroring
/// [doubleAsteriskBoldInlineSpans]: `**…**` pairs are bold and the markers
/// are dropped; an unclosed `**` stays literal.
List<_BoldSegment> _boldSegments(String data) {
  data = normalizeQuestionDisplayText(data);
  final segments = <_BoldSegment>[];
  var plainPos = 0;
  var i = 0;

  void add(String text, bool bold) {
    if (text.isEmpty) return;
    segments.add(_BoldSegment(text, bold, plainPos));
    plainPos += text.length;
  }

  while (i < data.length) {
    final open = data.indexOf('**', i);
    if (open < 0) {
      add(data.substring(i), false);
      break;
    }
    if (open > i) {
      add(data.substring(i, open), false);
    }
    final close = data.indexOf('**', open + 2);
    if (close < 0) {
      add(data.substring(open), false);
      break;
    }
    add(data.substring(open + 2, close), true);
    i = close + 2;
  }
  return segments;
}

/// [_boldSegments] with [emphasis] ranges marked bold. Displayed characters
/// stay the same as [displayPlainText].
List<_BoldSegment> _emphasizedSegments(
  String data,
  QuestionTextEmphasis emphasis,
) {
  final segments = _boldSegments(data);
  if (emphasis == QuestionTextEmphasis.none || segments.isEmpty) {
    return segments;
  }
  final plain = segments.map((s) => s.text).join();
  final extra = questionEmphasisRanges(plain, emphasis);
  if (extra.isEmpty) return segments;

  final out = <_BoldSegment>[];
  for (final seg in segments) {
    final segEnd = seg.start + seg.text.length;
    final cuts = <int>{seg.start, segEnd};
    for (final r in extra) {
      if (r.end <= seg.start || r.start >= segEnd) continue;
      cuts
        ..add(r.start.clamp(seg.start, segEnd))
        ..add(r.end.clamp(seg.start, segEnd));
    }
    final sorted = cuts.toList()..sort();
    for (var i = 0; i < sorted.length - 1; i++) {
      final pieceStart = sorted[i];
      final pieceEnd = sorted[i + 1];
      if (pieceEnd <= pieceStart) continue;
      final extraBold = extra.any(
        (r) => pieceStart >= r.start && pieceEnd <= r.end,
      );
      out.add(
        _BoldSegment(
          seg.text.substring(pieceStart - seg.start, pieceEnd - seg.start),
          seg.bold || extraBold,
          pieceStart,
        ),
      );
    }
  }
  return out;
}

/// The text as displayed (and as selections index into):
/// [data] with `**bold**` markers removed.
String displayPlainText(String data) =>
    _boldSegments(data).map((s) => s.text).join();

/// Clamps [ranges] to `[0, textLength]`, drops empties, sorts, and merges
/// overlapping/adjacent ranges.
List<TextHighlightRange> normalizeHighlightRanges(
  Iterable<TextHighlightRange> ranges,
  int textLength,
) {
  if (textLength <= 0) return const [];
  final clipped = <TextHighlightRange>[
    for (final r in ranges)
      if (r.end > 0 && r.start < textLength)
        (start: r.start.clamp(0, textLength), end: r.end.clamp(0, textLength)),
  ]..removeWhere((r) => r.end <= r.start);
  if (clipped.isEmpty) return const [];
  clipped.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : a.end.compareTo(b.end);
  });
  final merged = <TextHighlightRange>[clipped.first];
  for (final r in clipped.skip(1)) {
    final last = merged.last;
    if (r.start <= last.end) {
      if (r.end > last.end) {
        merged[merged.length - 1] = (start: last.start, end: r.end);
      }
    } else {
      merged.add(r);
    }
  }
  return merged;
}

/// [ranges] with [cut] removed; ranges straddling the cut are split.
List<TextHighlightRange> subtractHighlightRange(
  Iterable<TextHighlightRange> ranges,
  TextHighlightRange cut,
  int textLength,
) {
  final normalized = normalizeHighlightRanges(ranges, textLength);
  if (cut.end <= cut.start || normalized.isEmpty) return normalized;
  final out = <TextHighlightRange>[];
  for (final r in normalized) {
    if (cut.end <= r.start || cut.start >= r.end) {
      out.add(r);
      continue;
    }
    if (cut.start > r.start) out.add((start: r.start, end: cut.start));
    if (cut.end < r.end) out.add((start: cut.end, end: r.end));
  }
  return out;
}

/// True when any range intersects `[start, end)`.
bool highlightRangesOverlap(
  Iterable<TextHighlightRange> ranges,
  int start,
  int end,
) => ranges.any((r) => r.start < end && start < r.end);

/// True when `[start, end)` is fully covered by the union of [ranges]
/// (adjacency-merged, so coverage spanning two touching ranges counts).
bool highlightRangesFullyCover(
  Iterable<TextHighlightRange> ranges,
  int start,
  int end,
  int textLength,
) {
  if (end <= start) return false;
  return normalizeHighlightRanges(
    ranges,
    textLength,
  ).any((r) => r.start <= start && end <= r.end);
}

/// Inline spans for [data] honouring `**bold**` markers and painting
/// [ranges] (plain-text offsets) with [highlightColor]. Concatenating the
/// span texts reproduces [displayPlainText].
List<InlineSpan> highlightedInlineSpans(
  String data,
  TextStyle baseStyle,
  List<TextHighlightRange> ranges,
  Color highlightColor, {
  QuestionTextEmphasis emphasis = QuestionTextEmphasis.none,
}) {
  final segments = _emphasizedSegments(data, emphasis);
  final plainLength = segments.fold<int>(0, (sum, s) => sum + s.text.length);
  final normalized = normalizeHighlightRanges(ranges, plainLength);
  final spans = <InlineSpan>[];

  for (final seg in segments) {
    final segEnd = seg.start + seg.text.length;
    final cuts = <int>{seg.start, segEnd};
    for (final r in normalized) {
      if (r.end <= seg.start || r.start >= segEnd) continue;
      cuts
        ..add(r.start.clamp(seg.start, segEnd))
        ..add(r.end.clamp(seg.start, segEnd));
    }
    final sorted = cuts.toList()..sort();
    for (var i = 0; i < sorted.length - 1; i++) {
      final pieceStart = sorted[i];
      final pieceEnd = sorted[i + 1];
      if (pieceEnd <= pieceStart) continue;
      final highlighted = normalized.any(
        (r) => pieceStart >= r.start && pieceEnd <= r.end,
      );
      spans.add(
        TextSpan(
          text: seg.text.substring(
            pieceStart - seg.start,
            pieceEnd - seg.start,
          ),
          style: baseStyle.copyWith(
            fontWeight: seg.bold ? FontWeight.w700 : baseStyle.fontWeight,
            backgroundColor: highlighted
                ? highlightColor
                : baseStyle.backgroundColor,
            color: highlighted ? _highlightedTextColor : baseStyle.color,
          ),
        ),
      );
    }
  }
  if (spans.isEmpty) {
    spans.add(const TextSpan(text: ''));
  }
  return spans;
}

/// Inline spans for strings that use markdown-style `**bold**` (markers are not shown).
List<InlineSpan> doubleAsteriskBoldInlineSpans(
  String data,
  TextStyle baseStyle, {
  QuestionTextEmphasis emphasis = QuestionTextEmphasis.none,
}) {
  return highlightedInlineSpans(
    data,
    baseStyle,
    const [],
    defaultTextHighlightColor,
    emphasis: emphasis,
  );
}

/// Builds the minimal selection toolbar for [SelectableCopySearchText]:
/// [highlightItems] (Highlight / Remove highlight), the system Copy action
/// (when present), and [searchGoogleItem].
///
/// Filtering out the rest of `editableTextState.contextMenuButtonItems`
/// drops Share, Select all, and Android `ACTION_PROCESS_TEXT` entries
/// (Read aloud, Samsung Pass, Ask Gemini, Translate, …) so the toolbar
/// stays a single clean row with no overflow menu.
List<ContextMenuButtonItem> buildSelectionToolbarItems({
  required List<ContextMenuButtonItem> systemItems,
  required List<ContextMenuButtonItem> highlightItems,
  required ContextMenuButtonItem searchGoogleItem,
}) {
  final copyItems = [
    for (final item in systemItems)
      if (item.type == ContextMenuButtonType.copy) item,
  ];
  return [...highlightItems, ...copyItems, searchGoogleItem];
}

/// Question and explanation copy: selectable with Copy (system), Highlight
/// and Remove highlight (when the callbacks are provided), and Search Google
/// in the text selection toolbar. Persisted highlight [highlightRanges] are
/// painted behind the glyphs and survive for as long as the caller keeps
/// supplying them (see the text-highlights feature repository).
class SelectableCopySearchText extends StatelessWidget {
  const SelectableCopySearchText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.strutStyle,
    this.textDirection,
    this.textScaler,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.semanticsLabel,
    this.highlightRanges = const [],
    this.highlightColor = defaultTextHighlightColor,
    this.onHighlightSelected,
    this.onRemoveHighlightSelected,
    this.emphasis = QuestionTextEmphasis.quotes,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final StrutStyle? strutStyle;
  final TextDirection? textDirection;
  final TextScaler? textScaler;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final String? semanticsLabel;

  /// Persisted highlights to paint, in plain-text offsets (see
  /// [displayPlainText]). Empty by default.
  final List<TextHighlightRange> highlightRanges;
  final Color highlightColor;

  /// When non-null, a "Highlight" toolbar action appears for selections
  /// that are not already fully highlighted.
  final TextSelectionAction? onHighlightSelected;

  /// When non-null, a "Remove highlight" toolbar action appears for
  /// selections overlapping a persisted highlight.
  final TextSelectionAction? onRemoveHighlightSelected;

  /// Automatic bolding for quotes, labels, and verdicts. Defaults to
  /// [QuestionTextEmphasis.quotes] so stems and options pick up `'…'` / `"…"`.
  final QuestionTextEmphasis emphasis;

  Widget _contextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    final systemItems = editableTextState.contextMenuButtonItems;
    final sel = editableTextState.textEditingValue.selection;
    final plain = editableTextState.textEditingValue.text;
    final selected = sel.isValid && !sel.isCollapsed
        ? sel.textInside(plain).trim()
        : '';
    final highlightItems = <ContextMenuButtonItem>[];
    ContextMenuButtonItem? searchGoogleItem;
    if (selected.isNotEmpty) {
      final start = sel.start;
      final end = sel.end;
      final selectedText = sel.textInside(plain);

      void run(TextSelectionAction action) {
        ContextMenuController.removeAny();
        action(
          TextSelection(baseOffset: start, extentOffset: end),
          selectedText,
        );
      }

      if (onHighlightSelected != null &&
          !highlightRangesFullyCover(
            highlightRanges,
            start,
            end,
            plain.length,
          )) {
        highlightItems.add(
          ContextMenuButtonItem(
            label: context.l10n.highlightTextAction,
            onPressed: () => run(onHighlightSelected!),
          ),
        );
      }
      if (onRemoveHighlightSelected != null &&
          highlightRangesOverlap(highlightRanges, start, end)) {
        highlightItems.add(
          ContextMenuButtonItem(
            label: context.l10n.removeHighlightAction,
            onPressed: () => run(onRemoveHighlightSelected!),
          ),
        );
      }
      searchGoogleItem = ContextMenuButtonItem(
        label: 'Search Google',
        onPressed: () {
          ContextMenuController.removeAny();
          unawaited(_openGoogleSearch(selected));
        },
      );
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: searchGoogleItem == null
          ? const []
          : buildSelectionToolbarItems(
              systemItems: systemItems,
              highlightItems: highlightItems,
              searchGoogleItem: searchGoogleItem,
            ),
    );
  }

  static Future<void> _openGoogleSearch(String query) async {
    final uri = Uri.https('www.google.com', '/search', {'q': query});
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = style ?? DefaultTextStyle.of(context).style;
    return SelectableText.rich(
      TextSpan(
        style: effectiveStyle,
        children: highlightedInlineSpans(
          data,
          effectiveStyle,
          highlightRanges,
          highlightColor,
          emphasis: emphasis,
        ),
      ),
      strutStyle: strutStyle,
      textAlign: textAlign ?? TextAlign.start,
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: maxLines,
      textWidthBasis: textWidthBasis ?? TextWidthBasis.parent,
      textHeightBehavior: textHeightBehavior,
      semanticsLabel: semanticsLabel ?? displayPlainText(data),
      contextMenuBuilder: _contextMenuBuilder,
    );
  }
}
