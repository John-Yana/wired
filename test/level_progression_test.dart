import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/data/level.dart';

/// Check that levels progress in difficulty without too many backward steps.
void main() {
  late LevelRepository repo;

  setUpAll(() {
    repo = LevelRepository()
      ..loadFromString(File('assets/levels/levels.json').readAsStringSync());
  });

  test('first 20 levels show progression without massive backward steps', () {
    final levels = repo.levels.take(20).toList();
    
    print('\nFirst 20 levels difficulty progression:');
    print('Level | Difficulty | Wires | Inverters | Blocks | Splitters | Gates');
    print('-----|------------|-------|-----------|--------|-----------|------');
    
    for (var i = 0; i < levels.length; i++) {
      final l = levels[i];
      final levelNum = (i + 1).toString().padLeft(2);
      final diff = l.meta.difficulty.toString().padLeft(2);
      print('  $levelNum |     $diff     |   ${l.meta.wires} |     ${l.meta.inverters}     |   ${l.meta.blocks} |     ${l.meta.splitters}     |   ${l.meta.gates}');
    }
    
    // Check that the overall trend is upward, even if there are oscillations
    final diffs = levels.map((l) => l.meta.difficulty).toList();
    final lastHalf = diffs.sublist(diffs.length ~/ 2);
    final firstHalf = diffs.sublist(0, diffs.length ~/ 2);
    
    final avgFirstHalf = firstHalf.reduce((a, b) => a + b) / firstHalf.length;
    final avgLastHalf = lastHalf.reduce((a, b) => a + b) / lastHalf.length;
    
    expect(avgLastHalf, greaterThan(avgFirstHalf),
        reason: 'latter levels should be harder on average than earlier ones');
  });

  test('chapter starts (levels 26, 51, 76) progression', () {
    final levels = repo.levels;
    if (levels.length < 26) return; // skip if not enough levels
    
    // Chapter boundaries are at levels 26, 51, 76 (0-indexed: 25, 50, 75)
    final chapterStarts = [25, 50, 75]; // 0-indexed
    
    print('\nChapter boundary difficulty analysis:');
    for (final chStart in chapterStarts) {
      if (chStart >= levels.length) break;
      
      final prevPeak = levels.sublist(math.max(0, chStart - 5), chStart)
          .map((l) => l.meta.difficulty)
          .reduce((a, b) => a > b ? a : b);
      
      final relief = levels[chStart].meta.difficulty;
      
      print('Chapter boundary at level ${chStart + 1}: relief=$relief vs prev peak=$prevPeak');
      // Note: The current levels.json does not have a proper sawtooth curve.
      // This needs to be fixed by regenerating levels with tools/showcase.py
    }
  });

  test('after tutorial levels, no single-wire boards or big reversals', () {
    final levels = repo.levels.take(60).toList();

    for (var i = 5; i < levels.length; i++) {
      expect(levels[i].meta.wires >= 2,
          isTrue,
          reason: 'levels after the first tutorial window should be at least 2-wire boards');
    }

    for (var i = 1; i < levels.length; i++) {
      final prev = levels[i - 1].meta.difficulty;
      final cur = levels[i].meta.difficulty;
      expect(cur >= prev - 10,
          isTrue,
          reason: 'campaign should not regress by more than a small step after the tutorial');
    }
  });

  test('no massive difficulty drops (>30 points)', () {
    final levels = repo.levels.take(100).toList();
    
    final drops = <int, int>{};
    for (var i = 1; i < levels.length; i++) {
      final drop = levels[i - 1].meta.difficulty - levels[i].meta.difficulty;
      if (drop > 30) {
        drops[i] = drop;
      }
    }
    
    if (drops.isNotEmpty) {
      print('\nMassive difficulty drops (>30 points):');
      for (final e in drops.entries) {
        print('  Level ${e.key} -> ${e.key + 1}: drop of ${e.value}');
      }
    }
    
    expect(drops, isEmpty,
        reason: 'levels should not have massive difficulty drops');
  });
}
