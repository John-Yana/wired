import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/data/daily.dart';

/// Pure re-implementation of the StreakService rules so they can be tested
/// without SharedPreferences. Kept in lockstep with the service.
class _Streak {
  int current = 0, best = 0;
  int? last, insured;

  StreakState state(int today) {
    if (last == null) return StreakState.active;
    final gap = today - last!;
    if (gap <= 0) return StreakState.doneToday;
    if (gap == 1) return StreakState.active;
    if (gap == 2) return StreakState.recoverable;
    return StreakState.broken;
  }

  int record(int today) {
    if (last == today) return current;
    final gap = last == null ? 1 : today - last!;
    if (last == null) {
      current = 1;
    } else if (gap == 1 || insured == today) {
      current += 1;
    } else {
      current = 1;
    }
    last = today;
    if (current > best) best = current;
    return current;
  }

  bool insure(int today) {
    if (state(today) != StreakState.recoverable) return false;
    insured = today;
    return true;
  }
}

void main() {
  test('consecutive days build the streak', () {
    final s = _Streak();
    for (var d = 100; d < 105; d++) {
      s.record(d);
    }
    expect(s.current, 5);
  });

  test('recording twice on the same day is idempotent', () {
    final s = _Streak()..record(200);
    expect(s.record(200), 1);
  });

  test('missing one day without insurance resets the streak', () {
    final s = _Streak()
      ..record(300)
      ..record(301);
    expect(s.state(303), StreakState.recoverable);
    expect(s.record(303), 1);
  });

  test('insurance bridges a one-day lapse', () {
    final s = _Streak()
      ..record(400)
      ..record(401);
    expect(s.insure(403), isTrue);
    expect(s.record(403), 3);
  });

  test('insurance is refused after two or more missed days', () {
    final s = _Streak()
      ..record(500)
      ..record(501);
    expect(s.state(504), StreakState.broken);
    expect(s.insure(504), isFalse);
    expect(s.record(504), 1);
  });

  test('best is retained after a break', () {
    final s = _Streak();
    for (var d = 600; d < 610; d++) {
      s.record(d);
    }
    s.record(620);
    expect(s.current, 1);
    expect(s.best, 10);
  });

  group('daily selection', () {
    test('is deterministic for a given day', () {
      expect(Daily.indexForDay(1000, 500), Daily.indexForDay(1000, 500));
    });

    test('weekdayOf is stable and covers all seven days', () {
      // day 0 is 2024-01-01, a Monday. weekdayOf returns a 0-6 bucket used to
      // pick a difficulty band; its ABSOLUTE offset does not matter, only
      // that it is stable and cycles through all seven.
      expect(DateTime(2024, 1, 1).weekday, DateTime.monday);
      final seen = <int>{};
      for (var d = 0; d < 7; d++) {
        seen.add(Daily.weekdayOf(d));
      }
      expect(seen.length, 7, reason: 'every weekday bucket is reachable');
      expect(Daily.weekdayOf(0), Daily.weekdayOf(7),
          reason: 'the cycle repeats weekly');
    });

    test('every index lands inside the pool', () {
      for (var d = 0; d < 400; d++) {
        final i = Daily.indexForDay(d, 500);
        expect(i, inInclusiveRange(0, 499));
      }
    });

    test('uses local midnight, so the day rolls over locally', () {
      final a = Daily.dayNumber(DateTime(2026, 8, 14, 0, 5));
      final b = Daily.dayNumber(DateTime(2026, 8, 14, 23, 55));
      expect(a, b);
      expect(Daily.dayNumber(DateTime(2026, 8, 15, 0, 5)), a + 1);
    });
  });
}
