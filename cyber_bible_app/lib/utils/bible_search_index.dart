/// Shared script selection and token generation for Bible search indexes.
///
/// The word index handles scripts that separate words with whitespace. A
/// second index stores adjacent Unicode-letter/number bigrams for scripts
/// where whitespace does not reliably mark word boundaries.
class BibleSearchIndex {
  BibleSearchIndex._();

  /// Token between searchable runs so phrase matching cannot bridge a break.
  static const String _runBoundaryToken = 'zzseparatorzz';

  /// Script names whose text commonly omits spaces between words.
  ///
  /// Both ISO 15924-style names and common language/script labels are included
  /// because Digital Bible Library metadata is not perfectly consistent.
  static const Set<String> _scriptsUsingBigrams = {
    'burmese',
    'chinese',
    'chinesesimplified',
    'chinesetraditional',
    'han',
    'hani',
    'hans',
    'hant',
    'hansimplifiedvariant',
    'hantraditionalvariant',
    'japanese',
    'jpan',
    'khmer',
    'khmr',
    'lao',
    'laoo',
    'myanmar',
    'myanmarburmese',
    'mymr',
    'simplifiedchinese',
    'simplifiedhan',
    'simplifiedhanvariant',
    'thai',
    'tibetan',
    'tibt',
    'traditionalchinese',
    'traditionalhan',
    'traditionalhanvariant',
  };

  /// Matches runs of Unicode letters, combining marks, and numbers.
  ///
  /// Punctuation and whitespace split runs so an index phrase cannot bridge
  /// across sentence boundaries or unrelated text.
  static final RegExp _searchableRun = RegExp(
    r'[\p{L}\p{M}\p{N}]+',
    unicode: true,
  );

  /// Matches code points that FTS5's `unicode61` tokenizer retains as tokens.
  static final RegExp _ftsSafeCodePoint = RegExp(
    r'^[\p{L}\p{N}]$',
    unicode: true,
  );

  /// Reports whether [script] should also receive an adjacent-bigram index.
  ///
  /// Unknown and word-delimited scripts continue to use the standard FTS5
  /// word index only.
  static bool usesBigramIndex(String script) {
    final normalized = script.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
    return _scriptsUsingBigrams.contains(normalized);
  }

  /// Produces ordered adjacent Unicode-code-point pairs from [text].
  ///
  /// Each pair represents one future FTS token. Returning an empty list for
  /// text shorter than two searchable code points lets callers enforce the
  /// two-character minimum without a table scan.
  static List<String> bigrams(String text) {
    final result = <String>[];
    for (final match in _searchableRun.allMatches(text)) {
      final codePoints = match.group(0)!.runes.toList();
      for (var index = 0; index + 1 < codePoints.length; index++) {
        result.add(
          String.fromCharCodes([codePoints[index], codePoints[index + 1]]),
        );
      }
    }
    return result;
  }

  /// Serializes [text]'s bigrams as FTS5 tokens with explicit run boundaries.
  ///
  /// Letter/number pairs remain readable Unicode tokens. Pairs containing
  /// combining marks use fixed-width base-36 encoding so FTS5 cannot discard
  /// them. A reserved token separates bigrams from different text runs, so
  /// phrase matching cannot treat characters across punctuation or whitespace
  /// as one contiguous substring. Index construction and query preparation
  /// must share this encoding.
  static String encodeBigrams(String text) {
    final encodedRuns = <String>[];
    for (final match in _searchableRun.allMatches(text)) {
      final codePoints = match.group(0)!.runes.toList();
      if (codePoints.length < 2) continue;

      final encodedRun = <String>[];
      for (var index = 0; index + 1 < codePoints.length; index++) {
        encodedRun.add(
          _encodeBigram([codePoints[index], codePoints[index + 1]]),
        );
      }
      encodedRuns.add(encodedRun.join(' '));
    }

    return encodedRuns.join(' $_runBoundaryToken ');
  }

  /// Encodes one adjacent code-point pair as a single FTS-safe token.
  static String _encodeBigram(List<int> codePoints) {
    if (codePoints.every(
      (codePoint) => _ftsSafeCodePoint.hasMatch(String.fromCharCode(codePoint)),
    )) {
      return String.fromCharCodes(codePoints);
    }
    return 'g${_encodeCodePoint(codePoints[0])}'
        '${_encodeCodePoint(codePoints[1])}';
  }

  /// Encodes one Unicode scalar value into four fixed-width base-36 digits.
  ///
  /// Four base-36 digits cover the full Unicode code-point range, and the
  /// leading `g` in each pair token ensures FTS5 sees one alphanumeric token.
  static String _encodeCodePoint(int codePoint) =>
      codePoint.toRadixString(36).padLeft(4, '0');
}
