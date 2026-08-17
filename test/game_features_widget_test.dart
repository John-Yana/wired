import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rewire/data/level.dart';
import 'package:rewire/main.dart';
import 'package:rewire/ui/game_screen.dart';
import 'package:rewire/ui/mechanic_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LevelRepository repo;

  setUpAll(() {
    repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'rewire_seen_mechanics': mechanics.map((m) => m.id).toList(),
    });
  });

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [levelRepoProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: GameScreen()),
    ));
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
  }

  testWidgets('phone layout exposes settings and campaign replay map',
      (tester) async {
    await mount(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Timed Mode'), findsOneWidget);
    expect(find.text('Personalised ads'), findsOneWidget);

    await tester.ensureVisible(find.text('Done'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Level 1'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Levels'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Daily and Rush entry points explain their rules',
      (tester) async {
    await mount(tester);

    await tester.tap(find.text('DAILY'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Daily Challenge'), findsOneWidget);
    expect(find.textContaining('day streak'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('RUSH'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Rush'), findsOneWidget);
    expect(find.textContaining('2:00'), findsOneWidget);
    expect(find.textContaining('12 seconds'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hint button reveals a route segment in local no-ad builds',
      (tester) async {
    await mount(tester);

    await tester.tap(find.text('Hint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('A route segment has been revealed.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bug report action is available from the game shell',
      (tester) async {
    await mount(tester);

    expect(find.byTooltip('Report a bug'), findsOneWidget);

    await tester.tap(find.byTooltip('Report a bug'));
    await tester.pump();

    expect(find.text('Report a bug'), findsOneWidget);
    expect(find.text('Open mail app'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
