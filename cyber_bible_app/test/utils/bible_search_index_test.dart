/// Tests script selection and Unicode bigram encoding for Bible search indexes.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:cyber_bible_app/utils/bible_search_index.dart';

/// Runs focused tests for script selection and Unicode bigram encoding.
void main() {
  group('BibleSearchIndex', () {
    // Checks the language/script labels that opt into bigram indexing.
    test('selects bigram indexing for supported no-space scripts', () {
      expect(BibleSearchIndex.usesBigramIndex('Han'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex('Hani'), isTrue);
      expect(
        BibleSearchIndex.usesBigramIndex('Han (Simplified variant)'),
        isTrue,
      );
      expect(
        BibleSearchIndex.usesBigramIndex('Han (Traditional variant)'),
        isTrue,
      );
      expect(BibleSearchIndex.usesBigramIndex('Chinese (Simplified)'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex('Japanese'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex('Myanmar'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex('Myanmar (Burmese)'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex('Mymr'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex('Khmr'), isTrue);
      expect(BibleSearchIndex.usesBigramIndex(' Thai '), isTrue);
    });

    // Ensures unknown and whitespace-delimited scripts keep using word FTS.
    test('leaves word-delimited and unknown scripts on the word index', () {
      expect(BibleSearchIndex.usesBigramIndex('Latin'), isFalse);
      expect(BibleSearchIndex.usesBigramIndex('Arabic'), isFalse);
      expect(BibleSearchIndex.usesBigramIndex(''), isFalse);
    });

    // Verifies ordered pairs stop at punctuation and whitespace boundaries.
    test('creates adjacent bigrams without crossing punctuation', () {
      expect(BibleSearchIndex.bigrams('星河草，木山'), ['星河', '河草', '木山']);
      final encodedBigrams = BibleSearchIndex.encodeBigrams('星河草木').split(' ');
      expect(encodedBigrams, hasLength(3));
      expect(encodedBigrams, ['星河', '河草', '草木']);
      expect(BibleSearchIndex.encodeBigrams('星河 草木').split(' '), [
        '星河',
        'zzseparatorzz',
        '草木',
      ]);
    });

    // Covers supplementary Unicode characters and combining-mark encoding.
    test('uses Unicode code points and keeps combining marks in a run', () {
      expect(BibleSearchIndex.bigrams('𠀀𠀁'), ['𠀀𠀁']);
      expect(BibleSearchIndex.bigrams('កា'), ['កា']);
      expect(
        BibleSearchIndex.encodeBigrams('កា'),
        matches(RegExp(r'^g[a-z0-9]{8}$')),
      );
    });

    // Confirms one-character searches cannot yield an index phrase.
    test(
      'returns no index tokens for fewer than two searchable code points',
      () {
        expect(BibleSearchIndex.bigrams('星'), isEmpty);
        expect(BibleSearchIndex.bigrams('， '), isEmpty);
      },
    );
  });
}
