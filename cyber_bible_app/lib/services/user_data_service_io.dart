/// Native-platform conditional-import stub for [UserDataService] database
/// factory setup.
///
/// This file is selected at compile time by the conditional import in
/// `user_data_service.dart` when `dart.library.io` is available — i.e., on
/// Android, iOS, Windows, macOS, and Linux.  It must **never** be imported
/// directly; always go through the conditional import in
/// `user_data_service.dart`.
///
/// On native platforms, this selects the app-bundled FTS5-capable SQLite
/// implementation shared with Bible database access. The real database-opening
/// logic (resolving the path via `path_provider` and calling `openDatabase`)
/// lives in [UserDataService._doOpen] in the main file.
library;

import 'sqlite_database_factory_io.dart';

/// Selects the app-bundled database factory on native platforms.
///
/// On Flutter Web, `user_data_service_web.dart` overrides this function to
/// redirect the global sqflite factory to the WebAssembly / IndexedDB backend.
Future<void> platformSetupUserDatabaseFactory() async {
  // Reuse the bundled FTS5-capable factory selected by Bible database setup.
  initializeSqliteDatabaseFactory();
}
