import 'package:shared_preferences/shared_preferences.dart';

import 'level.dart';
import 'scoring.dart';

/// STARS AND PAR
///
/// Flow Free grades on "fewest moves". That does not work here, and it is
/// worth writing down why so nobody re-adds it later:
///
/// Because every non-block cell must be covered exactly once, the total
/// number of cells used is IDENTICAL in every valid solution. Verified
/// empirically against the vault - of 40 levels with multiple solutions,
/// zero showed any variation in total path length. A "shortest path" par is
/// mathematically impossible.
///
/// So par counts DRAGS (strokes) instead:
///   par            = number of wires  (one clean drag each)
///   3 stars        = solved in <= par drags, no hints
///   2 stars        = solved in <= 2x par drags, no hints
///   1 star         = anything else, or any hinted solve
///
/// This rewards planning the route before you draw it, which is the actual
/// skill the game trains. It also gives completionists a reason to replay a
/// level they already beat - tripling content from the same 500 levels.
class Progress {
  static int parFor(Level level) => Scoring.parFor(level);

  static int starsFor(Level level,
          {required int strokes, required int hints}) =>
      Scoring.starsFor(level, strokes: strokes, hints: hints);

  static String _key(int levelId) => 'rewire_best_$levelId';

  static Future<int> best(int levelId) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_key(levelId)) ?? 0;
  }

  /// Stores the score only if it beats the previous best. Returns true when
  /// this run was a new personal best.
  static Future<bool> record(int levelId, int stars) async {
    final p = await SharedPreferences.getInstance();
    final prev = p.getInt(_key(levelId)) ?? 0;
    if (stars > prev) {
      await p.setInt(_key(levelId), stars);
      return prev > 0;
    }
    return false;
  }

  static Future<int> totalStars(List<Level> levels) async {
    final p = await SharedPreferences.getInstance();
    var t = 0;
    for (final l in levels) {
      if (l.id < 0) continue; // tutorials don't score
      t += p.getInt(_key(l.id)) ?? 0;
    }
    return t;
  }

  static Future<Map<int, int>> allStars(List<Level> levels) async {
    final p = await SharedPreferences.getInstance();
    return {
      for (final l in levels)
        if (l.id > 0) l.id: p.getInt(_key(l.id)) ?? 0,
    };
  }
}
