/// Tests startup database errors without requiring a platform SQLite failure.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cyber_bible_app/screens/home_screen.dart';
import 'package:cyber_bible_app/services/bible_database_migrator.dart';

/// Verifies that FTS5 failures remain visible and normal failures can be retried.
void main() {
  testWidgets('shows the specific FTS5 error and permits retry', (
    tester,
  ) async {
    var attempts = 0;
    final firstAttempt = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          databaseOpener: () async {
            attempts++;
            if (attempts == 1) {
              return firstAttempt.future;
            }
            throw StateError('unrelated database failure');
          },
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    firstAttempt.completeError(
      const Fts5UnavailableException('no such module: fts5'),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('requires for Bible search'), findsOneWidget);
    expect(find.textContaining('no such module: fts5'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.textContaining('requires for Bible search'), findsNothing);
    expect(find.textContaining('unrelated database failure'), findsNothing);
    expect(
      find.text('Could not open the Bible database. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('FTS5 error and retry remain accessible at 200% text', (
    tester,
  ) async {
    var attempts = 0;
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: HomeScreen(
            databaseOpener: () async {
              attempts++;
              throw const Fts5UnavailableException('no such module: fts5');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('requires for Bible search'), findsOneWidget);
    await tester.ensureVisible(find.text('Retry'));
    expect(tester.takeException(), isNull);
    expect(find.text('Retry'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(attempts, 2);
  });
}
