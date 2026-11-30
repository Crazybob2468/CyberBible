// Cyber Bible — A free/libre and open source software (FLOSS) Bible study app.
// Licensed under GPL 3.0. See LICENSE for details.
//
// This is the app entry point. It initializes Flutter, runs the one-time
// Bible database setup, and then launches the root [CyberBibleApp] widget.

import 'package:flutter/material.dart';

import 'app.dart';
import 'services/bible_setup_service.dart';
import 'services/bible_database_migrator.dart';
import 'services/settings_service.dart';

/// Initializes the app and shows an actionable screen if Bible setup fails.
Future<void> main() async {
  // Ensure Flutter bindings are ready before calling any plugin or async code.
  // This is required before path_provider, rootBundle, and shared_preferences.
  WidgetsFlutterBinding.ensureInitialized();

  // Copy the bundled Bible database from the read-only asset bundle to the
  // app's writable Application Support directory (skipped on subsequent
  // launches if the file already exists). Must complete before the UI renders
  // so that BibleService can open the database synchronously once needed.
  try {
    await BibleSetupService.ensureReady();
  } catch (error, stackTrace) {
    debugPrint('Bible setup failed: $error\n$stackTrace');
    runApp(_BibleSetupErrorApp(error: error));
    return;
  }

  // Load all user preferences from shared_preferences before runApp so that
  // the initial theme, font size, and display toggles are available
  // synchronously from the very first frame.
  await SettingsService.ensureLoaded();

  runApp(const CyberBibleApp());
}

/// Displays the setup failure instead of leaving users with a blank launch.
class _BibleSetupErrorApp extends StatelessWidget {
  /// Creates the error screen with the original setup diagnostic.
  const _BibleSetupErrorApp({required this.error});

  /// The setup failure to explain to the user.
  final Object error;

  /// Builds a readable, selectable setup diagnostic for the user.
  @override
  Widget build(BuildContext context) {
    final message = error is Fts5UnavailableException
        ? error.toString()
        : 'Bible setup could not finish. Please restart the app. '
              'Details: $error';

    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Bible setup failed')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SelectableText(message),
          ),
        ),
      ),
    );
  }
}
