import 'package:shared_preferences/shared_preferences.dart';

/// AD DEBT — rewards granted offline, paid for later.
///
/// The problem: some levels are provably unsolvable without a specific tool
/// (see tools/mustpush.py and tools/musthelp.py). A player on a plane or the
/// Underground can't load a rewarded video, and blocking them earns nothing —
/// that impression was never going to fill. Locking them out just converts a
/// commute into a one-star review.
///
/// The policy: grant the reward, remember the debt, collect it at the next
/// natural break once there's a connection.
///
/// Guard rails, because a backlog dump is the fastest way to get uninstalled:
///   * collected ONLY at level completion, never mid-puzzle
///   * one at a time — never a queue dump
///   * hard cap (default 3)
///   * never during a Rush run; that clock is the player's, not ours
class AdDebt {
  AdDebt({this.maxDebt = 3});

  static const _key = 'rewire_ad_debt';

  /// A player who has been offline for a long session could otherwise rack up
  /// a dozen owed ads and get buried on reconnect.
  final int maxDebt;

  int _debt = 0;
  int get debt => _debt;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _debt = p.getInt(_key) ?? 0;
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_key, _debt);
  }

  /// A reward was granted without an ad being shown (no fill / offline).
  Future<void> owe(String reason) async {
    if (_debt >= maxDebt) return;
    _debt++;
    await _save();
  }

  /// True if a make-up ad should be shown right now.
  ///
  /// [online] and [atLevelBreak] are both required: we never interrupt a
  /// puzzle, and we never try to show an ad we can't load.
  bool shouldSettle(
      {required bool online,
      required bool atLevelBreak,
      required bool inRush}) {
    return _debt > 0 && online && atLevelBreak && !inRush;
  }

  /// Mark one debt as paid. Call after the make-up ad actually completes —
  /// if it fails to load, the debt stays owed.
  Future<void> settleOne() async {
    if (_debt <= 0) return;
    _debt--;
    await _save();
  }

  Future<void> clear() async {
    _debt = 0;
    await _save();
  }
}
