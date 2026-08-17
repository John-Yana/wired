import 'package:shared_preferences/shared_preferences.dart';

import '../data/daily.dart';

/// Streak bookkeeping.
///
/// The rules, kept deliberately simple because streak logic is where these
/// systems usually get subtly wrong:
///
///   completed today          -> nothing changes, already banked
///   last completed yesterday -> a win today makes it current + 1
///   missed exactly one day   -> RECOVERABLE: one rewarded video restores it
///   missed two or more days  -> broken, resets to 1 on the next win
///
/// Why only a one-day grace: insurance has to feel like a rescue, not a
/// cheat code. If any gap were recoverable the streak would stop meaning
/// anything and the ad placement would lose its urgency - and urgency is
/// exactly why this is the highest-intent rewarded slot in the game.
class StreakService {
  static const _kCurrent = 'rewire_streak_current';
  static const _kBest = 'rewire_streak_best';
  static const _kLastDay = 'rewire_streak_last_day';
  static const _kInsuredDay = 'rewire_streak_insured_day';

  /// Evaluate the streak as of [now] without mutating anything.
  static Future<StreakStatus> status(DateTime now) async {
    final p = await SharedPreferences.getInstance();
    final today = Daily.dayNumber(now);
    final current = p.getInt(_kCurrent) ?? 0;
    final best = p.getInt(_kBest) ?? 0;
    final last = p.getInt(_kLastDay);

    if (last == null) {
      return StreakStatus(
          current: current,
          best: best,
          state: StreakState.active,
          missedDays: 0);
    }

    final gap = today - last;
    final state = switch (gap) {
      <= 0 => StreakState.doneToday, // already completed today
      1 => StreakState.active, // played yesterday
      2 => StreakState.recoverable, // missed exactly one day
      _ => StreakState.broken,
    };

    return StreakStatus(
      current: current,
      best: best,
      state: state,
      missedDays: gap > 1 ? gap - 1 : 0,
    );
  }

  /// Record a daily-challenge completion. Returns the new streak length.
  static Future<int> recordCompletion(DateTime now) async {
    final p = await SharedPreferences.getInstance();
    final today = Daily.dayNumber(now);
    final last = p.getInt(_kLastDay);
    var current = p.getInt(_kCurrent) ?? 0;

    if (last == today) return current; // idempotent - already banked today

    final insured = p.getInt(_kInsuredDay);
    final gap = last == null ? 1 : today - last;

    if (last == null) {
      current = 1;
    } else if (gap == 1 || insured == today) {
      // consecutive, or the break was paid off with insurance today
      current += 1;
    } else {
      current = 1; // streak was broken
    }

    await p.setInt(_kCurrent, current);
    await p.setInt(_kLastDay, today);
    final best = p.getInt(_kBest) ?? 0;
    if (current > best) await p.setInt(_kBest, current);
    return current;
  }

  /// Player watched a rewarded video to save a one-day lapse.
  ///
  /// This does NOT complete the daily - it only bridges the gap so that
  /// completing today continues the streak instead of resetting it. They
  /// still have to solve the puzzle, which is the point: the ad buys a
  /// second chance, not a free win.
  static Future<bool> applyInsurance(DateTime now) async {
    final s = await status(now);
    if (s.state != StreakState.recoverable) return false;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kInsuredDay, Daily.dayNumber(now));
    return true;
  }

  /// Has today's daily already been completed?
  static Future<bool> completedToday(DateTime now) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_kLastDay) == Daily.dayNumber(now);
  }

  /// Testing seam.
  static Future<void> debugSeed({
    required int current,
    required int best,
    required int lastDay,
  }) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kCurrent, current);
    await p.setInt(_kBest, best);
    await p.setInt(_kLastDay, lastDay);
  }
}
