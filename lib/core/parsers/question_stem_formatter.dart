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
  static final RegExp _lineStartNumbered = RegExp(r'^(\d{1,2})[.)]\s+');
  static final RegExp _lineStartAnyNumbered = RegExp(r'^(\d+)[.)]\s+');
  static final RegExp _brokenEndInline = RegExp(
    r'^(\d+[.)])\s+(\(?(\d{1,2})[.)])\s+(.+)$',
  );
  static final RegExp _brokenEndSolo = RegExp(r'^(\d+[.)])$');
  static final RegExp _sentenceEnd = RegExp(r'[:.?!।;]["\x27”’)\]]*$');
  static final RegExp _trailingAbbr = RegExp(
    r'\b(?:no|art|sec|cl|para|fig|vol|pt|ch|pp?|vs|approx|ca|c|st|cf|dr|mr|mrs|ms|rs|e\.g|i\.e|etc)\.$',
    caseSensitive: false,
  );
  static final RegExp _trailingInitial = RegExp(r'\b[A-Za-z]\.$');
  static final RegExp _sentenceBoundary = RegExp(r'[.!?।]["\x27”’)\]]*\s+');
  static final RegExp _endsWithQuestion = RegExp(r'\?["\x27”’)\]]*$');
  static final RegExp _sentenceStart = RegExp(r'^[A-Z\u0900-\u097F"\x27“‘(\[]');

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
    final repaired = repairSplitNumbers(stem);
    final tokens = _tokenize(repaired);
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

    if (!hasList) return _leadInOnly(repaired);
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

  /// No statement list: for a single-line multi-sentence prompt ending with
  /// `?`, render the context normally and bold only the final question. For a
  /// multi-line stem, the first line becomes an emphasized lead-in.
  static List<StemBlock>? _leadInOnly(String stem) {
    final lines = stem.trim().split('\n');
    final lead = lines.first.trim();
    final rest = lines.skip(1).join('\n').trim();
    if (lead.isEmpty) return null;
    if (rest.isEmpty) return _splitFinalQuestion(lead);
    return [StemParagraph(lead, emphasized: true), StemParagraph(rest)];
  }

  static List<StemBlock>? _splitFinalQuestion(String text) {
    if (!_endsWithQuestion.hasMatch(text)) return null;
    int? splitAt;
    for (final m in _sentenceBoundary.allMatches(text)) {
      final before = text.substring(0, m.end).trimRight();
      final after = text.substring(m.end).trimLeft();
      if (before.isEmpty || after.isEmpty) continue;
      if (_trailingAbbr.hasMatch(before) || _trailingInitial.hasMatch(before)) {
        continue;
      }
      if (!_sentenceStart.hasMatch(after)) continue;
      splitAt = m.end;
    }
    if (splitAt == null) return null;
    final context = text.substring(0, splitAt).trimRight();
    final question = text.substring(splitAt).trimLeft();
    if (context.isEmpty || question.isEmpty) return null;
    return [StemParagraph(context), StemParagraph(question, emphasized: true)];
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

  static bool _endsWithSentencePunct(String text) {
    final trimmed = text.trimRight();
    return _sentenceEnd.hasMatch(trimmed) && !_trailingAbbr.hasMatch(trimmed);
  }

  /// Repairs lines previously split before a sentence-ending number, both in
  /// numbered lists (`emerged in the year \n1962. 3. Unlike...`) and in prose
  /// (`Order (DPCO),\n2013. Which of the following...`).
  static String repairSplitNumbers(String stem) {
    final lines = stem.split('\n');
    final out = <String>[];
    int? expected;

    String nextNonEmpty(int from) {
      for (var j = from; j < lines.length; j++) {
        final s = lines[j].trim();
        if (s.isNotEmpty) return s;
      }
      return '';
    }

    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final stripped = raw.trim();
      if (stripped.isEmpty) {
        out.add('');
        continue;
      }

      if (out.isNotEmpty) {
        var prevIdx = out.length - 1;
        while (prevIdx >= 0 && out[prevIdx].trim().isEmpty) {
          prevIdx--;
        }
        if (prevIdx >= 0 && !_endsWithSentencePunct(out[prevIdx])) {
          if (expected != null) {
            final inline = _brokenEndInline.firstMatch(stripped);
            if (inline != null && int.parse(inline.group(3)!) == expected) {
              out[prevIdx] = '${out[prevIdx].trimRight()} ${inline.group(1)!}';
              out.removeRange(prevIdx + 1, out.length);
              out.add('${inline.group(2)!} ${inline.group(4)!.trim()}');
              expected = expected + 1;
              continue;
            }
          }
          final solo = _brokenEndSolo.firstMatch(stripped);
          if (solo != null) {
            final next = _lineStartNumbered.firstMatch(nextNonEmpty(i + 1));
            if (expected == null ||
                next == null ||
                int.parse(next.group(1)!) == expected) {
              out[prevIdx] = '${out[prevIdx].trimRight()} ${solo.group(1)!}';
              out.removeRange(prevIdx + 1, out.length);
              continue;
            }
          }
          final prose = _lineStartAnyNumbered.firstMatch(stripped);
          if (prose != null) {
            final digits = prose.group(1)!;
            final n = int.parse(digits);
            final next = _lineStartNumbered.firstMatch(nextNonEmpty(i + 1));
            final startsSeq = next != null && int.parse(next.group(1)!) == n + 1;
            final isProseBreak = expected != null
                ? digits.length >= 3
                : !startsSeq;
            if (isProseBreak) {
              out[prevIdx] = '${out[prevIdx].trimRight()} $stripped';
              out.removeRange(prevIdx + 1, out.length);
              continue;
            }
          }
        }
      }

      out.add(raw);
      final start = _lineStartNumbered.firstMatch(stripped);
      if (start != null) {
        final n = int.parse(start.group(1)!);
        if (expected != null && n == expected) {
          expected = n + 1;
        } else if (n == 1) {
          expected = 2;
        } else {
          expected = null;
        }
      } else {
        expected = null;
      }
    }

    return out.join('\n');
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
