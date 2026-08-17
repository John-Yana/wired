import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/data/level.dart';
import 'package:rewire/game/board_state.dart';

void main() {
  late LevelRepository repo;
  
  setUpAll(() {
    repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
  });

  test('DEBUG: Find First Level With Inverters For Sparks', () {
    print('\n\n=== SEARCHING FOR FIRST LEVEL WITH INVERTERS ===\n');
    
    bool foundOne = false;
    
    for (var i = 0; i < 30; i++) {
      final lvl = repo.levels[i];
      final b = BoardState(lvl);
      
      var inverterCount = 0;
      for (var r = 0; r < b.level.h; r++) {
        for (var c = 0; c < b.level.w; c++) {
          if (b.kindAt(r, c) == CellKind.inverter) {
            inverterCount++;
          }
        }
      }
      
      print('Level $i (ID ${lvl.id}): ${lvl.meta.inverters} claimed, $inverterCount actual - ${lvl.meta.wires} wires - Required: ${lvl.required}');
      
      if (inverterCount > 0 && !foundOne) {
        print('   ✓ FIRST USABLE LEVEL FOR SPARKS!');
        foundOne = true;
      }
    }
  });
}
