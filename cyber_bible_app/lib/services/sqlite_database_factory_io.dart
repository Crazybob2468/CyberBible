/// Initializes the bundled SQLite implementation for native app platforms.
///
/// The `sqflite_common_ffi` package loads a recent SQLite build shipped with
/// the app, ensuring the required FTS5 module is available independently of
/// the operating system's SQLite version.
library;

import 'package:sqflite_common/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

/// Tracks whether the FFI loader and global factory have already been set up.
bool _isInitialized = false;

/// Selects the app-bundled SQLite factory before any native database is opened.
void initializeSqliteDatabaseFactory() {
  if (_isInitialized) return;

  // This initializes platform-specific dynamic-library loading where needed.
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  _isInitialized = true;
}
