import '../data/level.dart';
import 'board_state.dart';

/// The four tools.
///
/// Tools are NOT behind an ad. They start at 3 each and refill one per
/// completed level, because hiding them behind a video meant most players
/// never used them — while 94 levels are unsolvable without a specific one.
/// Rewarded video sells a bigger stack, never access.
enum Helper { bomb, hammer, sparks, fitter }

extension HelperInfo on Helper {
  String get id => switch (this) {
        Helper.bomb => 'bomb',
        Helper.hammer => 'hammer',
        Helper.sparks => 'sparks',
        Helper.fitter => 'fitter',
      };

  String get label => switch (this) {
        Helper.bomb => 'Bomb',
        Helper.hammer => 'Breaker',
        Helper.sparks => 'Electrician',
        Helper.fitter => 'Digger',
      };

  String get blurb => switch (this) {
        Helper.bomb => 'Blasts one wall out of your way.',
        Helper.hammer => 'Walks on and smashes a wall.',
        Helper.sparks => 'Disables one switch for this attempt.',
        Helper.fitter => 'Drives in and pushes a block.',
      };

  String get target => switch (this) {
        Helper.sparks => 'a ◈ switch',
        _ => 'a grey block',
      };

  static Helper? byId(String id) {
    for (final h in Helper.values) {
      if (h.id == id) return h;
    }
    return null;
  }
}

/// What happened when a tool was tapped on a cell.
enum HelperOutcome {
  /// Acted immediately; spend the charge.
  done,

  /// Opened a follow-up choice (the digger's direction arrows). The charge is
  /// spent when that choice is made, so cancelling costs nothing.
  pending,

  /// Wrong cell for this tool; charge untouched.
  wrongTarget,

  /// Right kind of cell, but the tool cannot act (e.g. a block with no room).
  noRoom,
}

class HelperResult {
  final HelperOutcome outcome;
  final String message;
  const HelperResult(this.outcome, this.message);
}

/// Applies a tool to a board. Kept out of the UI so it can be tested
/// headlessly and reused by the Flame layer.
class HelperEngine {
  /// Can this tool do anything at all on this board? Used to grey out the
  /// tray row with a reason, rather than swallowing the tap silently.
  static bool usableHere(Helper h, BoardState b) {
    for (var r = 0; r < b.level.h; r++) {
      for (var c = 0; c < b.level.w; c++) {
        if (validTarget(h, b, Coord(r, c))) return true;
      }
    }
    return false;
  }

  static bool validTarget(Helper h, BoardState b, Coord p) {
    final k = b.kindOf(p);
    return switch (h) {
      Helper.sparks => k == CellKind.inverter,
      Helper.fitter => k == CellKind.block && b.pushDirs(p).isNotEmpty,
      _ => k == CellKind.block,
    };
  }

  /// Apply [h] at [p]. The digger returns `pending` — the caller must then
  /// show direction arrows and call [BoardState.pushBlock].
  static HelperResult apply(Helper h, BoardState b, Coord p) {
    final k = b.kindOf(p);

    switch (h) {
      case Helper.sparks:
        if (k != CellKind.inverter) {
          return const HelperResult(
              HelperOutcome.wrongTarget, "That's not a ◈ switch");
        }
        if (!b.disableSwitch(p)) {
          return const HelperResult(
              HelperOutcome.noRoom, 'Could not disable that switch');
        }
        return const HelperResult(HelperOutcome.done,
            'Switch disabled — it no longer flips your signal');

      case Helper.fitter:
        if (k != CellKind.block) {
          return const HelperResult(
              HelperOutcome.wrongTarget, "That's not a grey block");
        }
        if (b.pushDirs(p).isEmpty) {
          return const HelperResult(
              HelperOutcome.noRoom, 'That block has nowhere to go');
        }
        return const HelperResult(
            HelperOutcome.pending, 'Which way? Tap an arrow');

      case Helper.bomb:
      case Helper.hammer:
        if (k != CellKind.block) {
          return const HelperResult(
              HelperOutcome.wrongTarget, "That's not a grey block");
        }
        if (!b.clearWall(p)) {
          return const HelperResult(
              HelperOutcome.noRoom, 'Could not destroy that wall');
        }
        return HelperResult(HelperOutcome.done,
            h == Helper.bomb ? 'Wall destroyed' : 'Wall smashed');
    }
  }
}

/// Tool inventory. Persisted by the caller.
class Inventory {
  static const startEach = 3;
  static const restockTo = 3;

  final Map<Helper, int> _counts;

  Inventory([Map<Helper, int>? initial])
      : _counts = {
          for (final h in Helper.values) h: initial?[h] ?? startEach,
        };

  int count(Helper h) => _counts[h] ?? 0;
  int get total => Helper.values.fold(0, (n, h) => n + count(h));

  void grant(Helper h, int n) => _counts[h] = count(h) + n;

  bool spend(Helper h) {
    if (count(h) <= 0) return false;
    _counts[h] = count(h) - 1;
    return true;
  }

  /// Called after every completed level: one of each back, up to [restockTo].
  /// This is what replaces the old "watch a video to earn a helper" gate.
  List<Helper> restock() {
    final gained = <Helper>[];
    for (final h in Helper.values) {
      if (count(h) < restockTo) {
        _counts[h] = count(h) + 1;
        gained.add(h);
      }
    }
    return gained;
  }

  /// A level that cannot be finished without a tool must never leave the
  /// player without it — no connection, no ad, no problem.
  bool ensureFor(String? toolId) {
    if (toolId == null) return false;
    final h = HelperInfo.byId(toolId);
    if (h == null) return false;
    if (count(h) > 0) return false;
    grant(h, 1);
    return true;
  }

  Map<String, int> toJson() => {for (final h in Helper.values) h.id: count(h)};

  static Inventory fromJson(Map<String, dynamic>? j) {
    if (j == null) return Inventory();
    return Inventory({
      for (final h in Helper.values) h: (j[h.id] as int?) ?? startEach,
    });
  }
}
