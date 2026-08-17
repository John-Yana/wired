import 'level.dart';

/// Pure scoring rules - no Flutter, no storage, so they can be tested
/// headlessly with `dart test`.
class Scoring {
  /// Par is one drag per LEG, not per colour.
  ///
  /// Counting colours made 3 stars mathematically impossible on every
  /// splitter level: a split wire needs a trunk plus one drag per branch, so
  /// the player could never match a par of 1.
  static int parFor(Level level) => level.allLegs.length;

  /// Stars: 3 = at or under par with no hints, 2 = up to 2 over, else 1.
  /// Any hint caps the result at 1 - a hint is help, and the score says so.
  static int starsFor(Level level, {required int strokes, required int hints}) {
    if (hints > 0) return 1;
    final over = strokes - parFor(level);
    if (over <= 0) return 3;
    if (over <= 2) return 2;
    return 1;
  }
}
