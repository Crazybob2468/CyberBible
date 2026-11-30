/// Applies schema upgrades to a locally stored Bible module database.
///
/// The bundled database is copied into writable app storage on first launch.
/// This migrator upgrades existing copies before the app opens them read-only,
/// so users who already installed an earlier app version can use new data APIs.
library;

import 'package:sqflite/sqflite.dart'
    show Database, DatabaseException, Transaction;

import '../models/bible_schema.dart';
import '../utils/bible_search_index.dart';
import '../utils/usfx_utils.dart';

/// Upgrades a Bible database to the current [BibleSchema.version].
class BibleDatabaseMigrator {
  BibleDatabaseMigrator._();

  /// Confirms that the platform's SQLite backend can create FTS5 tables.
  ///
  /// Search indexes are a required part of every Bible database. Perform this
  /// probe even for current or Latin-script databases so unsupported devices
  /// fail during setup with an actionable message instead of later at search.
  static Future<void> ensureFts5Available(Database database) async {
    try {
      await database.execute(
        'CREATE VIRTUAL TABLE temp.cyber_bible_fts5_check USING fts5(value)',
      );
      await database.execute('DROP TABLE temp.cyber_bible_fts5_check');
    } on DatabaseException catch (error) {
      if (error.toString().toLowerCase().contains('no such module: fts5')) {
        throw Fts5UnavailableException(error.toString());
      }
      rethrow;
    }
  }

  /// Applies all required schema changes and records the resulting version.
  ///
  /// Version 2 adds and backfills the footnotes table. Version 3 adds the
  /// contentless bigram FTS index and populates it for scripts that need it.
  /// All upgrade work is transactional, so a failed backfill does not leave a
  /// partially upgraded database.
  static Future<void> ensureCurrent(Database database) async {
    await ensureFts5Available(database);

    final versionRows = await database.rawQuery('PRAGMA user_version');
    final currentVersion = versionRows.single['user_version'] as int;

    if (currentVersion > BibleSchema.version) {
      throw StateError(
        'Bible database schema version $currentVersion is newer than '
        'the supported version ${BibleSchema.version}.',
      );
    }
    if (currentVersion == BibleSchema.version) return;

    await database.execute('PRAGMA foreign_keys = ON');
    await database.transaction((transaction) async {
      await transaction.execute(BibleSchema.createFootnotes);

      // Older database builds did not persist user_version. Avoid duplicating
      // records if a database has the table but its version marker is stale.
      final existingRows = await transaction.rawQuery(
        'SELECT COUNT(*) AS count FROM footnotes',
      );
      final existingCount = existingRows.single['count'] as int;
      if (existingCount == 0) {
        final batch = transaction.batch();
        const pageSize = 100;
        var offset = 0;

        // Read a bounded number of raw chapter fragments at a time. This keeps
        // the one-time upgrade from holding the entire Bible XML in memory.
        while (true) {
          final chapterRows = await transaction.query(
            'chapters',
            columns: ['book_code', 'number', 'content_usfx'],
            orderBy: 'book_code ASC, number ASC',
            limit: pageSize,
            offset: offset,
          );
          if (chapterRows.isEmpty) break;

          for (final row in chapterRows) {
            final bookCode = row['book_code'] as String;
            final chapter = row['number'] as int;
            final contentUsfx = row['content_usfx'] as String;
            for (final footnote in extractFootnotes(
              bookCode,
              chapter,
              contentUsfx,
            )) {
              batch.insert('footnotes', footnote.toMap());
            }
          }
          offset += chapterRows.length;
        }

        await batch.commit(noResult: true);
      }

      // Recreate the auxiliary index so an interrupted or stale unversioned
      // upgrade cannot leave duplicate or incomplete bigram rows.
      await transaction.execute('DROP TABLE IF EXISTS verses_ngram_fts');
      await transaction.execute(BibleSchema.createNgramFts);
      final metadataRows = await transaction.query(
        'bible_info',
        columns: ['script'],
        limit: 1,
      );
      if (metadataRows.isEmpty) {
        throw StateError('Bible database is missing its translation metadata.');
      }

      final script = metadataRows.single['script'] as String;
      if (BibleSearchIndex.usesBigramIndex(script)) {
        await _populateBigramIndex(transaction);
      }

      await transaction.execute('PRAGMA user_version = ${BibleSchema.version}');
    });
  }

  /// Inserts the shared bigram encoding for each verse in bounded pages.
  ///
  /// The FTS rowid is the source verse rowid, allowing a later search API to
  /// join a match directly back to its verse without duplicating verse text.
  static Future<void> _populateBigramIndex(Transaction transaction) async {
    const pageSize = 500;
    var offset = 0;

    while (true) {
      final verseRows = await transaction.rawQuery(
        'SELECT rowid, text_plain FROM verses '
        'ORDER BY rowid ASC LIMIT ? OFFSET ?',
        [pageSize, offset],
      );
      if (verseRows.isEmpty) break;

      final batch = transaction.batch();
      for (final row in verseRows) {
        final ngrams = BibleSearchIndex.encodeBigrams(
          row['text_plain'] as String,
        );
        if (ngrams.isNotEmpty) {
          batch.rawInsert(BibleSchema.insertNgramFts, [row['rowid'], ngrams]);
        }
      }
      await batch.commit(noResult: true);
      offset += verseRows.length;
    }
  }
}

/// Indicates that the active SQLite backend cannot provide the required FTS5.
class Fts5UnavailableException implements Exception {
  /// Creates an error that tells the user why Bible setup cannot continue.
  const Fts5UnavailableException(this.sqliteMessage);

  /// Database message supplied by the platform SQLite driver.
  final String sqliteMessage;

  /// Explains the required feature and includes the backend's diagnostic.
  @override
  String toString() {
    return 'Bible setup cannot continue because this device\'s SQLite '
        'library does not provide FTS5, which Cyber Bible requires for '
        'Bible search. Check for a device software update and try again. '
        'If FTS5 remains unavailable, this version cannot run on this device; '
        'it needs an FTS5-enabled SQLite library. '
        'SQLite reported: $sqliteMessage';
  }
}
