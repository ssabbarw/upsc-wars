/// Splits a question stem into lead-in paragraphs and statement lists so it can
/// be laid out with hanging indents (see `QuestionStemText`).
sealed class StemBlock {
  const StemBlock();
}

class StemParagraph extends StemBlock {
  const StemParagraph(this.text, {this.emphasized = false});
  final String text;

  /// The opening line, or the closing prompt after the last statement list
  /// (e.g. "Which of the statements given above is/are correct?").
  final bool emphasized;
}

class StemListItem {
  const StemListItem({required this.label, required this.text});

  /// `1.`, `II.`, `(iii)`, or `Statement I` for [StemListStyle.statement].
  final String label;
  final String text;
}

enum StemListStyle { numeric, roman, statement }

class StemList extends StemBlock {
  const StemList(this.style, this.items);
  final StemListStyle style;
  final List<StemListItem> items;
}

abstract final class QuestionStemFormatter {
  QuestionStemFormatter._();

  static final RegExp _statement = RegExp(
    r'^(?:\*\*)?((?:Statement|कथन)[\s-]*([IVX]+|\d+))(?:\*\*)?\s*[:：.\-–—]?\s*(?:\*\*)?\s*(.*)$',
  );
  static final RegExp _roman = RegExp(r'^(\(?([ivx]+|[IVX]+)[.)])\s+(.+)$');
  static final RegExp _numeric = RegExp(r'^(\(?(\d{1,2})[.)])\s+(.+)$');

  /// True when [stem] is a short single-block prompt (no table, no statement
  /// list / multi-line lead-in, and under 220 characters) — better shown in a
  /// centered single column than a wide two-column split.
  static bool isShortStem(String stem, {bool hasTable = false}) {
    if (hasTable) return false;
    final trimmed = stem.trim();
    if (trimmed.length > 220) return false;
    return format(trimmed) == null;
  }

  /// Returns null when [stem] is a single line with no statement list, in
  /// which case it should be rendered as-is.
  static List<StemBlock>? format(String stem) {
    final tokens = _tokenize(stem);
    final blocks = <StemBlock>[];
    final paragraph = <String>[];
    _ListBuilder? list;
    var hasList = false;

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(StemParagraph(paragraph.join('\n')));
      paragraph.clear();
    }

    void closeList() {
      final l = list;
      list = null;
      if (l == null) return;
      if (l.items.length >= 2) {
        flushParagraph();
        blocks.add(StemList(l.style, List.unmodifiable(l.items)));
        hasList = true;
      } else {
        paragraph.addAll(l.rawLines);
      }
    }

    for (final t in tokens) {
      switch (t) {
        case _Blank():
          if (list == null) flushParagraph();
        case _Text(:final line):
          final l = list;
          if (l != null && l.items.last.text.isEmpty) {
            l.fillLast(line);
          } else {
            closeList();
            paragraph.add(line);
          }
        case _Item():
          final l = list;
          if (l != null && l.style == t.style && t.ordinal == l.nextOrdinal) {
            l.add(t);
          } else if (t.ordinal == 1) {
            closeList();
            flushParagraph();
            list = _ListBuilder(t);
          } else {
            closeList();
            paragraph.add(t.raw);
          }
      }
    }
    closeList();
    flushParagraph();

    if (!hasList) return _leadInOnly(stem);
    final first = blocks.first;
    if (first is StemParagraph) {
      blocks[0] = StemParagraph(first.text, emphasized: true);
    }
    final lastListIndex = blocks.lastIndexWhere((b) => b is StemList);
    for (var i = lastListIndex + 1; i < blocks.length; i++) {
      final b = blocks[i];
      if (b is StemParagraph) {
        blocks[i] = StemParagraph(b.text, emphasized: true);
      }
    }
    return blocks;
  }

  /// No statement list: the first line becomes an emphasized lead-in when
  /// more text follows it.
  static List<StemBlock>? _leadInOnly(String stem) {
    final lines = stem.trim().split('\n');
    final lead = lines.first.trim();
    final rest = lines.skip(1).join('\n').trim();
    if (lead.isEmpty || rest.isEmpty) return null;
    return [StemParagraph(lead, emphasized: true), StemParagraph(rest)];
  }

  static List<_Token> _tokenize(String stem) {
    final tokens = <_Token>[];
    for (final rawLine in stem.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        tokens.add(const _Blank());
        continue;
      }
      final st = _statement.firstMatch(line);
      if (st != null) {
        final ordinal = _ordinal(st.group(2)!);
        if (ordinal != null) {
          tokens.add(
            _Item(
              style: StemListStyle.statement,
              label: st.group(1)!,
              ordinal: ordinal,
              text: _stripBoldEdges(st.group(3)!.trim()),
              raw: line,
            ),
          );
          continue;
        }
      }
      final ro = _roman.firstMatch(line);
      if (ro != null) {
        final ordinal = _romanValue(ro.group(2)!);
        if (ordinal != null) {
          tokens.addAll(
            _splitInlineRoman(ro.group(1)!, ordinal, ro.group(3)!, line),
          );
          continue;
        }
      }
      final nu = _numeric.firstMatch(line);
      if (nu != null) {
        tokens.add(
          _Item(
            style: StemListStyle.numeric,
            label: nu.group(1)!,
            ordinal: int.parse(nu.group(2)!),
            text: nu.group(3)!.trim(),
            raw: line,
          ),
        );
        continue;
      }
      tokens.add(_Text(line));
    }
    return tokens;
  }

  /// `I. Bonds II. Hedge Funds` → two items, when the inline numeral is the
  /// next one in sequence.
  static List<_Item> _splitInlineRoman(
    String label,
    int ordinal,
    String rest,
    String raw,
  ) {
    final items = <_Item>[];
    var curLabel = label;
    var curOrdinal = ordinal;
    var curRest = rest;
    final upper = label.toUpperCase() == label;
    while (true) {
      final next = _toRoman(curOrdinal + 1);
      final nextNumeral = upper ? next : next.toLowerCase();
      final m = RegExp(
        '\\s+(\\(?${RegExp.escape(nextNumeral)}[.)])\\s+',
      ).firstMatch(curRest);
      if (m == null) break;
      items.add(
        _Item(
          style: StemListStyle.roman,
          label: curLabel,
          ordinal: curOrdinal,
          text: curRest.substring(0, m.start).trim(),
          raw: raw,
        ),
      );
      curLabel = m.group(1)!;
      curOrdinal += 1;
      curRest = curRest.substring(m.end);
    }
    items.add(
      _Item(
        style: StemListStyle.roman,
        label: curLabel,
        ordinal: curOrdinal,
        text: curRest.trim(),
        raw: items.isEmpty ? raw : curRest.trim(),
      ),
    );
    return items;
  }

  static String _stripBoldEdges(String s) {
    var out = s;
    if (out.startsWith('**')) out = out.substring(2);
    if (out.endsWith('**') &&
        !out.substring(0, out.length - 2).contains('**')) {
      out = out.substring(0, out.length - 2);
    }
    return out.trim();
  }

  static int? _ordinal(String s) => int.tryParse(s) ?? _romanValue(s);

  static const _romanTable = [
    'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', //
    'XI', 'XII',
  ];

  static int? _romanValue(String s) {
    final i = _romanTable.indexOf(s.toUpperCase());
    return i < 0 ? null : i + 1;
  }

  static String _toRoman(int n) =>
      n >= 1 && n <= _romanTable.length ? _romanTable[n - 1] : '';
}

sealed class _Token {
  const _Token();
}

class _Blank extends _Token {
  const _Blank();
}

class _Text extends _Token {
  const _Text(this.line);
  final String line;
}

class _Item extends _Token {
  const _Item({
    required this.style,
    required this.label,
    required this.ordinal,
    required this.text,
    required this.raw,
  });
  final StemListStyle style;
  final String label;
  final int ordinal;
  final String text;
  final String raw;
}

class _ListBuilder {
  _ListBuilder(_Item first) : style = first.style {
    add(first);
  }

  final StemListStyle style;
  final List<StemListItem> items = [];
  final List<String> rawLines = [];
  int nextOrdinal = 1;

  void add(_Item t) {
    items.add(StemListItem(label: t.label, text: t.text));
    if (rawLines.isEmpty || rawLines.last != t.raw) rawLines.add(t.raw);
    nextOrdinal = t.ordinal + 1;
  }

  void fillLast(String line) {
    final last = items.removeLast();
    items.add(StemListItem(label: last.label, text: line));
    rawLines.add(line);
  }
}
