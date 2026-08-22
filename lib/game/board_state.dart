import '../data/level.dart';
import 'sound.dart';

/// Why a board is not finished yet. The game must never fail silently -
/// the player is always told which of the three rules is unmet.
enum WinFailure { none, unconnected, polarity, coverage }

class WinResult {
  final bool won;
  final WinFailure failure;
  final String message;
  const WinResult(this.won, this.failure, this.message);
}

/// Pure Dart rules engine. No Flutter, no Flame, no engine types, so it can
/// be unit-tested headlessly and reused if the renderer changes.
///
/// This is a full rewrite of the earlier version, which keyed wires by COLOUR
/// and therefore could not represent splitters at all (a third of the
/// campaign), had no gates, no triggers and no tools.
class BoardState {
  final Level level;

  /// Live cell kinds. Starts as the level's own grid, then mutates when a
  /// trigger fires or a tool is used.
  late List<List<CellKind>> live;

  /// Drawn wire, keyed by leg.
  final Map<LegKey, List<Coord>> paths = {};

  /// Cells cleared by a tool on a level that did NOT require it. These become
  /// OPTIONAL coverage, so a tool can never make a winnable board unwinnable.
  final Set<Coord> optional = {};

  /// Triggers that have already fired; each fires once.
  final Set<Coord> fired = {};

  /// Cells changed since the last move, for the "NEW" highlight.
  final Set<Coord> recentlyChanged = {};

  int strokes = 0;
  int hintsUsed = 0;
  bool usedUndoOrReset = false;

  LegKey? _drawingKey;
  List<Coord> _drawing = [];

  /// Full board history for the prototype's undo control. A snapshot includes
  /// dynamic cells and trigger state as well as paths: undoing across a
  /// cascade or helper use must put the board back exactly as it was.
  final List<_BoardSnapshot> _history = [];
  static const _historyLimit = 80;

  List<Coord> get drawing => List.unmodifiable(_drawing);
  LegKey? get drawingKey => _drawingKey;
  bool get canUndo => _history.isNotEmpty;

  BoardState(this.level) {
    live = [for (final row in level.kind) List<CellKind>.from(row)];
  }

  void _remember() {
    _history.add(_BoardSnapshot(
      live: [for (final row in live) List<CellKind>.from(row)],
      paths: {for (final e in paths.entries) e.key: List<Coord>.from(e.value)},
      optional: Set<Coord>.from(optional),
      fired: Set<Coord>.from(fired),
      recentlyChanged: Set<Coord>.from(recentlyChanged),
      strokes: strokes,
      hintsUsed: hintsUsed,
      usedUndoOrReset: usedUndoOrReset,
    ));
    if (_history.length > _historyLimit) _history.removeAt(0);
  }

  /// Restore the previous player-visible board state. Undo itself always
  /// marks the run as messy so it cannot earn a perfect three-star score.
  bool undo() {
    if (_history.isEmpty) return false;
    final s = _history.removeLast();
    live = [for (final row in s.live) List<CellKind>.from(row)];
    paths
      ..clear()
      ..addAll(
          {for (final e in s.paths.entries) e.key: List<Coord>.from(e.value)});
    optional
      ..clear()
      ..addAll(s.optional);
    fired
      ..clear()
      ..addAll(s.fired);
    recentlyChanged
      ..clear()
      ..addAll(s.recentlyChanged);
    strokes = s.strokes;
    hintsUsed = s.hintsUsed;
    usedUndoOrReset = true;
    _drawingKey = null;
    _drawing = [];
    return true;
  }

  CellKind kindAt(int r, int c) => live[r][c];
  CellKind kindOf(Coord p) => live[p.r][p.c];

  // ---------------------------------------------------------------- legs ---

  LegKey? occupantLeg(Coord p) {
    for (final e in paths.entries) {
      if (e.value.contains(p)) return e.key;
    }
    if (_drawingKey != null && _drawing.contains(p)) return _drawingKey;
    return null;
  }

  int? occupantColour(Coord p) => occupantLeg(p)?.colour;

  /// Polarity entering a leg. Leg 0 leaves the source at +1; a branch leg
  /// inherits whatever the trunk carried INTO the splitter. That coupling is
  /// what makes splitters interesting: one flip on the trunk moves both sinks.
  int legStartPolarity(int col, int leg) {
    if (leg == 0) return 1;
    final trunk = paths[LegKey(col, 0)];
    if (trunk == null) return 1;
    return _polarityAlong(trunk, 1);
  }

  int _polarityAlong(List<Coord> path, int start) {
    var pol = start;
    for (var i = 1; i < path.length; i++) {
      if (kindOf(path[i]) == CellKind.inverter) pol = -pol;
    }
    return pol;
  }

  /// The signal a leg delivers at its far end.
  int legEndPolarity(int col, int leg) {
    final p = paths[LegKey(col, leg)];
    if (p == null || p.isEmpty) return legStartPolarity(col, leg);
    return _polarityAlong(p, legStartPolarity(col, leg));
  }

  /// A leg is complete when it runs start -> goal AND the route is legal.
  ///
  /// Checking only the endpoints was a real shipped bug: a path that ran
  /// straight through a wall counted as finished, which made levels that are
  /// unsolvable-without-a-tool look winnable without it.
  bool legComplete(int col, int leg) {
    final path = paths[LegKey(col, leg)];
    if (path == null || path.length < 2) return false;
    final legs = level.legsOf(col);
    if (leg >= legs.length) return false;
    final lg = legs[leg];

    if (!(path.first == lg.start && path.last == lg.goal)) return false;

    for (var i = 0; i < path.length; i++) {
      final p = path[i];
      if (!level.inBounds(p.r, p.c)) return false;
      if (kindOf(p) == CellKind.block) return false;
      if (i > 0) {
        final q = path[i - 1];
        if ((q.r - p.r).abs() + (q.c - p.c).abs() != 1) return false;
      }
    }
    return true;
  }

  bool allLegsComplete(int col) {
    final legs = level.legsOf(col);
    for (var i = 0; i < legs.length; i++) {
      if (!legComplete(col, i)) return false;
    }
    return true;
  }

  // ------------------------------------------------------------ coverage ---

  /// (covered, required). Every non-wall cell must be covered exactly once;
  /// cells freed by a tool on a non-required level are optional.
  (int, int) coverage() {
    var need = 0, have = 0;
    for (var r = 0; r < level.h; r++) {
      for (var c = 0; c < level.w; c++) {
        final p = Coord(r, c);
        if (kindAt(r, c) == CellKind.block) continue;
        final filled = occupantLeg(p) != null;
        if (optional.contains(p)) {
          if (filled) {
            need++;
            have++;
          }
          continue;
        }
        need++;
        if (filled) have++;
      }
    }
    return (have, need);
  }

  List<Coord> emptyCells() {
    final out = <Coord>[];
    for (var r = 0; r < level.h; r++) {
      for (var c = 0; c < level.w; c++) {
        final p = Coord(r, c);
        if (kindAt(r, c) == CellKind.block) continue;
        if (optional.contains(p)) continue;
        if (occupantLeg(p) == null) out.add(p);
      }
    }
    return out;
  }

  // ------------------------------------------------------------- drawing ---

  /// Wires flow OUT of a source (or a splitter, where a branch legitimately
  /// begins) - never backwards from the bulb.
  bool beginDrag(Coord p) {
    final k = kindOf(p);
    if (k == CellKind.block) return false;

    if (k == CellKind.sink) return false; // "start from the source"

    if (k == CellKind.source || k == CellKind.splitter) {
      final col = level.colour[p.r][p.c];
      if (col < 0) {
        // a splitter cell carries no colour of its own; find the owner
        for (final c in level.colours) {
          if (level.splitterOf(c) == p) return _beginAt(c, p);
        }
        return false;
      }
      return _beginAt(col, p);
    }

    // grabbing mid-wire truncates that leg back to the grab point
    final key = occupantLeg(p);
    if (key != null) {
      final existing = paths[key]!;
      final idx = existing.indexOf(p);
      if (idx < 0) return false;
      _remember();
      _drawingKey = key;
      _drawing = existing.sublist(0, idx + 1);
      paths.remove(key);
      return true;
    }
    return false;
  }

  bool _beginAt(int col, Coord p) {
    final legs = level.legsOf(col);
    // only legs that START here - a goal is never a valid place to begin
    final candidates = <int>[];
    for (var i = 0; i < legs.length; i++) {
      if (legs[i].start == p) candidates.add(i);
    }
    if (candidates.isEmpty) return false;

    var pick = candidates.firstWhere((i) => !legComplete(col, i),
        orElse: () => candidates.first);

    // a branch cannot be drawn before its trunk exists
    if (pick > 0 && paths[LegKey(col, 0)] == null) return false;

    _remember();
    _drawingKey = LegKey(col, pick);
    paths.remove(_drawingKey);
    _drawing = [p];
    return true;
  }

  bool extendTo(Coord p) {
    final key = _drawingKey;
    if (key == null || _drawing.isEmpty) return false;
    if (!level.inBounds(p.r, p.c)) return false;
    if (kindOf(p) == CellKind.block) return false;

    final last = _drawing.last;
    if (last == p) return false;
    if ((last.r - p.r).abs() + (last.c - p.c).abs() != 1) return false;

    // backtrack over own tail
    if (_drawing.length > 1 && _drawing[_drawing.length - 2] == p) {
      _drawing.removeLast();
      return true;
    }
    if (_drawing.contains(p)) return false;

    final legs = level.legsOf(key.colour);
    final lg = legs[key.leg];
    final isGoal = p == lg.goal;
    final k = kindOf(p);

    // may only enter a source/sink/splitter if it is this leg's goal
    if ((k == CellKind.source ||
            k == CellKind.sink ||
            k == CellKind.splitter) &&
        !isGoal) {
      return false;
    }

    // DIAMOND: only its owning cable color may pass through.
    // The owner is derived from the shipped solution because legacy level
    // files intentionally leave inverter cells uncoloured in the grid.
    if (k == CellKind.inverter) {
      final owner = level.inverterOwnerColour(p);
      if (owner != null && owner != key.colour) return false;
    }

    // GATE: must ARRIVE already carrying the demanded signal
    if (k == CellKind.gatePos || k == CellKind.gateNeg) {
      final pol =
          _polarityAlong(_drawing, legStartPolarity(key.colour, key.leg));
      final need = k == CellKind.gatePos ? 1 : -1;
      if (pol != need) return false;
    }

    // Crossing another wire cuts it - EXCEPT a shared endpoint, and EXCEPT a
    // wire that is already FINISHED. A completed wire is a result the player
    // earned; a stray drag must not destroy it.
    final other = occupantLeg(p);
    if (other != null && other != key) {
      final shared = (k == CellKind.splitter ||
              k == CellKind.source ||
              k == CellKind.sink) &&
          other.colour == key.colour;
      if (!shared) {
        if (legComplete(other.colour, other.leg)) return false;
        final op = paths[other]!;
        final idx = op.indexOf(p);
        final cut = op.sublist(0, idx);
        if (cut.length < 2) {
          paths.remove(other);
        } else {
          paths[other] = cut;
        }
      }
    }

    _drawing.add(p);
    // pip climbs with the length of the wire; a switch bends the pitch
    if (k == CellKind.inverter) {
      Sfx.instance.flip(key.colour,
          _polarityAlong(_drawing, legStartPolarity(key.colour, key.leg)));
    } else {
      Sfx.instance.pip(key.colour, _drawing.length);
    }
    _fireTriggerAt(p, key);

    if (isGoal) {
      if (k == CellKind.sink) Sfx.instance.light(key.colour);
      paths[key] = List.of(_drawing);
      _drawingKey = null;
      _drawing = [];
      strokes++;
    }
    return true;
  }

  /// Crossing a trigger rewrites other cells. The effect always lands away
  /// from the firing wire - a change under a wire that already crossed it is
  /// invisible and pointless.
  void _fireTriggerAt(Coord p, LegKey firing) {
    if (kindOf(p) != CellKind.trigger) return;
    if (fired.contains(p)) return;
    final eff = level.triggers[p];
    if (eff == null) return;
    fired.add(p);
    recentlyChanged.clear();
    var wallOpened = false;
    for (final e in eff) {
      wallOpened = wallOpened ||
          live[e.r][e.c] == CellKind.block && e.newKind == CellKind.empty;
      live[e.r][e.c] = e.newKind;
      recentlyChanged.add(Coord(e.r, e.c));
      // retract any wire the change invalidates
      final occ = occupantLeg(Coord(e.r, e.c));
      if (occ != null && occ != firing) {
        final op = paths[occ]!;
        final ix = op.indexOf(Coord(e.r, e.c));
        if (ix >= 0) {
          final cut = op.sublist(0, ix);
          if (cut.length < 2) {
            paths.remove(occ);
          } else {
            paths[occ] = cut;
          }
        }
      }
    }
    if (wallOpened) Sfx.instance.boom();
  }

  /// Exposed so tests and the demo can replay a stored solution and still
  /// get cascade triggers firing in the right order.
  void fireTriggerForReplay(Coord p, LegKey firing) =>
      _fireTriggerAt(p, firing);

  void endDrag() {
    final key = _drawingKey;
    if (key != null && _drawing.length > 1) {
      paths[key] = List.of(_drawing);
      strokes++;
    }
    _drawingKey = null;
    _drawing = [];
  }

  void reset() {
    _remember();
    paths.clear();
    optional.clear();
    fired.clear();
    recentlyChanged.clear();
    live = [for (final row in level.kind) List<CellKind>.from(row)];
    _drawingKey = null;
    _drawing = [];
    usedUndoOrReset = true;
  }

  // ---------------------------------------------------------------- tools ---

  /// Which tool, if any, this board cannot be finished without.
  String? get requiredTool => level.required?.tool;

  /// How far the digger shoves a block on this board.
  /// A required push is ONE cell (parity flip); an optional boulder push is
  /// TWO (parity preserved). See tools/mustpush.py for the proof.
  int get pushSpan => level.required?.tool == 'fitter' ? 1 : 2;

  /// Legal push directions for the block at [p], as (dr, dc).
  List<(int, int)> pushDirs(Coord p) {
    if (kindOf(p) != CellKind.block) return const [];
    final span = pushSpan;
    final out = <(int, int)>[];
    for (final d in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
      final tr = p.r + span * d.$1, tc = p.c + span * d.$2;
      if (!level.inBounds(tr, tc)) continue;
      var blocked = false;
      for (var i = 1; i <= span; i++) {
        final rr = p.r + i * d.$1, cc = p.c + i * d.$2;
        if (kindAt(rr, cc) != CellKind.empty ||
            occupantLeg(Coord(rr, cc)) != null) {
          blocked = true;
          break;
        }
      }
      if (blocked) continue;

      // on a scripted board, only the push the generator proved out
      final spec = level.required ?? level.boulder;
      if (spec != null && spec.tool == 'fitter') {
        if (!(spec.cell == p && spec.dest == Coord(tr, tc))) continue;
      }
      out.add(d);
    }
    return out;
  }

  /// Shove a block. Returns false if the direction is not legal.
  bool pushBlock(Coord p, (int, int) dir) {
    if (!pushDirs(p).contains(dir)) return false;
    _remember();
    final span = pushSpan;
    final t = Coord(p.r + span * dir.$1, p.c + span * dir.$2);
    Sfx.instance.thud();
    live[p.r][p.c] = CellKind.empty;
    live[t.r][t.c] = CellKind.block;
    recentlyChanged
      ..clear()
      ..add(p)
      ..add(t);
    // On a board built around the push, the freed square is part of the
    // puzzle and MUST be wired. Elsewhere it is optional, so a tool can
    // never make a winnable board unwinnable.
    if (level.required == null && level.boulder == null) optional.add(p);
    return true;
  }

  /// Bomb / breaker: destroy a wall.
  bool clearWall(Coord p) {
    if (kindOf(p) != CellKind.block) return false;
    _remember();
    Sfx.instance.boom();
    live[p.r][p.c] = CellKind.empty;
    recentlyChanged
      ..clear()
      ..add(p);
    if (level.required == null) optional.add(p);
    return true;
  }

  /// Electrician: disable a switch. The cell was never a wall, so it already
  /// counts toward coverage - nothing becomes optional.
  bool disableSwitch(Coord p) {
    if (kindOf(p) != CellKind.inverter) return false;
    _remember();
    live[p.r][p.c] = CellKind.empty;
    recentlyChanged
      ..clear()
      ..add(p);
    return true;
  }

  // ------------------------------------------------------------------ win ---

  WinResult checkWin() {
    final (have, need) = coverage();
    final cols = level.colours;

    final unconnected = cols.where((c) => !allLegsComplete(c)).length;
    if (unconnected > 0) {
      return WinResult(
        false,
        WinFailure.unconnected,
        '$unconnected wire${unconnected > 1 ? 's are' : ' is'} not fully connected yet',
      );
    }

    for (final col in cols) {
      final legs = level.legsOf(col);
      for (var i = 0; i < legs.length; i++) {
        final goal = legs[i].goal;
        if (kindOf(goal) != CellKind.sink) continue; // trunk ends on splitter
        final want = level.sinkPolarityAt[goal];
        if (want == null) continue;
        final got = legEndPolarity(col, i);
        if (got != want) {
          return WinResult(
            false,
            WinFailure.polarity,
            'One wire arrives ${got > 0 ? '+' : '−'} but that node needs '
            '${want > 0 ? '+' : '−'}',
          );
        }
      }
    }

    if (have < need) {
      final gap = need - have;
      return WinResult(
        false,
        WinFailure.coverage,
        'All wires connected — but $gap cell${gap > 1 ? 's are' : ' is'} '
        'still empty. Every cell must be covered.',
      );
    }
    return const WinResult(true, WinFailure.none, 'Solved');
  }

  /// Par is one drag per LEG, not per colour - counting colours made three
  /// stars impossible on every splitter level.
  int get par => level.colours.fold(0, (n, c) => n + level.legsOf(c).length);

  int get stars {
    if (hintsUsed > 0) return 1;
    final over = strokes - par;
    if (over <= 0 && !usedUndoOrReset) return 3;
    if (over <= 2) return 2;
    return 1;
  }

  /// Reveal a couple more cells of one unfinished leg - never the whole
  /// answer, so the player still solves it.
  bool giveHint() {
    for (final key in level.allLegs) {
      final want = level.solution[key];
      if (want == null) continue;
      final have = paths[key] ?? const <Coord>[];
      if (have.length >= want.length) continue;
      _remember();
      final upto = (have.length + 2).clamp(2, want.length);
      final reveal = want.sublist(0, upto);

      /* A hint used to STAMP the correct path straight down without caring
         what was already there, so it could lay a wire on top of another
         wire's cells. The board then looked like a wire crossing a solid
         obstacle, and coverage counted those cells once while two legs
         claimed them - which made the level impossible to finish.

         Retract anything standing on the cells we are about to reveal. */
      for (final cell in reveal) {
        final occ = occupantLeg(cell);
        if (occ == null || occ == key) continue;

        // A splitter/source/sink is SHARED by the trunk and its branches by
        // design - retracting there would tear up the trunk every time a
        // branch is hinted, and the level could never be finished.
        final k = kindOf(cell);
        final shared = (k == CellKind.splitter ||
                k == CellKind.source ||
                k == CellKind.sink) &&
            occ.colour == key.colour;
        if (shared) continue;

        final other = paths[occ]!;
        final ix = other.indexOf(cell);
        if (ix < 0) continue;
        final cut = other.sublist(0, ix);
        if (cut.length < 2) {
          paths.remove(occ);
        } else {
          paths[occ] = cut;
        }
      }

      paths[key] = reveal;

      /* Hints must FIRE TRIGGERS, exactly as dragging does. A cascade
         rewrites cells elsewhere on the board, and the shipped solution
         assumes those rewrites have happened - so a hint that skipped them
         left the board in a state the solution could never satisfy, and the
         level looked unsolvable. */
      for (final cell in reveal) {
        _fireTriggerAt(cell, key);
      }

      hintsUsed++;
      return true;
    }
    return false;
  }

  /// Fill the board from the shipped solution. Used by tests and the demo.
  void applySolution() {
    paths.clear();
    level.solution.forEach((k, v) => paths[k] = List.of(v));
  }
}

class _BoardSnapshot {
  const _BoardSnapshot({
    required this.live,
    required this.paths,
    required this.optional,
    required this.fired,
    required this.recentlyChanged,
    required this.strokes,
    required this.hintsUsed,
    required this.usedUndoOrReset,
  });

  final List<List<CellKind>> live;
  final Map<LegKey, List<Coord>> paths;
  final Set<Coord> optional;
  final Set<Coord> fired;
  final Set<Coord> recentlyChanged;
  final int strokes;
  final int hintsUsed;
  final bool usedUndoOrReset;
}
