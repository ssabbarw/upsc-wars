/// Extra bold ranges for question stems, options, and explanations.
///
/// Offsets are in *plain* text (after display cleanup and `**bold**` markers
/// are stripped), so they can be applied on top of existing markdown-style
/// bold without changing the displayed characters.
enum QuestionTextEmphasis {
  /// No automatic emphasis.
  none,

  /// Quoted phrases in `'…'` / `"…"` (and curly equivalents).
  quotes,

  /// Explanation body: quotes, statement/option labels, and correct/incorrect.
  explanation,

  /// Elimination steps: [explanation] plus line-start numbers and lead-ins
  /// such as `Evaluate Statement 1` or `Eliminate (a)`.
  elimination,
}

/// Inclusive-exclusive ranges `[start, end)` to render bold.
List<({int start, int end})> questionEmphasisRanges(
  String plain,
  QuestionTextEmphasis mode,
) {
  if (mode == QuestionTextEmphasis.none || plain.isEmpty) return const [];

  final ranges = <({int start, int end})>[];
  _addQuoteRanges(plain, ranges);

  if (mode == QuestionTextEmphasis.explanation ||
      mode == QuestionTextEmphasis.elimination) {
    _addMatches(plain, _analysisLead, ranges);
    _addMatches(plain, _statementLabel, ranges);
    _addMatches(plain, _optionLabel, ranges);
    _addMatches(plain, _hindiStatementLabel, ranges);
    _addMatches(plain, _hindiOptionLabel, ranges);
    _addMatches(plain, _bareOption, ranges);
    _addMatches(plain, _verdict, ranges);
    _addHindiVerdicts(plain, ranges);
  }

  if (mode == QuestionTextEmphasis.elimination) {
    _addEliminationLeads(plain, ranges);
  }

  if (mode == QuestionTextEmphasis.explanation ||
      mode == QuestionTextEmphasis.elimination) {
    _addSectionTitles(plain, ranges);
  }

  return _mergeRanges(ranges, plain.length);
}

/// Cleans broken `**` markers and turns markdown `- ` / `* ` lists into `•`.
///
/// Safe to call on already-clean text. Used before bold parsing so display,
/// copy, and highlight offsets all see the same characters.
String normalizeQuestionDisplayText(String data) {
  if (data.isEmpty) return data;
  return _convertMarkdownBullets(_repairBoldMarkers(data));
}

final _doubleQuoted = RegExp(r'''["“]([^"”\n]{1,160})["”]''');
final _singleQuoted = RegExp(
  r'''(?<![A-Za-z0-9])['‘]([^'’\n]{1,120})['’](?![A-Za-z0-9])''',
);

final _analysisLead = RegExp(
  r'^[ \t]*'
  r'(?:[•\-\.][ \t]+)?'
  r'(?:Statements?|Options?|Pairs?|कथन|विकल्प)'
  r'[\s-]*\(?[IVXivx0-9A-Da-d]+\)?'
  r'(?:\s*(?:and|or|,|&|और)\s*\(?[IVXivx0-9A-Da-d]+\)?)*'
  r'(?:\s*[—–\-:]\s*(?:NOT\s+)?(?:Correct|Incorrect|सही|गलत))?'
  r':?',
  caseSensitive: false,
  multiLine: true,
);

final _statementLabel = RegExp(
  r'\b(?:Statements?|Pairs?)[\s-]+(?:[IVX]+|\d+)'
  r'(?:\s*(?:,|and|or|&)\s+(?:[IVX]+|\d+))*\b',
  caseSensitive: false,
);

final _optionLabel = RegExp(
  r'\bOptions?\s*\(?[A-D]\)?'
  r'(?:\s*(?:,|and|or|&)\s*\(?[A-D]\)?)*',
  caseSensitive: false,
);

final _hindiStatementLabel = RegExp(
  r'कथन[\s-]*(?:[IVX]+|\d+)(?:\s*(?:और|,)\s*(?:[IVX]+|\d+))*',
);

final _hindiOptionLabel = RegExp(r'विकल्प\s*\(?[A-Da-d]\)?');

final _bareOption = RegExp(r'\([a-dA-D]\)');

final _verdict = RegExp(r'\b(?:incorrect|correct)\b', caseSensitive: false);

final _hindiVerdict = RegExp(r'सही|गलत');

final _elimBullet = RegExp(
  r'^[ \t]*(?:[•\-\.]|\d+[.)])[ \t]+',
  multiLine: true,
);

final _elimAction = RegExp(
  r'^[ \t]*(?:(?:[•\-\.]|\d+[.)])[ \t]+)?'
  r'(?:'
  r'(?:Eliminate|Evaluate|Confirm|Retain|Reject|Identify)'
  r'(?:\s+(?:Options?|Statements?|Pairs?|Stages?))?'
  r'(?:\s*\(?[A-Za-z0-9]+\)?)?'
  r'(?:\s*(?:and|or|,|&)\s*\(?[A-Za-z0-9]+\)?)*'
  r'|'
  r'[A-Da-d]\s*:'
  r'|'
  r'(?:कथन|कथनों)[\s-]*(?:[IVX]+|\d+)'
  r'(?:\s*(?:और|,)\s*(?:[IVX]+|\d+))*'
  r'\s*का\s*मूल्यांकन\s*करें\s*[:：—–-]?'
  r'|'
  r'विकल्प\s*\(?[A-Da-d]\)?\s*को\s*(?:हटाएं|हटाएँ|हटा दें|रखें)\s*[:：—–-]?'
  r'|'
  r'(?:कथन|विकल्प)[^\n:：]{0,48}[:：]'
  r')',
  caseSensitive: false,
  multiLine: true,
);

void _addQuoteRanges(String plain, List<({int start, int end})> ranges) {
  for (final re in [_doubleQuoted, _singleQuoted]) {
    for (final m in re.allMatches(plain)) {
      ranges.add((start: m.start, end: m.end));
    }
  }
}

void _addMatches(String plain, RegExp re, List<({int start, int end})> ranges) {
  for (final m in re.allMatches(plain)) {
    if (m.end > m.start) ranges.add((start: m.start, end: m.end));
  }
}

void _addHindiVerdicts(String plain, List<({int start, int end})> ranges) {
  for (final m in _hindiVerdict.allMatches(plain)) {
    final before = m.start == 0 ? '' : plain[m.start - 1];
    final after = m.end >= plain.length ? '' : plain[m.end];
    if (_isDevanagari(before) || _isDevanagari(after)) continue;
    ranges.add((start: m.start, end: m.end));
  }
}

void _addEliminationLeads(String plain, List<({int start, int end})> ranges) {
  _addMatches(plain, _elimBullet, ranges);
  _addMatches(plain, _elimAction, ranges);
}

void _addSectionTitles(String plain, List<({int start, int end})> ranges) {
  var offset = 0;
  for (final line in plain.split('\n')) {
    final title = _sectionTitleRange(line);
    if (title != null) {
      ranges.add((start: offset + title.start, end: offset + title.end));
    }
    offset += line.length + 1;
  }
}

({int start, int end})? _sectionTitleRange(String line) {
  final trimmed = line.trim();
  if (trimmed.length < 3 || trimmed.length > 72) return null;
  if (RegExp(r'[.?!।]$').hasMatch(trimmed)) return null;
  if (RegExp(
    r'^(?:[•\-\d]|Statement|Option|Pair|Evaluate|Eliminate|Confirm|'
    r'कथन|विकल्प)',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return null;
  }

  final colon = trimmed.endsWith(':') || trimmed.endsWith('：');
  final words = trimmed.split(RegExp(r'\s+'));
  if (!colon) {
    if (words.length > 8 || trimmed.contains(',')) return null;
    if (words.length == 1 && trimmed.length < 4) return null;
    if (!RegExp(r'^[A-Z\u0900-\u097F]').hasMatch(trimmed)) return null;
  }

  final start = line.indexOf(trimmed);
  if (start < 0) return null;
  return (start: start, end: start + trimmed.length);
}

String _repairBoldMarkers(String data) {
  final out = StringBuffer();
  var i = 0;
  while (i < data.length) {
    final open = data.indexOf('**', i);
    if (open < 0) {
      out.write(data.substring(i));
      break;
    }
    out.write(data.substring(i, open));
    final close = data.indexOf('**', open + 2);
    if (close < 0) {
      out.write(data.substring(open + 2));
      break;
    }
    final inner = data.substring(open + 2, close).trim();
    if (inner.isNotEmpty) {
      out.write('**');
      out.write(inner);
      out.write('**');
    }
    i = close + 2;
    if (inner.isNotEmpty &&
        i < data.length &&
        _needsSpaceAfterBold(data.codeUnitAt(i))) {
      out.write(' ');
    }
  }
  return out.toString();
}

bool _needsSpaceAfterBold(int code) {
  final ch = String.fromCharCode(code);
  return RegExp(r'[A-Za-z0-9\u0900-\u097F]').hasMatch(ch);
}

String _convertMarkdownBullets(String data) {
  return data
      .split('\n')
      .map((line) {
        final soup = RegExp(r'^([ \t]*)\*\*-\s*\*\*\s*');
        final hyphen = RegExp(r'^([ \t]*)-\s+');
        final star = RegExp(r'^([ \t]*)\*(?!\*)\s+');
        for (final re in [soup, hyphen, star]) {
          final m = re.firstMatch(line);
          if (m != null) {
            return '${m.group(1)}• ${line.substring(m.end)}';
          }
        }
        return line;
      })
      .join('\n');
}

bool _isDevanagari(String ch) {
  if (ch.isEmpty) return false;
  final c = ch.codeUnitAt(0);
  return c >= 0x0900 && c <= 0x097F;
}

List<({int start, int end})> _mergeRanges(
  List<({int start, int end})> ranges,
  int textLength,
) {
  if (ranges.isEmpty || textLength <= 0) return const [];
  final clipped = <({int start, int end})>[
    for (final r in ranges)
      if (r.end > 0 && r.start < textLength)
        (start: r.start.clamp(0, textLength), end: r.end.clamp(0, textLength)),
  ]..removeWhere((r) => r.end <= r.start);
  if (clipped.isEmpty) return const [];
  clipped.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : a.end.compareTo(b.end);
  });
  final merged = <({int start, int end})>[clipped.first];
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
