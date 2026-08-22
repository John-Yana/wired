import 'package:test/test.dart';
import 'package:rewire/data/level.dart';
import 'package:rewire/game/board_state.dart';

/// Hand-built micro-levels for the rules that are hard to isolate in a real
/// board. Rewritten for the LEG model - the previous version keyed wires by
/// colour and could not express splitters at all.
Level _strip(List<CellKind> cells, {required int demand}) {
  final w = cells.length;
  final colour = List<int>.filled(w, -1);
  colour[0] = 0;
  colour[w - 1] = 0;
  return Level(
    id: 1,
    chapter: 1,
    indexInChapter: 1,
    w: w,
    h: 1,
    kind: [cells],
    colour: [colour],
    sinkPolarityAt: {Coord(0, w - 1): demand},
    endpoints: {
      0: (const Coord(0, 0), [Coord(0, w - 1)])
    },
    splitters: const {0: null},
    triggers: const {},
    timeLimit: 90,
    meta: const LevelMeta(
        difficulty: 1,
        wires: 1,
        inverters: 0,
        gates: 0,
        blocks: 0,
        cells: 4,
        splitters: 0,
        triggers: 0,
        solverNodes: 1,
        unique: true,
        shape: 'open'),
    solution: const {},
  );
}

void _draw(BoardState b, List<Coord> cells) {
  b.beginDrag(cells.first);
  for (final c in cells.skip(1)) {
    b.extendTo(c);
  }
  b.endDrag();
}

void main() {
  test('polarity flips on each inverter crossed', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.inverter,
      CellKind.empty,
      CellKind.sink,
    ], demand: -1);

    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1), Coord(0, 2), Coord(0, 3)]);

    expect(b.legEndPolarity(0, 0), -1);
    expect(b.checkWin().won, isTrue);
  });

  test('a bulb wanting + is not satisfied by a - arrival', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.inverter,
      CellKind.empty,
      CellKind.sink,
    ], demand: 1);

    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1), Coord(0, 2), Coord(0, 3)]);

    final r = b.checkWin();
    expect(r.won, isFalse);
    expect(r.failure, WinFailure.polarity);
  });

  test('completing on the sink counts exactly one stroke', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.empty,
      CellKind.empty,
      CellKind.sink,
    ], demand: 1);

    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1), Coord(0, 2), Coord(0, 3)]);

    expect(b.strokes, 1);
    expect(b.checkWin().won, isTrue);
  });

  test('undo restores the complete board snapshot', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.empty,
      CellKind.empty,
      CellKind.sink,
    ], demand: 1);
    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1), Coord(0, 2), Coord(0, 3)]);
    expect(b.checkWin().won, isTrue);

    expect(b.undo(), isTrue);
    expect(b.paths, isEmpty);
    expect(b.strokes, 0);
    expect(b.usedUndoOrReset, isTrue);
  });

  test('undo after reset restores the routed board', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.empty,
      CellKind.empty,
      CellKind.sink,
    ], demand: 1);
    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1), Coord(0, 2), Coord(0, 3)]);
    b.reset();
    expect(b.paths, isEmpty);

    expect(b.undo(), isTrue);
    expect(b.checkWin().won, isTrue);
    expect(b.usedUndoOrReset, isTrue);
  });

  test('a wire may not be drawn backwards from the bulb', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.empty,
      CellKind.empty,
      CellKind.sink,
    ], demand: 1);

    final b = BoardState(lvl);
    expect(b.beginDrag(const Coord(0, 3)), isFalse);
  });

  test('an incomplete board reports WHY, never silently', () {
    final lvl = _strip([
      CellKind.source,
      CellKind.empty,
      CellKind.empty,
      CellKind.sink,
    ], demand: 1);

    final b = BoardState(lvl);
    final r = b.checkWin();
    expect(r.won, isFalse);
    expect(r.message, isNotEmpty);
    expect(r.failure, WinFailure.unconnected);
  });

  test('coverage requires every cell, not just a connection', () {
    // 2x2 with the wire only covering the top row
    final lvl = Level(
      id: 2,
      chapter: 1,
      indexInChapter: 1,
      w: 2,
      h: 2,
      kind: const [
        [CellKind.source, CellKind.sink],
        [CellKind.empty, CellKind.empty],
      ],
      colour: const [
        [0, 0],
        [-1, -1],
      ],
      sinkPolarityAt: {const Coord(0, 1): 1},
      endpoints: {
        0: (const Coord(0, 0), [const Coord(0, 1)])
      },
      splitters: const {0: null},
      triggers: const {},
      timeLimit: 90,
      meta: const LevelMeta(
          difficulty: 1,
          wires: 1,
          inverters: 0,
          gates: 0,
          blocks: 0,
          cells: 4,
          splitters: 0,
          triggers: 0,
          solverNodes: 1,
          unique: true,
          shape: 'open'),
      solution: const {},
    );

    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1)]);

    final r = b.checkWin();
    expect(r.won, isFalse, reason: 'two cells are still empty');
    expect(r.failure, WinFailure.coverage);
  });

  test('a finished wire is solid - a stray drag cannot destroy it', () {
    // 2x3: two wires, the second tries to cross the first
    final lvl = Level(
      id: 3,
      chapter: 1,
      indexInChapter: 1,
      w: 3,
      h: 2,
      kind: const [
        [CellKind.source, CellKind.empty, CellKind.sink],
        [CellKind.source, CellKind.empty, CellKind.sink],
      ],
      colour: const [
        [0, -1, 0],
        [1, -1, 1],
      ],
      sinkPolarityAt: {const Coord(0, 2): 1, const Coord(1, 2): 1},
      endpoints: {
        0: (const Coord(0, 0), [const Coord(0, 2)]),
        1: (const Coord(1, 0), [const Coord(1, 2)]),
      },
      splitters: const {0: null, 1: null},
      triggers: const {},
      timeLimit: 90,
      meta: const LevelMeta(
          difficulty: 1,
          wires: 2,
          inverters: 0,
          gates: 0,
          blocks: 0,
          cells: 6,
          splitters: 0,
          triggers: 0,
          solverNodes: 1,
          unique: true,
          shape: 'open'),
      solution: const {},
    );

    final b = BoardState(lvl);
    _draw(b, const [Coord(0, 0), Coord(0, 1), Coord(0, 2)]);
    expect(b.legComplete(0, 0), isTrue);

    // wire 1 tries to run up through wire 0's middle cell
    b.beginDrag(const Coord(1, 0));
    b.extendTo(const Coord(1, 1));
    final crossed = b.extendTo(const Coord(0, 1));

    expect(crossed, isFalse, reason: 'finished wires are solid');
    expect(b.legComplete(0, 0), isTrue, reason: 'wire 0 survived');
  });

  test('only the owning cable color may cross a diamond', () {
    final lvl = Level(
      id: 4,
      chapter: 1,
      indexInChapter: 1,
      w: 3,
      h: 2,
      kind: const [
        [CellKind.source, CellKind.inverter, CellKind.sink],
        [CellKind.source, CellKind.empty, CellKind.sink],
      ],
      colour: const [
        [0, -1, 0],
        [1, -1, 1],
      ],
      sinkPolarityAt: {const Coord(0, 2): -1, const Coord(1, 2): 1},
      endpoints: {
        0: (const Coord(0, 0), [const Coord(0, 2)]),
        1: (const Coord(1, 0), [const Coord(1, 2)]),
      },
      splitters: const {0: null, 1: null},
      triggers: const {},
      timeLimit: 90,
      meta: const LevelMeta(
          difficulty: 4,
          wires: 2,
          inverters: 1,
          gates: 0,
          blocks: 0,
          cells: 6,
          splitters: 0,
          triggers: 0,
          solverNodes: 4,
          unique: true,
          shape: 'open'),
      solution: {
        const LegKey(0, 0): [const Coord(0, 0), const Coord(0, 1), const Coord(0, 2)],
        const LegKey(1, 0): [const Coord(1, 0), const Coord(1, 1), const Coord(1, 2)],
      },
    );

    final b = BoardState(lvl);
    b.beginDrag(const Coord(1, 0));
    expect(b.extendTo(const Coord(1, 1)), isFalse,
        reason: 'red cable cannot cross the blue diamond');
    b.endDrag();

    b.beginDrag(const Coord(0, 0));
    expect(b.extendTo(const Coord(0, 1)), isTrue,
        reason: 'blue cable owns this diamond');
    expect(b.legEndPolarity(0, 0), -1,
        reason: 'crossing the diamond still flips polarity');
  });
}
