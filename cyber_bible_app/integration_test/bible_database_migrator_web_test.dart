/// Browser-backed regression test for upgrading an existing IndexedDB Bible.
///
/// Run with the version-checking local helper:
/// ```sh
/// bash tools/run_web_integration_test.sh
/// ```
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show Database, DatabaseException;
import 'package:sqflite_common/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWebNoWebWorker;

import 'package:cyber_bible_app/models/bible_schema.dart';
import 'package:cyber_bible_app/services/bible_service_web.dart';
import 'package:cyber_bible_app/utils/bible_search_index.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Exercises v1-to-v3 migration, IndexedDB persistence, and read-only reopen.
  testWidgets('migrates a persisted legacy database and reopens it read-only', (
    WidgetTester tester,
  ) async {
    // Use a dedicated IndexedDB key so this test never alters the app's
    // bundled WEB database or a user's normal Bible data.
    databaseFactory = databaseFactoryFfiWebNoWebWorker;
    final databasePath = p.join(
      await databaseFactory.getDatabasesPath(),
      'cyber_bible_phase23_migration_test.db',
    );

    if (await databaseFactory.databaseExists(databasePath)) {
      await databaseFactory.deleteDatabase(databasePath);
    }

    Database? legacyDatabase;
    Database? migratedDatabase;
    Database? reopenedDatabase;
    addTearDown(() async {
      await legacyDatabase?.close();
      await migratedDatabase?.close();
      await reopenedDatabase?.close();
      databaseFactory = databaseFactoryFfiWebNoWebWorker;
      if (await databaseFactory.databaseExists(databasePath)) {
        await databaseFactory.deleteDatabase(databasePath);
      }
    });

    // Build the minimum schema-v1 shape needed by the real migrator. Its
    // verse text and chapter content model an already-installed old copy.
    legacyDatabase = await databaseFactory.openDatabase(databasePath);
    await legacyDatabase.execute('''
      CREATE TABLE bible_info (
        id TEXT PRIMARY KEY,
        script TEXT NOT NULL
      )
      ''');
    await legacyDatabase.execute('CREATE TABLE books (code TEXT PRIMARY KEY)');
    await legacyDatabase.execute('''
        CREATE TABLE chapters (
          book_code TEXT NOT NULL REFERENCES books(code),
          number INTEGER NOT NULL,
          content_usfx TEXT NOT NULL,
          PRIMARY KEY (book_code, number)
        )
        ''');
    await legacyDatabase.execute('''
      CREATE TABLE verses (
        book_code TEXT NOT NULL,
        chapter INTEGER NOT NULL,
        verse TEXT NOT NULL,
        text_plain TEXT NOT NULL,
        PRIMARY KEY (book_code, chapter, verse)
      )
      ''');
    await legacyDatabase.insert('bible_info', {
      'id': 'test-han',
      'script': 'Han',
    });
    await legacyDatabase.insert('books', {'code': 'GEN'});
    const chapterUsfx =
        '<p><v id="7"/>Legacy chapter text'
        '<f caller="a"><fr>1:7</fr><ft>Legacy note.</ft></f>'
        '<ve/></p>';
    await legacyDatabase.insert('chapters', {
      'book_code': 'GEN',
      'number': 1,
      'content_usfx': chapterUsfx,
    });
    await legacyDatabase.insert('verses', {
      'book_code': 'GEN',
      'chapter': 1,
      'verse': '7',
      'text_plain': '星河草木山川',
    });
    await legacyDatabase.insert('verses', {
      'book_code': 'GEN',
      'chapter': 1,
      'verse': '8',
      'text_plain': '星河，河草',
    });
    await legacyDatabase.execute('PRAGMA user_version = 1');
    await legacyDatabase.close();
    legacyDatabase = null;

    // The production Web opener finds the existing IndexedDB file, upgrades
    // it, and returns it through the same read-only API used by BibleService.
    migratedDatabase = await platformOpenDatabase(
      'assets/bibles/${p.basename(databasePath)}',
    );

    final migratedVersion = await migratedDatabase.rawQuery(
      'PRAGMA user_version',
    );
    expect(migratedVersion.single['user_version'], BibleSchema.version);

    final chapterRows = await migratedDatabase.query(
      'chapters',
      where: 'book_code = ? AND number = ?',
      whereArgs: ['GEN', 1],
    );
    expect(chapterRows.single['content_usfx'], chapterUsfx);

    final footnoteRows = await migratedDatabase.query(
      'footnotes',
      where: 'book_code = ? AND chapter = ? AND verse = ?',
      whereArgs: ['GEN', 1, '7'],
      orderBy: 'ordinal ASC',
    );
    expect(footnoteRows, hasLength(1));
    expect(footnoteRows.single['caller'], 'a');
    expect(footnoteRows.single['raw_usfx'], contains('<ft>Legacy note.</ft>'));
    final bigramRows = await migratedDatabase.rawQuery(
      'SELECT rowid FROM verses_ngram_fts '
      'WHERE verses_ngram_fts MATCH ?',
      ['"${BibleSearchIndex.encodeBigrams('河草木')}"'],
    );
    expect(bigramRows, hasLength(1));
    final contiguousSubstringRows = await migratedDatabase.rawQuery(
      'SELECT verses.verse FROM verses_ngram_fts '
      'JOIN verses ON verses.rowid = verses_ngram_fts.rowid '
      'WHERE verses_ngram_fts MATCH ? '
      'ORDER BY verses.verse',
      ['"${BibleSearchIndex.encodeBigrams('星河草')}"'],
    );
    expect(contiguousSubstringRows.map((row) => row['verse']).toList(), ['7']);

    // A reopened connection forces the Web SQLite backend to read the
    // migrated database from IndexedDB again, rather than an open handle.
    await migratedDatabase.close();
    migratedDatabase = null;
    databaseFactory = databaseFactoryFfiWebNoWebWorker;
    reopenedDatabase = await platformOpenDatabase(
      'assets/bibles/${p.basename(databasePath)}',
    );

    final reopenedFootnotes = await reopenedDatabase.query(
      'footnotes',
      where: 'book_code = ? AND chapter = ? AND verse = ?',
      whereArgs: ['GEN', 1, '7'],
    );
    expect(reopenedFootnotes, hasLength(1));
    expect(
      reopenedFootnotes.single['raw_usfx'],
      contains('<ft>Legacy note.</ft>'),
    );
    final reopenedBigrams = await reopenedDatabase.rawQuery(
      'SELECT rowid FROM verses_ngram_fts '
      'WHERE verses_ngram_fts MATCH ?',
      ['"${BibleSearchIndex.encodeBigrams('河草木')}"'],
    );
    expect(reopenedBigrams, hasLength(1));
    await expectLater(
      reopenedDatabase.insert('books', {'code': 'READ_ONLY_CHECK'}),
      throwsA(isA<DatabaseException>()),
    );
  });
}
