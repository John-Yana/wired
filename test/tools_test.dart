import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/data/level.dart';
import 'package:rewire/game/board_state.dart';
import 'package:rewire/game/helpers.dart';

/// Tools must WORK — on any level, not just the scripted ones.
///
/// The player reported holding 12 tools and none of them doing anything. The
/// rules layer is tested here; the tap plumbing is tested in startup_test.
void main() {
  late LevelRepository repo;

  setUpAll(() {
    repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
  });

  Coord? findWall(BoardState b) {
    for (var r = 0; r < b.level.h; r++) {
      for (var c = 0; c < b.level.w; c++) {
        if (b.kindAt(r, c) == CellKind.block) return Coord(r, c);
      }
    }
    return null;
  }

  Coord? findSwitch(BoardState b) {
    for (var r = 0; r < b.level.h; r++) {
      for (var c = 0; c < b.level.w; c++) {
        if (b.kindAt(r, c) == CellKind.inverter) return Coord(r, c);
      }
    }
    return null;
  }

  test('the BOMB destroys a wall on an ORDINARY level', () {
    final lvl = repo.levels.firstWhere(
        (l) => l.meta.blocks > 0 && l.required == null && l.boulder == null);
    final b = BoardState(lvl);
    final wall = findWall(b)!;

    expect(HelperEngine.validTarget(Helper.bomb, b, wall), isTrue,
        reason: 'a bomb must be usable on any wall, on any level');
    final res = HelperEngine.apply(Helper.bomb, b, wall);
    expect(res.outcome, HelperOutcome.done);
    expect(b.kindOf(wall), CellKind.empty);
  });

  test('the BREAKER destroys a wall on an ordinary level', () {
    final lvl = repo.levels.firstWhere(
        (l) => l.meta.blocks > 0 && l.required == null && l.boulder == null);
    final b = BoardState(lvl);
    final wall = findWall(b)!;
    expect(
        HelperEngine.apply(Helper.hammer, b, wall).outcome, HelperOutcome.done);
    expect(b.kindOf(wall), CellKind.empty);
  });

  test('the ELECTRICIAN disables a switch on an ordinary level', () {
    final lvl = repo.levels
        .firstWhere((l) => l.meta.inverters > 0 && l.required == null);
    final b = BoardState(lvl);
    final sw = findSwitch(b)!;
    expect(HelperEngine.validTarget(Helper.sparks, b, sw), isTrue);
    expect(
        HelperEngine.apply(Helper.sparks, b, sw).outcome, HelperOutcome.done);
    expect(b.kindOf(sw), CellKind.empty);
  });

  test('the DIGGER offers a push wherever a block has room', () {
    // an ordinary walled level, not a scripted push level
    final lvl = repo.levels.firstWhere((l) =>
        l.meta.blocks > 0 &&
        l.required == null &&
        l.boulder == null &&
        l.w >= 6);
    final b = BoardState(lvl);

    var offered = 0;
    for (var r = 0; r < b.level.h; r++) {
      for (var c = 0; c < b.level.w; c++) {
        if (b.kindAt(r, c) != CellKind.block) continue;
        if (b.pushDirs(Coord(r, c)).isNotEmpty) offered++;
      }
    }
    // not every wall can move, but on an open board at least one should
    expect(offered, greaterThan(0),
        reason: 'the digger must be usable somewhere on an ordinary level');
  });

  test('a tool is usable on the vast majority of walled levels', () {
    var walled = 0, bombable = 0;
    for (final l in repo.levels.take(400)) {
      if (l.meta.blocks == 0) continue;
      walled++;
      final b = BoardState(l);
      if (HelperEngine.usableHere(Helper.bomb, b)) bombable++;
    }
    expect(walled, greaterThan(50));
    expect(bombable, walled, reason: 'every walled level must accept a bomb');
  });

  test('inventory actually decrements when a tool is spent', () {
    final inv = Inventory();
    expect(inv.count(Helper.bomb), 3);
    expect(inv.spend(Helper.bomb), isTrue);
    expect(inv.count(Helper.bomb), 2);
  });

  test('a HINT never lays a wire on top of another wire', () {
    // this is what made a level look unsolvable: the hint stamped the correct
    // path down without retracting whatever already occupied those cells
    for (final l in repo.levels.take(60)) {
      final b = BoardState(l);
      for (var i = 0; i < 40; i++) {
        if (!b.giveHint()) break;

        final seen = <Coord, LegKey>{};
        for (final e in b.paths.entries) {
          for (final cell in e.value) {
            // a splitter/source/sink is shared by a trunk and its branches
            // BY DESIGN, so it is not an overlap
            final k = b.kindOf(cell);
            if (k == CellKind.splitter ||
                k == CellKind.source ||
                k == CellKind.sink) {
              continue;
            }
            final prev = seen[cell];
            expect(prev, anyOf(isNull, e.key),
                reason: 'level \${l.id}: \$cell claimed by two legs');
            seen[cell] = e.key;
          }
        }
      }
    }
  });

  test('repeated hints eventually SOLVE the level', () {
    for (final l in repo.levels.take(40)) {
      if (l.required != null) continue; // needs a tool first
      final b = BoardState(l);
      for (var i = 0; i < 300; i++) {
        if (b.checkWin().won) break;
        if (!b.giveHint()) break;
      }
      expect(b.checkWin().won, isTrue,
          reason: 'level ${l.id} could not be finished by hints alone');
    }
  });

  test('level 6 electrician tool analysis', () {
    // Level 6 (0-indexed) is a key level that introduces tools
    final lvl = repo.levels[6];
    print('\n=== LEVEL 6 ANALYSIS ===');
    print('ID: ${lvl.id}');
    print('Size: ${lvl.w}x${lvl.h}');
    print('Wires: ${lvl.meta.wires}');
    print('Inverters: ${lvl.meta.inverters}');
    print('Blocks: ${lvl.meta.blocks}');
    print('Gates: ${lvl.meta.gates}');
    print('Splitters: ${lvl.meta.splitters}');
    print('Required: ${lvl.required}');
    
    final b = BoardState(lvl);
    
    // Print grid layout
    print('\nGrid layout (I=inverter, B=block, S=source, K=sink, +=gate+, -=gate-, X=splitter):');
    for (var r = 0; r < b.level.h; r++) {
      var row = '';
      for (var c = 0; c < b.level.w; c++) {
        final k = b.kindAt(r, c);
        row += switch (k) {
          CellKind.empty => '·',
          CellKind.block => 'B',
          CellKind.inverter => 'I',
          CellKind.source => 'S',
          CellKind.sink => 'K',
          CellKind.gatePos => '+',
          CellKind.gateNeg => '-',
          CellKind.splitter => 'X',
          CellKind.trigger => 'T',
        };
      }
      print('  $row');
    }
    
    // Find and test sparks on any inverter
    Coord? switchCoord;
    for (var r = 0; r < b.level.h; r++) {
      for (var c = 0; c < b.level.w; c++) {
        if (b.kindAt(r, c) == CellKind.inverter) {
          switchCoord = Coord(r, c);
          break;
        }
      }
      if (switchCoord != null) break;
    }
    
    if (switchCoord != null) {
      print('\nFound inverter at ($switchCoord)');
      expect(HelperEngine.validTarget(Helper.sparks, b, switchCoord), isTrue);
      
      final result = HelperEngine.apply(Helper.sparks, b, switchCoord);
      print('Sparks result: ${result.outcome}');
      print('Message: ${result.message}');
      expect(result.outcome, HelperOutcome.done,
          reason: 'sparks should work on inverter');
      expect(b.kindOf(switchCoord), CellKind.empty);
    } else {
      print('\n⚠️  Level 6 has NO INVERTERS - sparks cannot be used!');
      print('This explains why the electrician tool appears to do nothing.');
    }
  });
}
