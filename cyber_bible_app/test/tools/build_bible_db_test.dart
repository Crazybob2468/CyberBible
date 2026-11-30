/// Tests database writing for the offline USFX Bible build tool.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:cyber_bible_app/models/bible_info.dart';
import 'package:cyber_bible_app/models/bible_schema.dart';
import 'package:cyber_bible_app/models/book.dart';
import 'package:cyber_bible_app/models/chapter.dart';
import 'package:cyber_bible_app/utils/bible_search_index.dart';
import 'package:cyber_bible_app/utils/usfx_utils.dart';
import '../../tools/build_bible_db.dart' as builder;

void main() {
  test(
    'writes footnotes separately without adding them to searchable text',
    () {
      final temporaryDirectory = Directory.systemTemp.createTempSync(
        'cyber_bible_db_test_',
      );
      final databasePath = '${temporaryDirectory.path}/test.db';
      const chapterUsfx =
          '<p><v id="1"/>Canonical text'
          '<f caller="+"><fr>1:1</fr><ft>Editorial note.</ft></f><ve/></p>';
      final result = builder.ParseResult(
        bibleInfo: const BibleInfo(
          id: 'test',
          name: 'Test Bible',
          nameLocal: 'Test Bible',
          abbreviation: 'TST',
          languageCode: 'eng',
          languageName: 'English',
        ),
        books: const [
          Book(
            code: 'GEN',
            sortOrder: 0,
            nameShort: 'Genesis',
            nameLong: 'Genesis',
            abbreviation: 'Gen',
            testament: Testament.ot,
            chapterCount: 1,
          ),
        ],
        chapters: const [
          Chapter(bookCode: 'GEN', number: 1, contentUsfx: chapterUsfx),
        ],
        footnotes: extractFootnotes('GEN', 1, chapterUsfx),
        verses: extractVerses('GEN', 1, chapterUsfx),
      );

      try {
        builder.writeSqlite(result, databasePath);
        final database = sqlite3.open(databasePath, mode: OpenMode.readOnly);
        try {
          expect(
            database
                .select('SELECT COUNT(*) AS count FROM footnotes')
                .single['count'],
            1,
          );
          expect(
            database
                .select(
                  "SELECT COUNT(*) AS count FROM verses_fts "
                  "WHERE verses_fts MATCH 'Canonical'",
                )
                .single['count'],
            1,
          );
          expect(
            database
                .select(
                  "SELECT COUNT(*) AS count FROM verses_fts "
                  "WHERE verses_fts MATCH 'Editorial'",
                )
                .single['count'],
            0,
          );
          expect(
            database.select('PRAGMA user_version').single['user_version'],
            BibleSchema.version,
          );
        } finally {
          database.close();
        }
      } finally {
        temporaryDirectory.deleteSync(recursive: true);
      }
    },
  );

  // Verifies fresh-build search tokens are ordered and exclude footnotes.
  test('builds ordered bigrams only for canonical verse text', () {
    final temporaryDirectory = Directory.systemTemp.createTempSync(
      'cyber_bible_db_bigram_test_',
    );
    final databasePath = '${temporaryDirectory.path}/test.db';
    const chapterUsfx =
        '<p><v id="1"/>星河，河草<ve/>'
        '<v id="2"/>星河 河草<ve/>'
        '<v id="3"/>星河草<ve/>'
        '<v id="4"/>星河草木山川'
        '<f caller="a"><fr>1:4</fr><ft>脚注内容</ft></f><ve/></p>';
    final result = builder.ParseResult(
      bibleInfo: const BibleInfo(
        id: 'test-han',
        name: 'Test Han Bible',
        nameLocal: 'Test Han Bible',
        abbreviation: 'THB',
        languageCode: 'zho',
        languageName: 'Chinese',
        script: 'Han',
      ),
      books: const [
        Book(
          code: 'GEN',
          sortOrder: 0,
          nameShort: 'Genesis',
          nameLong: 'Genesis',
          abbreviation: 'Gen',
          testament: Testament.ot,
          chapterCount: 1,
        ),
      ],
      chapters: const [
        Chapter(bookCode: 'GEN', number: 1, contentUsfx: chapterUsfx),
      ],
      footnotes: extractFootnotes('GEN', 1, chapterUsfx),
      verses: extractVerses('GEN', 1, chapterUsfx),
    );

    try {
      builder.writeSqlite(result, databasePath);
      final database = sqlite3.open(databasePath, mode: OpenMode.readOnly);
      try {
        final matchingRows = database.select(
          'SELECT rowid FROM verses_ngram_fts '
          'WHERE verses_ngram_fts MATCH ?',
          ['"${BibleSearchIndex.encodeBigrams('河草木')}"'],
        );
        expect(matchingRows, hasLength(1));
        final contiguousMatches = database.select(
          'SELECT verses.verse FROM verses_ngram_fts '
          'JOIN verses ON verses.rowid = verses_ngram_fts.rowid '
          'WHERE verses_ngram_fts MATCH ? '
          'ORDER BY verses.verse',
          ['"${BibleSearchIndex.encodeBigrams('星河草')}"'],
        );
        expect(contiguousMatches.map((row) => row['verse']).toList(), [
          '3',
          '4',
        ]);
        final nonContiguousRows = database.select(
          'SELECT rowid FROM verses_ngram_fts '
          'WHERE verses_ngram_fts MATCH ?',
          ['"${BibleSearchIndex.encodeBigrams('河木')}"'],
        );
        expect(nonContiguousRows, isEmpty);
        expect(
          database
              .select(
                "SELECT COUNT(*) AS count FROM verses_ngram_fts "
                "WHERE verses_ngram_fts MATCH "
                "'${BibleSearchIndex.encodeBigrams('脚注')}'",
              )
              .single['count'],
          0,
        );
        expect(
          database.select('PRAGMA user_version').single['user_version'],
          BibleSchema.version,
        );
      } finally {
        database.close();
      }
    } finally {
      temporaryDirectory.deleteSync(recursive: true);
    }
  });

  // Ensures distinct combining-mark sequences remain distinct FTS tokens.
  test('preserves combining-mark distinctions in the bigram index', () {
    final temporaryDirectory = Directory.systemTemp.createTempSync(
      'cyber_bible_db_combining_mark_test_',
    );
    final databasePath = '${temporaryDirectory.path}/test.db';
    const chapterUsfx = '<p><v id="1"/>កា<ve/><v id="2"/>កិ<ve/></p>';
    final result = builder.ParseResult(
      bibleInfo: const BibleInfo(
        id: 'test-khm',
        name: 'Test Khmer Bible',
        nameLocal: 'Test Khmer Bible',
        abbreviation: 'TKB',
        languageCode: 'khm',
        languageName: 'Khmer',
        script: 'Khmer',
      ),
      books: const [
        Book(
          code: 'GEN',
          sortOrder: 0,
          nameShort: 'Genesis',
          nameLong: 'Genesis',
          abbreviation: 'Gen',
          testament: Testament.ot,
          chapterCount: 1,
        ),
      ],
      chapters: const [
        Chapter(bookCode: 'GEN', number: 1, contentUsfx: chapterUsfx),
      ],
      footnotes: const [],
      verses: extractVerses('GEN', 1, chapterUsfx),
    );

    try {
      builder.writeSqlite(result, databasePath);
      final database = sqlite3.open(databasePath, mode: OpenMode.readOnly);
      try {
        final matchingVerses = database.select(
          'SELECT verses.verse FROM verses_ngram_fts '
          'JOIN verses ON verses.rowid = verses_ngram_fts.rowid '
          'WHERE verses_ngram_fts MATCH ?',
          ['"${BibleSearchIndex.encodeBigrams('កា')}"'],
        );
        expect(matchingVerses, hasLength(1));
        expect(matchingVerses.single['verse'], '1');
      } finally {
        database.close();
      }
    } finally {
      temporaryDirectory.deleteSync(recursive: true);
    }
  });
}
