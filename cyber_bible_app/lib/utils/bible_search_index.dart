/// Shared script selection and token generation for Bible search indexes.
///
/// The word index handles scripts that separate words with whitespace. A
/// second index stores adjacent Unicode-letter/number bigrams for scripts
/// where whitespace does not reliably mark word boundaries.
class BibleSearchIndex {
  BibleSearchIndex._();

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

  /// Serializes [text]'s bigrams as whitespace-separated FTS5 tokens.
  ///
  /// Letter/number pairs remain readable Unicode tokens. Pairs containing
  /// combining marks use fixed-width base-36 encoding so FTS5 cannot discard
  /// them. Index construction and query preparation must share this encoding.
  static String encodeBigrams(String text) => bigrams(text)
      .map((bigram) {
        final codePoints = bigram.runes.toList();
        if (codePoints.every(
          (codePoint) =>
              _ftsSafeCodePoint.hasMatch(String.fromCharCode(codePoint)),
        )) {
          return bigram;
        }
        return 'g${_encodeCodePoint(codePoints[0])}'
            '${_encodeCodePoint(codePoints[1])}';
      })
      .join(' ');

  /// Encodes one Unicode scalar value into four fixed-width base-36 digits.
  ///
  /// Four base-36 digits cover the full Unicode code-point range, and the
  /// leading `g` in each pair token ensures FTS5 sees one alphanumeric token.
  static String _encodeCodePoint(int codePoint) =>
      codePoint.toRadixString(36).padLeft(4, '0');
}
