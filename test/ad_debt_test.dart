import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rewire/services/ad_debt.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('offline reward books a debt', () async {
    final d = AdDebt();
    await d.load();
    expect(d.debt, 0);
    await d.owe('free tool');
    expect(d.debt, 1);
  });

  test('debt is capped so a long offline session cannot bury the player',
      () async {
    final d = AdDebt(maxDebt: 3);
    await d.load();
    for (var i = 0; i < 10; i++) {
      await d.owe('offline');
    }
    expect(d.debt, 3);
  });

  test('never settles while offline', () async {
    final d = AdDebt();
    await d.load();
    await d.owe('x');
    expect(
      d.shouldSettle(online: false, atLevelBreak: true, inRush: false),
      isFalse,
    );
  });

  test('never settles mid-puzzle', () async {
    final d = AdDebt();
    await d.load();
    await d.owe('x');
    expect(
      d.shouldSettle(online: true, atLevelBreak: false, inRush: false),
      isFalse,
    );
  });

  test('never interrupts a Rush run', () async {
    final d = AdDebt();
    await d.load();
    await d.owe('x');
    expect(
      d.shouldSettle(online: true, atLevelBreak: true, inRush: true),
      isFalse,
    );
  });

  test('settles one at a time, not the whole backlog', () async {
    final d = AdDebt();
    await d.load();
    await d.owe('a');
    await d.owe('b');
    await d.owe('c');
    expect(d.debt, 3);

    await d.settleOne();
    expect(d.debt, 2);
    expect(
      d.shouldSettle(online: true, atLevelBreak: true, inRush: false),
      isTrue,
    );
  });

  test('nothing owed means nothing shown', () async {
    final d = AdDebt();
    await d.load();
    expect(
      d.shouldSettle(online: true, atLevelBreak: true, inRush: false),
      isFalse,
    );
    await d.settleOne(); // must not go negative
    expect(d.debt, 0);
  });

  test('debt survives a restart', () async {
    final a = AdDebt();
    await a.load();
    await a.owe('offline');

    final b = AdDebt();
    await b.load();
    expect(b.debt, 1);
  });
}
