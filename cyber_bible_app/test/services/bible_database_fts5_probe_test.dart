/// Tests FTS5 probe failures without depending on the host SQLite build.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show Database, DatabaseException;

import 'package:cyber_bible_app/services/bible_database_migrator.dart';

/// Simulates an SQLite error while retaining its diagnostic message.
class _DatabaseError extends Fake implements DatabaseException {
  /// Creates a database error with the platform's message.
  _DatabaseError(this.message);

  /// Message returned by the SQLite backend.
  final String message;

  @override
  String toString() => message;
}

/// Fails the first probe statement and rejects any unexpected database access.
class _FailingProbeDatabase extends Fake implements Database {
  /// Creates a database whose first statement throws [error].
  _FailingProbeDatabase(this.error);

  /// Error reported when the probe attempts to create its temporary table.
  final DatabaseException error;

  /// Statements attempted before the simulated failure.
  final List<String> statements = [];

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    statements.add(sql);
    throw error;
  }
}

/// Verifies that setup distinguishes missing FTS5 from other database errors.
void main() {
  test('reports missing FTS5 and stops before reading the schema', () async {
    final database = _FailingProbeDatabase(
      _DatabaseError('SQLite error: no such module: fts5'),
    );

    await expectLater(
      BibleDatabaseMigrator.ensureCurrent(database),
      throwsA(
        isA<Fts5UnavailableException>().having(
          (error) => error.sqliteMessage,
          'SQLite diagnostic',
          contains('no such module: fts5'),
        ),
      ),
    );
    expect(database.statements, hasLength(1));
    expect(database.statements.single, contains('USING fts5'));
  });

  test(
    'propagates unrelated SQLite errors and stops before migration',
    () async {
      final originalError = _DatabaseError('SQLite error: database is locked');
      final database = _FailingProbeDatabase(originalError);

      await expectLater(
        BibleDatabaseMigrator.ensureCurrent(database),
        throwsA(same(originalError)),
      );
      expect(database.statements, hasLength(1));
      expect(database.statements.single, contains('USING fts5'));
    },
  );
}
