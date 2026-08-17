import 'dart:io';
import 'package:test/test.dart';
import 'package:rewire/data/level.dart';
import 'package:rewire/game/board_state.dart';
import 'package:rewire/game/helpers.dart';

void main() {
  late LevelRepository repo;

  setUpAll(() {
    repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
  });

  group('inventory', () {
    test('starts with 3 of each', () {
      final inv = Inventory();
      for (final h in Helper.values) {
        expect(inv.count(h), 3);
      }
      expect(inv.total, 12);
    });

    test('refills one of each per level, capped', () {
      final inv = Inventory({
        Helper.bomb: 0,
        Helper.hammer: 0,
        Helper.sparks: 3,
        Helper.fitter: 1,
      });
      final gained = inv.restock();
      expect(inv.count(Helper.bomb), 1);
      expect(inv.count(Helper.hammer), 1);
      expect(inv.count(Helper.sparks), 3, reason: 'already full');
      expect(inv.count(Helper.fitter), 2);
      expect(gained, isNot(contains(Helper.sparks)));
    });

    test('grants the required tool when empty, so no dead end', () {
      final inv = Inventory({
        Helper.bomb: 0,
        Helper.hammer: 0,
        Helper.sparks: 0,
        Helper.fitter: 0,
      });
      expect(inv.ensureFor('fitter'), isTrue);
      expect(inv.count(Helper.fitter), 1);
      // already holding one -> no extra grant
      expect(inv.ensureFor('fitter'), isFalse);
    });

    test('spend fails at zero', () {
      final inv = Inventory({Helper.bomb: 0});
      expect(inv.spend(Helper.bomb), isFalse);
    });
  });

  group('required-tool levels', () {
    test('the campaign has levels for every tool', () {
      final byTool = <String, int>{};
      for (final l in repo.levels) {
        final t = l.required?.tool;
        if (t != null) byTool[t] = (byTool[t] ?? 0) + 1;
      }
      expect(byTool['fitter'], greaterThan(0));
      expect(byTool['bomb'], greaterThan(0));
      expect(byTool['hammer'], greaterThan(0));
      expect(byTool['sparks'], greaterThan(0));
    });

    test('the required tool is valid on its target cell', () {
      for (final l in repo.levels.where((l) => l.required != null)) {
        final b = BoardState(l);
        final req = l.required!;
        final h = HelperInfo.byId(req.tool)!;
        expect(HelperEngine.validTarget(h, b, req.cell), isTrue,
            reason: 'level ${l.id} ${req.tool} at ${req.cell}');
      }
    });

    test('using the tool opens the board up', () {
      for (final l in repo.levels.where((l) => l.required != null).take(40)) {
        final b = BoardState(l);
        final req = l.required!;
        final h = HelperInfo.byId(req.tool)!;
        final res = HelperEngine.apply(h, b, req.cell);

        if (req.tool == 'fitter') {
          expect(res.outcome, HelperOutcome.pending);
          final dirs = b.pushDirs(req.cell);
          expect(dirs, isNotEmpty, reason: 'level ${l.id} has no legal push');
          expect(b.pushBlock(req.cell, dirs.first), isTrue);
          expect(b.kindOf(req.dest!), CellKind.block);
          expect(b.kindOf(req.cell), CellKind.empty);
        } else {
          expect(res.outcome, HelperOutcome.done);
          expect(b.kindOf(req.cell), CellKind.empty);
        }
      }
    });

    test('the freed square still counts toward coverage', () {
      // The player's rule: move or break a block and that area must be filled.
      for (final l in repo.levels.where((l) => l.required != null).take(40)) {
        final b = BoardState(l);
        final req = l.required!;
        final before = b.coverage().$2;
        final h = HelperInfo.byId(req.tool)!;
        HelperEngine.apply(h, b, req.cell);
        if (req.tool == 'fitter') {
          b.pushBlock(req.cell, b.pushDirs(req.cell).first);
        }
        final after = b.coverage().$2;
        expect(b.optional, isEmpty,
            reason: 'level ${l.id}: freed cell must NOT be optional');
        if (req.tool != 'sparks') {
          expect(after, greaterThanOrEqualTo(before),
              reason: 'level ${l.id}: freed cell should be required');
        }
      }
    });

    test('digger push span is 1 when required, 2 when optional', () {
      final must = repo.levels.firstWhere((l) => l.required?.tool == 'fitter');
      expect(BoardState(must).pushSpan, 1);

      final opt = repo.levels.firstWhere((l) => l.boulder != null);
      expect(BoardState(opt).pushSpan, 2);
    });
  });

  group('safety', () {
    test('a tool on an ordinary level cannot make it unwinnable', () {
      final plain = repo.levels.firstWhere(
          (l) => l.required == null && l.boulder == null && l.meta.blocks > 0);
      final b = BoardState(plain);
      // find a wall and blow it up
      Coord? wall;
      for (var r = 0; r < plain.h && wall == null; r++) {
        for (var c = 0; c < plain.w; c++) {
          if (b.kindAt(r, c) == CellKind.block) {
            wall = Coord(r, c);
            break;
          }
        }
      }
      expect(wall, isNotNull);
      HelperEngine.apply(Helper.bomb, b, wall!);
      // freed cell is OPTIONAL here, so the original solution still wins
      expect(b.optional, contains(wall));
    });

    test('wrong cell never spends a charge', () {
      final l = repo.levels.first;
      final b = BoardState(l);
      final res =
          HelperEngine.apply(Helper.sparks, b, l.srcOf(l.colours.first));
      expect(res.outcome, HelperOutcome.wrongTarget);
    });
  });
}
