import 'level.dart';

/// DAILY CHALLENGE
///
/// Two hard requirements shaped this design:
///
///  1. Every player must get the SAME puzzle on the same date, otherwise a
///     streak is meaningless and a leaderboard is impossible.
///  2. It must work OFFLINE - consistent with the connectivity policy. A
///     server-issued daily would break on the Tube, which is peak play time.
///
/// Both are satisfied by deriving the level deterministically from the date
/// itself. No server call, no sync, no failure mode. The server is only
/// needed for the *leaderboard*, which is a bonus rather than a dependency.
class Daily {
  /// Days since epoch in LOCAL time.
  ///
  /// Deliberately local, not UTC: a player in Dublin and a player in Sydney
  /// should each get "today's" puzzle when it is today for them. Using UTC
  /// would roll the puzzle over at 1am local for Irish players in summer.
  static int dayNumber(DateTime now) {
    final local = DateTime(now.year, now.month, now.day);
    return local.difference(DateTime(2024, 1, 1)).inDays;
  }

  /// Weekly difficulty rhythm. Monday is a gentle re-entry, the week ramps,
  /// and the weekend carries the hardest puzzles - people have more time and
  /// more appetite for a fight on a Saturday.
  ///
  /// Values are percentile windows into the difficulty-sorted pool.
  static const _bands = <int, (int, int)>{
    0: (0, 30), // Mon
    1: (15, 45), // Tue
    2: (25, 55), // Wed
    3: (35, 70), // Thu
    4: (45, 80), // Fri
    5: (60, 100), // Sat
    6: (55, 95), // Sun
  };

  /// Day 0 (2024-01-01) was a Monday, so weekday = (day + 1) % 7 with
  /// Monday == 0.
  static int weekdayOf(int day) => (day + 1) % 7;

  /// Deterministic Fisher-Yates using a seeded LCG.
  ///
  /// Dart's `hashCode` and `Random` without a seed are NOT stable across
  /// platforms or runs, which would give two players different dailies. This
  /// is written out explicitly so the sequence is identical everywhere.
  static List<int> _shuffled(List<int> pool, int seed0) {
    final order = List<int>.of(pool);
    var seed = seed0 & 0xFFFFFFFF;
    for (var i = order.length - 1; i > 0; i--) {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      final j = seed % (i + 1);
      final t = order[i];
      order[i] = order[j];
      order[j] = t;
    }
    return order;
  }

  /// Index into the DIFFICULTY-SORTED pool for a given day.
  ///
  /// Why not `day % poolSize`: the vault is ordered by difficulty, so plain
  /// modulo would serve a fortnight of trivial puzzles then a fortnight of
  /// brutal ones. Verified - naive modulo gives difficulties 1,1,1,2,2,2 for
  /// the first week.
  ///
  /// Instead each weekday draws from its own difficulty band, and within
  /// that band walks a deterministic permutation so a puzzle does not repeat
  /// until the whole band has been used.
  static int indexForDay(int day, int poolSize) {
    final dow = weekdayOf(day);
    final (lo, hi) = _bands[dow]!;
    final loI = (poolSize * lo) ~/ 100;
    final hiI = ((poolSize * hi) ~/ 100).clamp(loI + 1, poolSize);
    final pool = [for (var i = loI; i < hiI; i++) i];

    final week = day ~/ 7;
    final cycle = week ~/ pool.length;
    final pos = week % pool.length;
    final order = _shuffled(pool, (dow * 2654435761) ^ (cycle * 40503));
    return order[pos];
  }

  /// Today's puzzle. Tutorials (negative ids) are never eligible.
  ///
  /// The pool is sorted by difficulty here so the weekday bands mean what
  /// they say, regardless of the order levels arrive in.
  static Level forDate(List<Level> levels, DateTime now) {
    final pool = levels.where((l) => l.id > 0).toList()
      ..sort((a, b) => a.meta.difficulty.compareTo(b.meta.difficulty));
    return pool[indexForDay(dayNumber(now), pool.length)];
  }
}

/// Result of evaluating a streak against today's date.
enum StreakState {
  /// Already completed today - nothing to do.
  doneToday,

  /// Played yesterday (or this is the first ever) - a win today extends it.
  active,

  /// Missed exactly one day. The streak is recoverable with insurance.
  recoverable,

  /// Missed two or more days. Gone.
  broken,
}

class StreakStatus {
  final int current;
  final int best;
  final StreakState state;
  final int missedDays;

  const StreakStatus({
    required this.current,
    required this.best,
    required this.state,
    required this.missedDays,
  });
}
