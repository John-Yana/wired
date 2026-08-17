import 'package:test/test.dart';
import 'package:rewire/data/level.dart';
import 'package:rewire/data/scoring.dart';

/// A single-wire strip, optionally with a splitter so par can be checked
/// against LEGS rather than colours.
Level _lvl({int wires = 1, bool split = false}) {
  final endpoints = <int, (Coord, List<Coord>)>{};
  final splitters = <int, Coord?>{};
  for (var i = 0; i < wires; i++) {
    endpoints[i] = split
        ? (const Coord(0, 0), [const Coord(0, 3), const Coord(0, 4)])
        : (const Coord(0, 0), [const Coord(0, 4)]);
    splitters[i] = split ? const Coord(0, 2) : null;
  }
  return Level(
    id: 1,
    chapter: 1,
    indexInChapter: 1,
    w: 5,
    h: 1,
    kind: const [
      [
        CellKind.source,
        CellKind.empty,
        CellKind.splitter,
        CellKind.sink,
        CellKind.sink
      ]
    ],
    colour: const [
      [0, -1, -1, 0, 0]
    ],
    sinkPolarityAt: {const Coord(0, 3): 1, const Coord(0, 4): 1},
    endpoints: endpoints,
    splitters: splitters,
    triggers: const {},
    timeLimit: 90,
    meta: const LevelMeta(
        difficulty: 1,
        wires: 1,
        inverters: 0,
        gates: 0,
        blocks: 0,
        cells: 5,
        splitters: 0,
        triggers: 0,
        solverNodes: 1,
        unique: true,
        shape: 'open'),
    solution: const {},
  );
}

void main() {
  test('par counts one drag per wire when nothing splits', () {
    expect(Scoring.parFor(_lvl(wires: 3)), 3);
  });

  test('par counts LEGS on a splitter level, not colours', () {
    // trunk + two branches = 3 drags, even though it is one colour
    expect(Scoring.parFor(_lvl(split: true)), 3);
  });

  test('3 stars only for a clean run at or under par', () {
    final l = _lvl(wires: 3);
    expect(Scoring.starsFor(l, strokes: 3, hints: 0), 3);
    expect(Scoring.starsFor(l, strokes: 2, hints: 0), 3);
    expect(Scoring.starsFor(l, strokes: 4, hints: 0), 2);
    expect(Scoring.starsFor(l, strokes: 6, hints: 0), 1);
  });

  test('any hint caps the score at 1 star', () {
    expect(Scoring.starsFor(_lvl(wires: 3), strokes: 3, hints: 1), 1);
  });
}
