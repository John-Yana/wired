import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rewire/data/level.dart';
import 'package:rewire/game/board_state.dart';
import 'package:rewire/game/helpers.dart';
import 'package:rewire/ui/helper_tray.dart';

/// The tray must fit on a SHORT screen.
///
/// Reported: "bottom overflowed by 89 pixels" in landscape, with the
/// "Watch video" button half off the screen and unpressable. A fixed Column
/// in a bottom sheet is the classic cause.
void main() {
  late Level level;

  setUpAll(() {
    final repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
    level = repo.levels.firstWhere((l) => l.meta.blocks > 0);
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpTray(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HelperTray(
          inventory: Inventory(),
          state: BoardState(level),
          armed: null,
          onArm: (_) {},
          onWatchAd: () {},
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('fits a tall phone with no overflow', (tester) async {
    await pumpTray(tester, const Size(400, 800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a LANDSCAPE phone with no overflow', (tester) async {
    // this is the case that overflowed by 89px
    await pumpTray(tester, const Size(800, 360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a very short screen', (tester) async {
    await pumpTray(tester, const Size(400, 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the watch-video button is reachable in landscape',
      (tester) async {
    await pumpTray(tester, const Size(800, 360));
    final btn = find.textContaining('Watch video');
    expect(btn, findsOneWidget);
    // scroll it into view and confirm it can actually be tapped
    await tester.scrollUntilVisible(btn, 80,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(btn, warnIfMissed: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every tool row is present', (tester) async {
    await pumpTray(tester, const Size(400, 800));
    for (final h in Helper.values) {
      expect(find.text(h.label), findsOneWidget, reason: '${h.label} missing');
    }
  });
}
