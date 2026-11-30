/// Build tool: parses USFX XML Bible data and generates a SQLite Bible database.
///
/// Usage: `dart tools/build_bible_db.dart [path/to/usfx_directory]`
///
/// Default input: `tools/data/eng-web_usfx/`
/// Output: `assets/bibles/<translation-id>.db`
///
/// Step 1.4: USFX parsing — reads metadata, book names, and Bible text.
/// Step 1.5: SQLite generation — writes parsed data into a SQLite database.
///
/// Windows note: sqlite3.dll must be on PATH or in the working directory.
/// Download sqlite-dll-win-x64 from https://sqlite.org/download.html.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:xml/xml.dart';

import 'package:cyber_bible_app/models/bible_info.dart';
import 'package:cyber_bible_app/models/bible_schema.dart';
import 'package:cyber_bible_app/models/book.dart';
import 'package:cyber_bible_app/models/chapter.dart';
import 'package:cyber_bible_app/models/footnote.dart';
import 'package:cyber_bible_app/utils/bible_search_index.dart';
import 'package:cyber_bible_app/models/verse.dart';
import 'package:cyber_bible_app/utils/usfx_utils.dart';

// ---------------------------------------------------------------------------
// Testament classification and book filtering
// ---------------------------------------------------------------------------

// Note: classifyBook() is defined in lib/utils/usfx_utils.dart and imported
// above. It is kept there so it can be unit tested independently.

/// Books to skip — these are non-biblical content sections, not actual Bible
/// books. They appear in the USFX file but should not be stored in the DB.
///
/// FRT = Preface/Front matter, INT = Introduction, BAK = Back matter,
/// GLO = Glossary, CNC = Concordance, OTH = Other,
/// XXA–XXG = Extra/placeholder book slots used by some translation tools.
const _skipBooks = {
  'FRT', 'INT', 'BAK', 'GLO', 'CNC', 'OTH',
  'XXA', 'XXB', 'XXC', 'XXD', 'XXE', 'XXF', 'XXG',
};

// ---------------------------------------------------------------------------
// Parsed result container
// ---------------------------------------------------------------------------

/// Holds all data extracted from a USFX Bible for downstream consumption
/// (e.g. writing to SQLite in Step 1.5).
class ParseResult {
  final BibleInfo bibleInfo;
  final List<Book> books;
  final List<Chapter> chapters;
  final List<Footnote> footnotes;
  final List<Verse> verses;

  const ParseResult({
    required this.bibleInfo,
    required this.books,
    required this.chapters,
    required this.footnotes,
    required this.verses,
  });
}

// ---------------------------------------------------------------------------
// Metadata parser
// ---------------------------------------------------------------------------

/// Parses the DBL metadata XML file (eng-webmetadata.xml) into a [BibleInfo].
///
/// The metadata XML follows the Digital Bible Library (DBL) schema and contains
/// translation name, language, script direction, copyright, and other fields.
BibleInfo parseMetadata(File metadataFile) {
  final doc = XmlDocument.parse(metadataFile.readAsStringSync());
  final root = doc.rootElement; // <DBLMetadata>

  // Helper: find the first element with the given tag name anywhere in the
  // document and return its text content, or empty string if not found.
  String text(String tag) {
    final el = root.findAllElements(tag).firstOrNull;
    return el?.innerText.trim() ?? '';
  }

  final lang = root.findAllElements('language').firstOrNull;
  final country = root.findAllElements('country').firstOrNull;

  return BibleInfo(
    id: text('abbreviation'),
    name: text('name'),
    nameLocal: text('nameLocal'),
    abbreviation: text('abbreviationLocal'),
    description: text('description'),
    languageCode: lang?.findElements('iso').firstOrNull?.innerText.trim() ?? '',
    languageName: lang?.findElements('name').firstOrNull?.innerText.trim() ?? '',
    script: lang?.findElements('script').firstOrNull?.innerText.trim() ?? 'Latin',
    scriptDirection: lang
            ?.findElements('scriptDirection')
            .firstOrNull
            ?.innerText
            .trim() ??
        'LTR',
    countryCode:
        country?.findElements('iso').firstOrNull?.innerText.trim() ?? '',
    scope: text('scope'),
    copyright: _extractCopyright(root),
  );
}

/// Extracts copyright text from the metadata XML.
/// Tries `<copyright><statement>` first (preferred), falls back to `<scope>`.
String _extractCopyright(XmlElement root) {
  final stmt =
      root.findAllElements('statement').firstOrNull?.innerText.trim();
  if (stmt != null && stmt.isNotEmpty) return stmt;
  return root.findAllElements('scope').firstOrNull?.innerText.trim() ?? '';
}

// ---------------------------------------------------------------------------
// Book names parser
// ---------------------------------------------------------------------------

/// Simple container for a book's display names from BookNames.xml.
class _BookName {
  final String short;
  final String long;
  final String abbr;
  const _BookName(this.short, this.long, this.abbr);
}

/// Parses BookNames.xml into a map of book code → display names.
///
/// BookNames.xml has entries like:
/// ```xml
/// <book code="GEN" abbr="Gen" short="Genesis"
///       long="The First Book of Moses, Commonly Called Genesis" />
/// ```
Map<String, _BookName> _parseBookNames(File bookNamesFile) {
  final doc = XmlDocument.parse(bookNamesFile.readAsStringSync());
  final map = <String, _BookName>{};

  for (final el in doc.rootElement.findElements('book')) {
    final code = el.getAttribute('code');
    if (code == null) continue;
    map[code] = _BookName(
      el.getAttribute('short') ?? code,
      el.getAttribute('long') ?? code,
      el.getAttribute('abbr') ?? code,
    );
  }
  return map;
}

// ---------------------------------------------------------------------------
// USFX parser — main entry point
// ---------------------------------------------------------------------------

/// Parses a complete USFX Bible directory into structured data.
///
/// Reads three files:
///   1. metadataFile  — DBL metadata (translation info, language, copyright)
///   2. bookNamesFile — display names for each book (short, long, abbreviation)
///   3. usfxFile      — the actual Bible text in USFX XML format
///
/// Returns a [ParseResult] containing metadata, books, raw chapter USFX,
/// verse-associated footnotes, and plain-text verses for FTS5 search.
ParseResult parseUsfx(
  File usfxFile,
  File metadataFile,
  File bookNamesFile,
) {
  stdout.write('Parsing metadata...');
  final bibleInfo = parseMetadata(metadataFile);
  stdout.writeln(' done (${bibleInfo.abbreviation})');

  stdout.write('Parsing book names...');
  final bookNames = _parseBookNames(bookNamesFile);
  stdout.writeln(' done (${bookNames.length} books)');

  stdout.write('Loading USFX XML...');
  final doc = XmlDocument.parse(usfxFile.readAsStringSync());
  stdout.writeln(' done');

  final books = <Book>[];
  final chapters = <Chapter>[];
  final footnotes = <Footnote>[];
  final verses = <Verse>[];
  var sortOrder = 0;

  final bookElements = doc.rootElement.findElements('book');
  stdout.writeln('Processing ${bookElements.length} book elements...');

  for (final bookEl in bookElements) {
    final code = bookEl.getAttribute('id');
    if (code == null) continue;
    if (_skipBooks.contains(code)) {
      stdout.writeln('  [$code] skipped (non-canonical)');
      continue;
    }

    // Extract chapter data from this book element using the shared utility.
    final chapterMap = extractChapters(bookEl);
    if (chapterMap.isEmpty) {
      stdout.writeln('  [$code] skipped (no chapters)');
      continue;
    }

    // Look up book names.
    final names = bookNames[code];
    final testament = classifyBook(code);

    books.add(Book(
      code: code,
      sortOrder: sortOrder++,
      nameShort: names?.short ?? code,
      nameLong: names?.long ?? code,
      abbreviation: names?.abbr ?? code,
      testament: testament,
      chapterCount: chapterMap.length,
    ));

    // Process each chapter.
    var bookVerseCount = 0;
    for (final entry in chapterMap.entries) {
      final chapterNum = entry.key;
      final contentUsfx = entry.value;

      chapters.add(Chapter(
        bookCode: code,
        number: chapterNum,
        contentUsfx: contentUsfx,
      ));

      // Keep footnotes in their own records so they can be looked up by verse
      // without adding editorial note text to the searchable verse content.
      footnotes.addAll(extractFootnotes(code, chapterNum, contentUsfx));

      // Extract verse plain text from the USFX fragment using the shared utility.
      final chapterVerses = extractVerses(code, chapterNum, contentUsfx);
      verses.addAll(chapterVerses);
      bookVerseCount += chapterVerses.length;
    }

    stdout.writeln(
      '  [$code] ${names?.short ?? code}: '
      '${chapterMap.length} chapters, '
      '$bookVerseCount verses '
      '(${testament.name.toUpperCase()})',
    );
  }

  return ParseResult(
    bibleInfo: bibleInfo,
    books: books,
    chapters: chapters,
    footnotes: footnotes,
    verses: verses,
  );
}

// Note: extractChapters(), extractVerses(), and stripToPlainText() have been
// moved to lib/utils/usfx_utils.dart so they can be unit tested independently.
// They are imported at the top of this file.

// ---------------------------------------------------------------------------
// SQLite database writer
// ---------------------------------------------------------------------------

/// Writes all parsed Bible data into a new SQLite database at [outputPath].
///
/// Creates the output directory if needed and always starts fresh (deletes
/// any existing file). Runs all inserts inside a single transaction per
/// table for performance. Rebuilds the FTS5 full-text search index after
/// all verse rows are inserted.
///
/// On failure, any partially-written database is deleted so the next run
/// starts clean.
void writeSqlite(ParseResult result, String outputPath) {
  final outputFile = File(outputPath);

  // Create the output directory (e.g. assets/bibles/) if it does not exist.
  outputFile.parent.createSync(recursive: true);

  // Always start from a blank file to avoid schema conflicts on re-runs.
  if (outputFile.existsSync()) {
    outputFile.deleteSync();
    stdout.writeln('Deleted existing database: $outputPath');
  }

  // Track whether we completed successfully so we can clean up on failure.
  var success = false;

  // db is declared nullable so the finally block can safely call db?.close()
  // even if sqlite3.open() threw before db was assigned (e.g. missing DLL on
  // Windows). Opening inside the try block ensures partial-file cleanup runs.
  Database? db;

  try {
    db = sqlite3.open(outputPath);
    // -------------------------------------------------------------------------
    // PRAGMAs — tuned for a write-once build-time tool.
    //
    // journal_mode=DELETE (the SQLite default) is used intentionally instead
    // of WAL. WAL mode creates `.db-wal` and `.db-shm` sidecar files that
    // could be accidentally committed alongside the generated asset, and
    // causes outputFile.lengthSync() to under-report the final DB size until
    // a checkpoint occurs. Since this tool is single-writer with no
    // concurrency requirements, DELETE mode is the right choice.
    //
    // synchronous=NORMAL is safe because we can always regenerate the DB from
    // source if a crash occurs during the build.
    // -------------------------------------------------------------------------
    db.execute('PRAGMA journal_mode=DELETE');
    db.execute('PRAGMA synchronous=NORMAL');
    db.execute('PRAGMA foreign_keys=ON');

    // -------------------------------------------------------------------------
    // Create tables and indexes from the shared BibleSchema definition.
    // -------------------------------------------------------------------------
    stdout.write('Creating schema...');
    for (final stmt in BibleSchema.createStatements) {
      db.execute(stmt);
    }
    for (final stmt in BibleSchema.createIndexes) {
      db.execute(stmt);
    }
    db.execute('PRAGMA user_version = ${BibleSchema.version}');
    stdout.writeln(' done');

    // -------------------------------------------------------------------------
    // Insert bible_info — one row per database (describes this translation).
    // -------------------------------------------------------------------------
    stdout.write('Inserting translation metadata...');
    db.execute(
      '''
      INSERT INTO bible_info
        (id, name, name_local, abbreviation, description,
         language_code, language_name, script, script_direction,
         country_code, scope, copyright)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        result.bibleInfo.id,
        result.bibleInfo.name,
        result.bibleInfo.nameLocal,
        result.bibleInfo.abbreviation,
        result.bibleInfo.description,
        result.bibleInfo.languageCode,
        result.bibleInfo.languageName,
        result.bibleInfo.script,
        result.bibleInfo.scriptDirection,
        result.bibleInfo.countryCode,
        result.bibleInfo.scope,
        result.bibleInfo.copyright,
      ],
    );
    stdout.writeln(' done');

    // -------------------------------------------------------------------------
    // Insert books — one row per canonical book, in canonical order.
    // -------------------------------------------------------------------------
    stdout.write('Inserting ${result.books.length} books...');
    // Prepare the statement BEFORE calling BEGIN so that a schema mismatch or
    // other prepare failure cannot leave an open transaction with no rollback path.
    final bookStmt = db.prepare(
      '''
      INSERT INTO books
        (code, sort_order, name_short, name_long, abbreviation, testament, chapter_count)
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ''',
    );
    try {
      db.execute('BEGIN');
      try {
        for (final book in result.books) {
          bookStmt.execute([
            book.code,
            book.sortOrder,
            book.nameShort,
            book.nameLong,
            book.abbreviation,
            book.testament.name, // 'ot', 'nt', or 'dc' — matches CHECK constraint
            book.chapterCount,
          ]);
        }
        db.execute('COMMIT');
      } catch (e) {
        // Explicit ROLLBACK so the transaction does not remain open and leave
        // confusing transaction or rollback-journal state if the error is caught upstream.
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      // Close the prepared statement exactly once, regardless of whether
      // the inserts or COMMIT succeeded or failed.
      bookStmt.close();
    }
    stdout.writeln(' done');

    // -------------------------------------------------------------------------
    // Insert chapters — stored as raw USFX fragments for runtime rendering.
    // -------------------------------------------------------------------------
    stdout.write('Inserting ${result.chapters.length} chapters...');
    // Prepare before BEGIN for the same reason as the books block above.
    final chapterStmt = db.prepare(
      'INSERT INTO chapters (book_code, number, content_usfx) VALUES (?, ?, ?)',
    );
    try {
      db.execute('BEGIN');
      try {
        for (final chapter in result.chapters) {
          chapterStmt.execute([
            chapter.bookCode,
            chapter.number,
            chapter.contentUsfx,
          ]);
        }
        db.execute('COMMIT');
      } catch (e) {
        // Roll back explicitly so the transaction does not remain open on error.
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      // Close exactly once, whether inserts/COMMIT succeeded or failed.
      chapterStmt.close();
    }
    stdout.writeln(' done');

    // -------------------------------------------------------------------------
    // Insert footnote records after chapters so their chapter foreign keys
    // refer to rows that already exist. Verse text remains separate and clean.
    // -------------------------------------------------------------------------
    stdout.write('Inserting ${result.footnotes.length} footnotes...');
    final footnoteStmt = db.prepare('''
      INSERT INTO footnotes
        (book_code, chapter, verse, ordinal, caller, raw_usfx)
      VALUES (?, ?, ?, ?, ?, ?)
      ''');
    try {
      db.execute('BEGIN');
      try {
        for (final footnote in result.footnotes) {
          footnoteStmt.execute([
            footnote.bookCode,
            footnote.chapter,
            footnote.verse,
            footnote.ordinal,
            footnote.caller,
            footnote.rawUsfx,
          ]);
        }
        db.execute('COMMIT');
      } catch (e) {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      footnoteStmt.close();
    }
    stdout.writeln(' done');

    // -------------------------------------------------------------------------
    // Insert verses — plain text only, used for full-text search (FTS5).
    // -------------------------------------------------------------------------
    stdout.write('Inserting ${result.verses.length} verses...');
    // Prepare before BEGIN for the same reason as the books block above.
    final verseStmt = db.prepare(
      'INSERT INTO verses (book_code, chapter, verse, text_plain) VALUES (?, ?, ?, ?)',
    );
    try {
      db.execute('BEGIN');
      try {
        for (final verse in result.verses) {
          verseStmt.execute([
            verse.bookCode,
            verse.chapter,
            verse.verse,
            verse.textPlain,
          ]);
        }
        db.execute('COMMIT');
      } catch (e) {
        // Roll back explicitly so the transaction does not remain open on error.
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      // Close exactly once, whether inserts/COMMIT succeeded or failed.
      verseStmt.close();
    }
    stdout.writeln(' done');

    // -------------------------------------------------------------------------
    // Rebuild FTS5 index — scans all rows in the `verses` content table
    // and populates the verses_fts virtual table for full-text search.
    // -------------------------------------------------------------------------
    stdout.write('Building full-text search index...');
    db.execute(BibleSchema.rebuildFts);
    stdout.writeln(' done');

    // Build the optional adjacent-bigram index only for scripts whose module
    // metadata indicates that whitespace does not reliably separate words.
    if (BibleSearchIndex.usesBigramIndex(result.bibleInfo.script)) {
      stdout.write('Building multilingual bigram search index...');
      final ngramStmt = db.prepare(BibleSchema.insertNgramFts);
      try {
        db.execute('BEGIN');
        try {
          final verseRows = db.select(
            'SELECT rowid, text_plain FROM verses ORDER BY rowid',
          );
          for (final row in verseRows) {
            final ngrams = BibleSearchIndex.encodeBigrams(
              row['text_plain'] as String,
            );
            if (ngrams.isNotEmpty) {
              ngramStmt.execute([row['rowid'], ngrams]);
            }
          }
          db.execute('COMMIT');
        } catch (error) {
          db.execute('ROLLBACK');
          rethrow;
        }
      } finally {
        ngramStmt.close();
      }
      stdout.writeln(' done');
    }

    // Report output file size.
    // This is done before setting success = true so that if lengthSync() or
    // any of the print calls throw, the partial DB cleanup in the finally
    // block below still runs correctly.
    final sizeBytes = outputFile.lengthSync();
    final sizeMb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    stdout.writeln('');
    stdout.writeln('Database written: $outputPath');
    stdout.writeln('Database size:    $sizeMb MB ($sizeBytes bytes)');

    // Mark success only after all work — including size reporting — is done.
    success = true;
  } finally {
    // db?.close() is safe whether or not open() succeeded.
    db?.close();
    // Remove any partial database on failure so the next run starts clean.
    if (!success && outputFile.existsSync()) {
      outputFile.deleteSync();
      stdout.writeln('Removed partial database due to error.');
    }
  }
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

/// CLI entry point. Accepts an optional path to a USFX directory.
/// Defaults to tools/data/eng-web_usfx/ (downloaded by download_web_bible.ps1).
void main(List<String> args) {
  // Resolve directory: use CLI argument if provided, otherwise default
  // to the data directory relative to this script's location.
  final scriptDir = File(Platform.script.toFilePath()).parent.path;
  // Use p.join() for cross-platform path building (avoids mixed separators on Windows).
  final defaultDataDir = p.join(scriptDir, 'data', 'eng-web_usfx');
  final dataDir = args.isNotEmpty ? args[0] : defaultDataDir;

  // Resolve input files using p.join() for safe cross-platform separator handling.
  final usfxFile = File(p.join(dataDir, 'eng-web_usfx.xml'));
  final metadataFile = File(p.join(dataDir, 'eng-webmetadata.xml'));
  final bookNamesFile = File(p.join(dataDir, 'BookNames.xml'));

  for (final f in [usfxFile, metadataFile, bookNamesFile]) {
    if (!f.existsSync()) {
      stderr.writeln('ERROR: Required file not found: ${f.path}');
      stderr.writeln('Run tools/download_web_bible.ps1 first.');
      exit(1);
    }
  }

  stdout.writeln('=== Cyber Bible — Build Bible Database ===');
  stdout.writeln('Input: $dataDir');
  stdout.writeln('');

  final stopwatch = Stopwatch()..start();
  final result = parseUsfx(usfxFile, metadataFile, bookNamesFile);
  stopwatch.stop();

  // Print summary.
  stdout.writeln('');
  stdout.writeln('=== Parse Summary ===');
  stdout.writeln('Translation: ${result.bibleInfo.name} (${result.bibleInfo.abbreviation})');
  stdout.writeln('Language:    ${result.bibleInfo.languageName} (${result.bibleInfo.languageCode})');
  stdout.writeln('Scope:       ${result.bibleInfo.scope}');
  stdout.writeln('Direction:   ${result.bibleInfo.scriptDirection}');
  stdout.writeln('');

  final otBooks = result.books.where((b) => b.testament == Testament.ot);
  final ntBooks = result.books.where((b) => b.testament == Testament.nt);
  final dcBooks = result.books.where((b) => b.testament == Testament.dc);

  stdout.writeln('Books:    ${result.books.length} total '
      '(${otBooks.length} OT, ${ntBooks.length} NT, ${dcBooks.length} DC)');
  stdout.writeln('Chapters: ${result.chapters.length}');
  stdout.writeln('Footnotes: ${result.footnotes.length}');
  stdout.writeln('Verses:   ${result.verses.length}');
  stdout.writeln('');
  stdout.writeln('Parsed in ${stopwatch.elapsedMilliseconds} ms');

  // Spot-check: print first verse of Genesis to confirm parsing succeeded.
  final gen11 = result.verses.where(
    (v) => v.bookCode == 'GEN' && v.chapter == 1 && v.verse == '1',
  );
  if (gen11.isNotEmpty) {
    stdout.writeln('');
    stdout.writeln('Spot check — Genesis 1:1:');
    stdout.writeln('  "${gen11.first.textPlain}"');
  }

  // -------------------------------------------------------------------------
  // Step 1.5: Write parsed data to SQLite database.
  // Output goes to assets/bibles/<id>.db so it is bundled with the app.
  // -------------------------------------------------------------------------

  // Determine the output path relative to the project root.
  // This script lives in tools/, so the project root is one level up.
  final projectRoot = File(Platform.script.toFilePath()).parent.parent.path;
  final dbFilename = '${result.bibleInfo.id.toLowerCase()}.db';
  // Use p.join() so separators are correct on Windows as well as Unix.
  final outputPath = p.join(projectRoot, 'assets', 'bibles', dbFilename);

  stdout.writeln('');
  stdout.writeln('=== Writing SQLite Database ===');
  stdout.writeln('Output: $outputPath');
  stdout.writeln('');

  try {
    writeSqlite(result, outputPath);
  } catch (e, st) {
    // Print both the error message and full stack trace so failures are
    // diagnosable without re-running under a debugger.
    stderr.writeln('');
    stderr.writeln('ERROR writing database: $e');
    stderr.writeln('Stack trace:\n$st');
    // Give a Windows-specific hint since sqlite3.dll is the most common cause
    // of failure on that platform.
    if (Platform.isWindows) {
      // Windows DLL resolution searches the current working directory and PATH,
      // NOT the script's directory. Run this tool from the project root so that
      // sqlite3.dll placed there (or on PATH) is found correctly.
      stderr.writeln('');
      stderr.writeln('On Windows, sqlite3.dll must be on your PATH or in the');
      stderr.writeln('current working directory. Download it from:');
      stderr.writeln('  https://sqlite.org/download.html  (sqlite-dll-win-x64)');
      stderr.writeln('Extract sqlite3.dll and place it in the current working');
      stderr.writeln('directory (typically the project root when running this');
      stderr.writeln('command), or add its containing folder to your PATH.');
    }
    exit(1);
  }

  stdout.writeln('');
  stdout.writeln('=== Done ===');
  stdout.writeln('Step 1.5 complete. Database ready to be bundled in Step 1.6.');
}
