import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/data/timed_mode.dart';

RushRun _run() => RushRun(config: const RushConfig(), now: DateTime.now);

/// Simulate a player who averages [avg] seconds per level.
int _simulate(double avg) {
  final r = _run();
  while (!r.ended && r.solved < 5000) {
    // guard rail, well above any real run
    r.tick(avg);
    if (!r.ended) r.onSolved();
  }
  return r.solved;
}

void main() {
  test('solving extends the run', () {
    final r = _run();
    r.tick(30);
    final before = r.remaining;
    r.onSolved();
    expect(r.remaining, greaterThan(before));
  });

  test('every run terminates - no infinite loop for a fast player', () {
    // A flat bonus made anyone under ~12s/level immortal, which would
    // destroy the leaderboard. Decay must bound even a very fast player.
    // decay must bound even an inhumanly fast player, so the run ENDS
    // rather than hitting the simulator's guard rail
    expect(_simulate(6), lessThan(200));
    expect(_simulate(3), lessThan(5000));
  });

  test('skill is rewarded: faster play means a longer run', () {
    final slow = _simulate(20);
    final mid = _simulate(12);
    final fast = _simulate(8);
    expect(mid, greaterThan(slow));
    expect(fast, greaterThan(mid));
  });

  test('running out of time ends the run', () {
    final r = _run();
    expect(r.tick(999), isTrue);
    expect(r.ended, isTrue);
    expect(r.remaining, 0);
  });

  test('a rewarded continue revives the run exactly once', () {
    final r = _run()..tick(999);
    expect(r.canContinue, isTrue);
    expect(r.useContinue(), isTrue);
    expect(r.ended, isFalse);
    r.tick(999);
    expect(r.canContinue, isFalse);
    expect(r.useContinue(), isFalse);
  });

  test('a hint costs time and can end the run', () {
    final r = _run();
    r.tick(115); // 5s left
    r.onHint(); // costs 10s
    expect(r.ended, isTrue);
  });
}
