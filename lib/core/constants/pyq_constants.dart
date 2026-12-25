/// Previous-year questions (PYQ) packs and session tagging.
abstract final class PyqConstants {
  PyqConstants._();

  static const int questionsPerPack = 25;

  static String subjectSlugForYear(String year) => 'upsc_pyq_$year';

  /// Stored on [Sessions.topic] to identify which 25-Q block was attempted.
  static String packTopic(int zeroBasedPackIndex) =>
      'pyq_25:$zeroBasedPackIndex';

  static final _packTopic = RegExp(r'^pyq_25:(\d+)$');

  /// Zero-based pack index encoded in [packTopic], or null if [topic] is not a pack key.
  static int? packIndexFromTopic(String? topic) {
    final raw = topic?.trim() ?? '';
    if (raw.isEmpty) return null;
    final match = _packTopic.firstMatch(raw);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }
}
