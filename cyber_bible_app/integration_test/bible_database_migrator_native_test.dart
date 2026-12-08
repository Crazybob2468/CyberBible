/// Device-backed regression test for native SQLite FTS5 migrations.
///
/// Run on an Android emulator or device with:
/// ```sh
/// flutter drive \
///   --driver=test_driver/integration_test.dart \
///   --target=integration_test/bible_database_migrator_native_test.dart \
///   -d <device-id>
/// ```
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cyber_bible_app/models/bible_schema.dart';
import 'package:cyber_bible_app/services/bible_database_migrator.dart';
import 'package:cyber_bible_app/services/bible_setup_service.dart';
import 'package:cyber_bible_app/utils/bible_search_index.dart';

/// Exercises the bundled SQLite factory used by production native setup.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'bundled native SQLite migrates FTS5 indexes without boundary matches',
    (WidgetTester tester) async {
      // Production setup initializes the app-bundled SQLite factory before
      // opening the packaged WEB database, ensuring this test uses that factory.
      await BibleSetupService.ensureReady();

      final supportDirectory = await getApplicationSupportDirectory();
      final databasePath = p.join(
        supportDirectory.path,
        'bibles',
        'cyber_bible_phase23_native_migration_test.db',
      );
      if (await databaseExists(databasePath)) {
        await deleteDatabase(databasePath);
      }

      Database? database;
      addTearDown(() async {
        await database?.close();
        if (await databaseExists(databasePath)) {
          await deleteDatabase(databasePath);
        }
      });

      // Model an installed schema-v2 Bible with a no-space script and its legacy
      // word index so the real production factory performs a v2-to-v3 upgrade.
      final openedDatabase = await openDatabase(databasePath);
      database = openedDatabase;
      await openedDatabase.execute('''
      CREATE TABLE bible_info (
        id TEXT PRIMARY KEY,
        script TEXT NOT NULL
      )
      ''');
      await openedDatabase.execute(
        'CREATE TABLE books (code TEXT PRIMARY KEY)',
      );
      await openedDatabase.execute('''
      CREATE TABLE chapters (
        book_code TEXT NOT NULL REFERENCES books(code),
        number INTEGER NOT NULL,
        content_usfx TEXT NOT NULL,
        PRIMARY KEY (book_code, number)
      )
      ''');
      await openedDatabase.execute('''
      CREATE TABLE verses (
        book_code TEXT NOT NULL,
        chapter INTEGER NOT NULL,
        verse TEXT NOT NULL,
        text_plain TEXT NOT NULL,
        PRIMARY KEY (book_code, chapter, verse)
      )
      ''');
      await openedDatabase.execute(BibleSchema.createFootnotes);
      await openedDatabase.execute('''
      CREATE VIRTUAL TABLE verses_fts USING fts5(
        text_plain,
        content='verses',
        content_rowid='rowid'
      )
      ''');
      await openedDatabase.insert('bible_info', {
        'id': 'test-han',
        'script': 'Han',
      });
      await openedDatabase.insert('books', {'code': 'GEN'});
      await openedDatabase.insert('chapters', {
        'book_code': 'GEN',
        'number': 1,
        'content_usfx': '<p><v id="1"/>Test<ve/></p>',
      });
      await openedDatabase.insert('verses', {
        'book_code': 'GEN',
        'chapter': 1,
        'verse': '1',
        'text_plain': '星河，河草',
      });
      await openedDatabase.insert('verses', {
        'book_code': 'GEN',
        'chapter': 1,
        'verse': '2',
        'text_plain': '星河 河草',
      });
      await openedDatabase.insert('verses', {
        'book_code': 'GEN',
        'chapter': 1,
        'verse': '3',
        'text_plain': '星河草',
      });
      await openedDatabase.execute(BibleSchema.rebuildFts);
      await openedDatabase.execute('PRAGMA user_version = 2');

      // The FTS5 probe must succeed before the migrator reads or changes schema.
      await BibleDatabaseMigrator.ensureCurrent(openedDatabase);

      final versionRows = await openedDatabase.rawQuery('PRAGMA user_version');
      expect(versionRows.single['user_version'], BibleSchema.version);

      // An unseparated phrase may match only contiguous text, not pairs across
      // punctuation or whitespace in the indexed verse.
      final matches = await openedDatabase.rawQuery(
        'SELECT verses.verse FROM verses_ngram_fts '
        'JOIN verses ON verses.rowid = verses_ngram_fts.rowid '
        'WHERE verses_ngram_fts MATCH ? '
        'ORDER BY verses.verse',
        ['"${BibleSearchIndex.encodeBigrams('星河草')}"'],
      );
      expect(matches.map((row) => row['verse']).toList(), ['3']);
    },
  );
}
