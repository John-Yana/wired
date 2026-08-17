import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rewire/data/level.dart';
import 'package:rewire/main.dart';
import 'package:rewire/ui/game_screen.dart';

/// The test that would have caught the launch crash.
///
/// Every other test exercised the RULES. None of them ever built a widget, so
/// nothing noticed that `_state` is `late` and only assigned by an async
/// load - while `build()` reads it on the very first frame. On a phone that
/// throws LateInitializationError immediately after the Flutter splash.
///
/// Rendering the real screen is the only way to catch that class of bug.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LevelRepository repo;

  setUpAll(() {
    repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the game screen builds without throwing on first frame',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [levelRepoProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: GameScreen()),
      ),
    );

    // first frame, before any async load has completed
    expect(tester.takeException(), isNull,
        reason: 'the very first frame must not throw');

    // Flame drives a continuous ticker, so pumpAndSettle never settles.
    // Pump a fixed number of frames to let the async load complete instead.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 32));
      expect(tester.takeException(), isNull,
          reason: 'frame $i after async load must not throw');
    }
  });

  testWidgets('the board is on screen once loading finishes', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [levelRepoProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: GameScreen()),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }

    // level 1 header and the coverage readout should both be present
    expect(find.textContaining('Level '), findsOneWidget);
    expect(find.textContaining('cells '), findsOneWidget);
    expect(find.textContaining('drags '), findsOneWidget);
  });

  testWidgets('an empty repository shows a spinner, not a crash',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [levelRepoProvider.overrideWithValue(LevelRepository())],
        child: const MaterialApp(home: GameScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
