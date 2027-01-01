class ParsedQuestionDisplayText {
  const ParsedQuestionDisplayText({
    required this.stem,
    required this.optionA,
    required this.optionB,
    required this.optionC,
    required this.optionD,
  });

  final String stem;
  final String optionA;
  final String optionB;
  final String optionC;
  final String optionD;
}

abstract final class QuestionDisplayTextParser {
  QuestionDisplayTextParser._();

  static final RegExp _marker = RegExp(
    r'^\s*[\(\[]([a-dA-D])[\)\]]\s+',
    multiLine: true,
  );
  static final RegExp _fallbackMarker = RegExp(
    r'(?:^|(?<=[\s*]))[\(\[]([a-dA-D])[\)\]]\s+',
  );
  static final RegExp _emptyMarkerLine = RegExp(
    r'^[ \t]*[\(\[]([a-dA-D])[\)\]][ \t]*$',
    multiLine: true,
  );
  static final RegExp _placeholderMarkerLine = RegExp(
    r'^[ \t]*[\(\[]([a-dA-D])[\)\]][ \t]+Option[ \t]+[A-D][ \t]*$',
    caseSensitive: false,
    multiLine: true,
  );
  static final RegExp _placeholderValue = RegExp(
    r'^Option[ \t]+[A-D]$',
    caseSensitive: false,
  );
  static final RegExp _inlineB = RegExp(r'[\s*][\(\[]b[\)\]]\s+', caseSensitive: false);
  static final RegExp _inlineD = RegExp(r'[\s*][\(\[]d[\)\]]\s+', caseSensitive: false);

  static ParsedQuestionDisplayText parse(String raw) {
    final primary = _parseMatches(raw, _marker.allMatches(raw).toList());
    if (primary != null) return primary;

    final fallback = _parseOrderedFallback(raw, stripPlaceholders: true);
    if (fallback != null) return fallback;

    return ParsedQuestionDisplayText(
      stem: raw.trim(),
      optionA: '',
      optionB: '',
      optionC: '',
      optionD: '',
    );
  }

  static ParsedQuestionDisplayText? _parseMatches(
    String raw,
    List<RegExpMatch> matches,
  ) {
    if (matches.length < 4) return null;

    final ordered = <String, String>{};
    final firstStart = matches.first.start;
    final stem = raw.substring(0, firstStart).trim();

    for (var i = 0; i < matches.length; i++) {
      final current = matches[i];
      final key = (current.group(1) ?? '').toLowerCase();
      final valueStart = current.end;
      final valueEnd = i + 1 < matches.length
          ? matches[i + 1].start
          : raw.length;
      if (!ordered.containsKey(key)) {
        ordered[key] = raw.substring(valueStart, valueEnd).trim();
      }
    }

    final a = ordered['a'] ?? '';
    final b = ordered['b'] ?? '';
    final c = ordered['c'] ?? '';
    final d = ordered['d'] ?? '';
    if (a.isEmpty || b.isEmpty || c.isEmpty || d.isEmpty) {
      return null;
    }
    // Reject corrupted rows where inline `(b)`/`(d)` leaked into (a)/(c) and
    // dummy `Option B` / `Option D` placeholder text fills (b)/(d).
    final hasPlaceholderWithInline =
        (_placeholderValue.hasMatch(b) && _inlineB.hasMatch(a)) ||
        (_placeholderValue.hasMatch(d) && _inlineD.hasMatch(c));
    if (hasPlaceholderWithInline) {
      return null;
    }

    return ParsedQuestionDisplayText(
      stem: stem.isEmpty ? raw.trim() : stem,
      optionA: a,
      optionB: b,
      optionC: c,
      optionD: d,
    );
  }

  /// Fallback when options are inline on one line, in 2-column pairs, preceded
  /// by `**` (e.g. `**(a) ...`), or followed by stray empty / `Option X`
  /// placeholder lines. Scans from the last `(a)` where ordered `(b)(c)(d)`
  /// follow with non-empty values, so inline `(a)` mentions in the stem aren't
  /// split.
  static ParsedQuestionDisplayText? _parseOrderedFallback(
    String raw, {
    bool stripPlaceholders = false,
  }) {
    var cleaned = raw.replaceAll(_emptyMarkerLine, '');
    if (stripPlaceholders &&
        (_inlineB.hasMatch(cleaned) || _inlineD.hasMatch(cleaned))) {
      cleaned = cleaned.replaceAll(_placeholderMarkerLine, '');
    }
    final matches = _fallbackMarker.allMatches(cleaned).toList();
    if (matches.length < 4) return null;

    const wantOrder = ['b', 'c', 'd'];
    for (var ai = matches.length - 1; ai >= 0; ai--) {
      if ((matches[ai].group(1) ?? '').toLowerCase() != 'a') continue;
      final seq = <RegExpMatch>[matches[ai]];
      var searchFrom = ai + 1;
      for (final want in wantOrder) {
        RegExpMatch? next;
        for (var j = searchFrom; j < matches.length; j++) {
          final cand = matches[j];
          if (cand.start >= seq.last.end &&
              (cand.group(1) ?? '').toLowerCase() == want) {
            next = cand;
            searchFrom = j + 1;
            break;
          }
        }
        if (next == null) break;
        seq.add(next);
      }
      if (seq.length != 4) continue;

      final values = <String>[];
      var valid = true;
      for (var i = 0; i < 4; i++) {
        final end = i + 1 < 4 ? seq[i + 1].start : cleaned.length;
        final v = cleaned.substring(seq[i].end, end).trim();
        if (v.isEmpty) {
          valid = false;
          break;
        }
        values.add(v);
      }
      if (!valid) continue;

      final stem = cleaned.substring(0, seq.first.start).trim();
      return ParsedQuestionDisplayText(
        stem: stem.isEmpty ? raw.trim() : stem,
        optionA: values[0],
        optionB: values[1],
        optionC: values[2],
        optionD: values[3],
      );
    }
    return null;
  }

  /// Returns only the question stem when [hasSeparateOptions] is true and
  /// inline `(a)…(d)` markers are present in [raw].
  static String stemOnly(String raw, {required bool hasSeparateOptions}) {
    final text = raw.trim();
    if (text.isEmpty || !hasSeparateOptions) return text;

    final parsed = parse(text);
    if (parsed.stem.isNotEmpty && parsed.stem != text) {
      return parsed.stem;
    }

    final inline = RegExp(r'\s*[\(\[]([aA])[\)\]]\s+');
    final match = inline.firstMatch(text);
    if (match != null) {
      return text.substring(0, match.start).trim();
    }
    return text;
  }
}
