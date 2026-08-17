import 'package:shared_preferences/shared_preferences.dart';

import 'daily.dart';
import 'level.dart';

/// DAILY RUN: Multi-level streak challenge
///
/// Instead of a single puzzle, the daily now presents 3-5 consecutive levels
/// of escalating difficulty. Complete them all in one session to continue
/// your streak. Quit or lose and the daily is forfeit (but you can retry).
///
/// Design rationale:
///  - Single-level dailies made the challenge feel too fleeting
///  - A run of 3-5 creates a satisfying effort arc that rewards persistence
///  - Difficulty escalation teaches deeper mechanics
///  - Retry loop keeps the player engaged if they get stuck partway
///  - Streak only awards on COMPLETE run, making the commitment real
class DailyRun {
  static const _kDailyRunSequence = 'rewire_daily_run_sequence';
  static const _kDailyRunProgress = 'rewire_daily_run_progress';

  /// Select today's run: a sequence of 3-5 levels of escalating difficulty.
  ///
  /// Deterministic from the date so all players tackle the same run.
  /// Levels are picked from the difficulty-sorted pool with ascending
  /// difficulty and at least 2 wires each (no tutorial boards).
  static List<Level> forDate(List<Level> allLevels, DateTime now) {
    final pool = allLevels
        .where((l) => l.id > 0 && l.meta.wires >= 2) // only campaign, multi-wire
        .toList()
      ..sort((a, b) => a.meta.difficulty.compareTo(b.meta.difficulty));

    if (pool.isEmpty) return [];

    final day = Daily.dayNumber(now);
    final seed = day * 1103515245 + 12345;
    final rng = _seededRandom(seed);

    // Pick 3-5 levels with ascending difficulty
    final count = 3 + (seed % 3); // 3, 4, or 5
    final run = <Level>[];

    // Distribute difficulty bands: spread across the pool
    final bandSize = (pool.length / (count + 1)).ceil();
    for (var i = 0; i < count; i++) {
      final lo = i * bandSize;
      final hi = ((i + 1) * bandSize).clamp(0, pool.length);
      if (lo < hi) {
        final idx = lo + (rng() % (hi - lo));
        run.add(pool[idx]);
      }
    }

    return run;
  }

  /// Get the current run progress for today.
  static Future<DailyRunProgress> progress(
      List<Level> allLevels, DateTime now) async {
    final p = await SharedPreferences.getInstance();
    final run = forDate(allLevels, now);
    final sequence = p.getStringList(_kDailyRunSequence) ?? [];
    final completed = p.getStringList(_kDailyRunProgress) ?? [];

    // New day or sequence changed
    if (sequence.map((s) => s.toString()).join(',') !=
        run.map((l) => l.id.toString()).join(',')) {
      return DailyRunProgress(
        run: run,
        completed: [],
        currentIndex: 0,
      );
    }

    // Same day - restore progress
    final completedIds = completed.map((s) => int.tryParse(s) ?? -1).toList();
    final currentIdx = completedIds.length < run.length ? completedIds.length : 0;

    return DailyRunProgress(
      run: run,
      completed: [for (final id in completedIds) run.firstWhere((l) => l.id == id)],
      currentIndex: currentIdx,
    );
  }

  /// Record completion of a level in the run. Returns true if the full run
  /// is now complete.
  static Future<bool> recordLevelCompletion(
    List<Level> allLevels,
    DateTime now,
    int levelId,
  ) async {
    final p = await SharedPreferences.getInstance();
    final run = forDate(allLevels, now);
    final currentProgress = await progress(allLevels, now);

    // Validate: can only complete the current level
    if (currentProgress.currentIndex >= run.length) return false;
    final current = run[currentProgress.currentIndex];
    if (current.id != levelId) return false;

    // Update progress
    final completed = [
      ...currentProgress.completed.map((l) => l.id.toString()),
      levelId.toString(),
    ];

    await p.setStringList(
      _kDailyRunSequence,
      run.map((l) => l.id.toString()).toList(),
    );
    await p.setStringList(_kDailyRunProgress, completed);

    // If we completed all levels, return true so the caller records streak
    return completed.length >= run.length;
  }

  /// Abandon the current run. Clears progress.
  static Future<void> abandonRun() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kDailyRunSequence);
    await p.remove(_kDailyRunProgress);
  }

  /// Seed-based deterministic random for reproducible level selection.
  static int Function() _seededRandom(int seed0) {
    var seed = seed0 & 0xFFFFFFFF;
    return () {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed;
    };
  }
}

class DailyRunProgress {
  final List<Level> run;
  final List<Level> completed;
  final int currentIndex;

  DailyRunProgress({
    required this.run,
    required this.completed,
    required this.currentIndex,
  });

  bool get isComplete => currentIndex >= run.length;
  Level? get current => currentIndex < run.length ? run[currentIndex] : null;
  int get remaining => run.length - completed.length;
}
