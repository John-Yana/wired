import 'dart:io';
import 'package:test/test.dart';
import 'package:rewire/data/level.dart';
import 'package:rewire/game/board_state.dart';

/// Runs the Dart rules engine against the REAL 5,082-level campaign.
///
/// This is the test that matters for the port: if the Dart engine disagrees
/// with the generator on even one level, the app ships a board the player
/// cannot solve. Parsing alone is not enough - every shipped solution must
/// actually WIN under Dart's own rules.
/// Replay a shipped solution the way the player draws it, so cascade triggers
/// fire in order.
///
/// ORDER MATTERS. A trigger rewrites cells on OTHER wires and retracts any
/// wire sitting on them, so drawing the legs in the wrong sequence tears up
/// work you already did. Legs that FIRE triggers are drawn first, then the
/// rest — which is exactly the "route one wire to create what another needs"
/// lesson the mechanic is built around.
void _replay(BoardState b, Level l) {
  final fires = <LegKey>[];
  final rest = <LegKey>[];
  for (final key in l.allLegs) {
    final path = l.solution[key] ?? const <Coord>[];
    final hitsTrigger = path.any((c) => l.triggers.containsKey(c));
    (hitsTrigger ? fires : rest).add(key);
  }
  for (final key in [...fires, ...rest]) {
    final path = l.solution[key];
    if (path == null) continue;
    final acc = <Coord>[];
    for (final cell in path) {
      acc.add(cell);
      b.paths[key] = List.of(acc);
      b.fireTriggerForReplay(cell, key);
    }
  }
}

void main() {
  late LevelRepository repo;

  setUpAll(() {
    final raw = File('assets/levels/levels.json').readAsStringSync();
    repo = LevelRepository()..loadFromString(raw);
  });

  test('every level parses', () {
    expect(repo.count, greaterThan(5000));
  });

  test('splitter levels expose the right legs', () {
    final withSplit =
        repo.levels.where((l) => l.splitters.values.any((v) => v != null));
    expect(withSplit, isNotEmpty);
    for (final l in withSplit.take(50)) {
      for (final col in l.colours) {
        if (l.splitterOf(col) == null) continue;
        // trunk + one leg per sink
        expect(l.legsOf(col).length, l.sinksOf(col).length + 1);
      }
    }
  });

  test('solution leg keys match the legs the engine expects', () {
    for (final l in repo.levels) {
      final want = l.allLegs.map((k) => k.toString()).toSet();
      final got = l.solution.keys.map((k) => k.toString()).toSet();
      expect(got, want, reason: 'level ${l.id} leg keys');
    }
  });

  test('every shipped solution WINS under the Dart rules', () {
    var wins = 0;
    var needTool = 0;
    final failures = <String>[];

    for (final l in repo.levels) {
      final b = BoardState(l);

      // levels built around a tool must have it used first
      final req = l.required;
      if (req != null) {
        needTool++;
        switch (req.tool) {
          case 'fitter':
            b.live[req.cell.r][req.cell.c] = CellKind.empty;
            b.live[req.dest!.r][req.dest!.c] = CellKind.block;
          case 'sparks':
            b.live[req.cell.r][req.cell.c] = CellKind.empty;
          default:
            b.live[req.cell.r][req.cell.c] = CellKind.empty;
        }
      }

      // Replay the solution as the PLAYER would - leg by leg, cell by cell -
      // so cascade triggers fire in order. Dumping the paths in wholesale
      // skips trigger effects, which change polarity mid-solve.
      _replay(b, l);
      final res = b.checkWin();
      if (res.won) {
        wins++;
      } else if (failures.length < 12) {
        failures.add('level ${l.id}: ${res.failure.name} — ${res.message}');
      }
    }

    expect(failures, isEmpty,
        reason: '$wins/${repo.count} won ($needTool tool levels)\n'
            '${failures.join('\n')}');
    expect(wins, repo.count);
  });

  test('tool levels are NOT winnable before the tool is used', () {
    final toolLevels = repo.levels.where((l) => l.required != null).toList();
    expect(toolLevels.length, greaterThan(90));

    for (final l in toolLevels) {
      final b = BoardState(l);
      _replay(b, l);
      expect(b.checkWin().won, isFalse,
          reason: 'level ${l.id} (${l.required!.tool}) should need its tool');
    }
  });

  test('coverage target equals the free cell count on every level', () {
    for (final l in repo.levels) {
      final b = BoardState(l);
      final (_, need) = b.coverage();
      expect(need, l.fillableCells, reason: 'level ${l.id}');
    }
  });

  test('par counts legs, not colours', () {
    for (final l in repo.levels.take(500)) {
      final b = BoardState(l);
      expect(b.par, l.allLegs.length, reason: 'level ${l.id}');
    }
  });
}
