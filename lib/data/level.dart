import 'dart:convert';

/// Cell kinds, matching the integers the generator writes.
///
/// splitter and trigger were missing from the Dart model entirely, which is
/// why it could not read the current level files at all.
enum CellKind {
  empty,
  block,
  inverter,
  source,
  sink,
  gatePos,
  gateNeg,
  splitter,
  trigger
}

CellKind kindFrom(int v) => switch (v) {
      1 => CellKind.block,
      2 => CellKind.inverter,
      3 => CellKind.source,
      4 => CellKind.sink,
      5 => CellKind.gatePos,
      6 => CellKind.gateNeg,
      7 => CellKind.splitter,
      8 => CellKind.trigger,
      _ => CellKind.empty,
    };

int kindTo(CellKind k) => switch (k) {
      CellKind.block => 1,
      CellKind.inverter => 2,
      CellKind.source => 3,
      CellKind.sink => 4,
      CellKind.gatePos => 5,
      CellKind.gateNeg => 6,
      CellKind.splitter => 7,
      CellKind.trigger => 8,
      CellKind.empty => 0,
    };

class Coord {
  final int r, c;
  const Coord(this.r, this.c);

  @override
  bool operator ==(Object other) =>
      other is Coord && other.r == r && other.c == c;
  @override
  int get hashCode => r * 1013 + c;
  @override
  String toString() => '($r,$c)';
}

/// A wire is stored as LEGS keyed "colour:legIndex".
///
/// leg 0  = source -> (splitter | sink)
/// leg 1+ = splitter -> sink
///
/// The old Dart model keyed paths by colour alone, so splitter levels - a
/// third of the campaign - could not be represented at all.
class LegKey {
  final int colour;
  final int leg;
  const LegKey(this.colour, this.leg);

  factory LegKey.parse(String s) {
    final p = s.split(':');
    return LegKey(int.parse(p[0]), int.parse(p[1]));
  }

  @override
  String toString() => '$colour:$leg';
  @override
  bool operator ==(Object other) =>
      other is LegKey && other.colour == colour && other.leg == leg;
  @override
  int get hashCode => colour * 31 + leg;
}

/// One run of wire the player must draw: start -> goal.
/// `fresh` legs leave the source at +. `split` legs inherit whatever the
/// trunk carried into the splitter, which is what couples the two branches.
class Leg {
  final Coord start;
  final Coord goal;
  final bool fresh;
  const Leg(this.start, this.goal, {required this.fresh});
}

/// A cascade trigger: crossing it rewrites other cells on the board.
class TriggerEffect {
  final int r, c;
  final CellKind newKind;
  const TriggerEffect(this.r, this.c, this.newKind);
}

/// Some levels are PROVABLY unsolvable until one specific tool is used.
/// See tools/mustpush.py and tools/musthelp.py for the parity and polarity
/// proofs behind them.
class RequiredTool {
  /// 'fitter' | 'bomb' | 'hammer' | 'sparks'
  final String tool;

  /// The cell the tool acts on.
  final Coord cell;

  /// Where a pushed block lands (digger only).
  final Coord? dest;

  const RequiredTool(this.tool, this.cell, this.dest);
}

class LevelMeta {
  final int difficulty;
  final int wires, inverters, gates, blocks, cells, splitters, triggers;
  final int solverNodes;
  final bool unique;
  final String shape;

  const LevelMeta({
    required this.difficulty,
    required this.wires,
    required this.inverters,
    required this.gates,
    required this.blocks,
    required this.cells,
    required this.splitters,
    required this.triggers,
    required this.solverNodes,
    required this.unique,
    required this.shape,
  });

  factory LevelMeta.fromJson(Map<String, dynamic> j) => LevelMeta(
        difficulty: j['difficulty'] ?? 1,
        wires: j['wires'] ?? 0,
        inverters: j['inverters'] ?? 0,
        gates: j['gates'] ?? 0,
        blocks: j['blocks'] ?? 0,
        cells: j['cells'] ?? 0,
        splitters: j['splitters'] ?? 0,
        triggers: j['triggers'] ?? 0,
        solverNodes: j['solverNodes'] ?? 0,
        unique: j['unique'] ?? false,
        shape: j['shape'] ?? 'open',
      );
}

class Level {
  final int id;
  final int chapter;
  final int indexInChapter;
  final int w, h;
  final List<List<CellKind>> kind;
  final List<List<int>> colour;

  /// Demanded polarity keyed by the SINK CELL - a split wire has two sinks
  /// and they may demand different signs.
  final Map<Coord, int> sinkPolarityAt;

  /// colour -> (source, [sinks])
  final Map<int, (Coord, List<Coord>)> endpoints;

  /// colour -> splitter cell, when that wire branches.
  final Map<int, Coord?> splitters;

  /// trigger cell -> the edits firing it applies.
  final Map<Coord, List<TriggerEffect>> triggers;

  final int timeLimit;
  final LevelMeta meta;

  /// Shipped solution, keyed by leg. Used for HINTS only - never to validate
  /// the player's answer, so a hint can't paper over a rules bug.
  final Map<LegKey, List<Coord>> solution;

  /// Non-null when the board cannot be finished without a specific tool.
  final RequiredTool? required;

  /// A block that MAY be pushed two cells (optional - opens more routes).
  final RequiredTool? boulder;

  /// The cable color that owns an inverter/diamond node.
  ///
  /// Existing level files leave inverter cells uncoloured in the grid. The
  /// shipped solution already identifies which cable crosses each inverter,
  /// so ownership can be derived without changing the level-vault format.
  int? inverterOwnerColour(Coord p) {
    final direct = colour[p.r][p.c];
    if (direct >= 0) return direct;
    for (final entry in solution.entries) {
      if (entry.value.contains(p)) return entry.key.colour;
    }
    return null;
  }

  const Level({
    required this.id,
    required this.chapter,
    required this.indexInChapter,
    required this.w,
    required this.h,
    required this.kind,
    required this.colour,
    required this.sinkPolarityAt,
    required this.endpoints,
    required this.splitters,
    required this.triggers,
    required this.timeLimit,
    required this.meta,
    required this.solution,
    this.required,
    this.boulder,
  });

  static Coord _c(List raw) => Coord(raw[0] as int, raw[1] as int);

  static Coord _parseCell(String k) {
    final p = k.split(',');
    return Coord(int.parse(p[0]), int.parse(p[1]));
  }

  factory Level.fromJson(Map<String, dynamic> j) {
    final kind = (j['kind'] as List)
        .map<List<CellKind>>((row) =>
            (row as List).map<CellKind>((v) => kindFrom(v as int)).toList())
        .toList();
    final colour = (j['colour'] as List)
        .map<List<int>>((row) => (row as List).cast<int>())
        .toList();

    final sp = <Coord, int>{};
    (j['sinkPolarityAt'] as Map).forEach((k, v) {
      sp[_parseCell(k as String)] = v as int;
    });

    final ep = <int, (Coord, List<Coord>)>{};
    (j['endpoints'] as Map).forEach((k, v) {
      final m = v as Map;
      ep[int.parse(k as String)] = (
        _c(m['src'] as List),
        (m['sinks'] as List).map((e) => _c(e as List)).toList(),
      );
    });

    final sps = <int, Coord?>{};
    (j['splitters'] as Map? ?? {}).forEach((k, v) {
      sps[int.parse(k as String)] = v == null ? null : _c(v as List);
    });

    final trg = <Coord, List<TriggerEffect>>{};
    (j['triggers'] as Map? ?? {}).forEach((k, v) {
      trg[_parseCell(k as String)] = (v as List)
          .map((e) => TriggerEffect(
              (e as List)[0] as int, e[1] as int, kindFrom(e[2] as int)))
          .toList();
    });

    final sol = <LegKey, List<Coord>>{};
    (j['solution'] as Map? ?? {}).forEach((k, v) {
      sol[LegKey.parse(k as String)] =
          (v as List).map((e) => _c(e as List)).toList();
    });

    final meta = (j['meta'] as Map).cast<String, dynamic>();
    RequiredTool? req;
    if (meta['mustPush'] != null) {
      final m = meta['mustPush'] as Map;
      req = RequiredTool('fitter', _c(m['from'] as List), _c(m['to'] as List));
    } else if (meta['mustClear'] != null) {
      final m = meta['mustClear'] as Map;
      req = RequiredTool(m['tool'] as String, _c(m['cell'] as List), null);
    } else if (meta['mustSwitch'] != null) {
      final m = meta['mustSwitch'] as Map;
      req = RequiredTool('sparks', _c(m['cell'] as List), null);
    }

    RequiredTool? boulder;
    if (meta['boulder'] != null) {
      final m = meta['boulder'] as Map;
      boulder =
          RequiredTool('fitter', _c(m['from'] as List), _c(m['to'] as List));
    }

    return Level(
      id: j['id'] ?? 0,
      chapter: j['chapter'] ?? 1,
      indexInChapter: j['indexInChapter'] ?? 1,
      w: j['w'] as int,
      h: j['h'] as int,
      kind: kind,
      colour: colour,
      sinkPolarityAt: sp,
      endpoints: ep,
      splitters: sps,
      triggers: trg,
      timeLimit: j['timeLimit'] ?? 90,
      meta: LevelMeta.fromJson(meta),
      solution: sol,
      required: req,
      boulder: boulder,
    );
  }

  bool isBlock(int r, int c) => kind[r][c] == CellKind.block;
  bool inBounds(int r, int c) => r >= 0 && c >= 0 && r < h && c < w;

  Coord srcOf(int col) => endpoints[col]!.$1;
  List<Coord> sinksOf(int col) => endpoints[col]!.$2;
  Coord? splitterOf(int col) => splitters[col];

  /// The ordered legs for one colour.
  List<Leg> legsOf(int col) {
    final sp = splitterOf(col);
    final sinks = sinksOf(col);
    if (sp == null) {
      return [Leg(srcOf(col), sinks.first, fresh: true)];
    }
    return [
      Leg(srcOf(col), sp, fresh: true),
      ...sinks.map((k) => Leg(sp, k, fresh: false)),
    ];
  }

  List<int> get colours => endpoints.keys.toList()..sort();

  /// Every leg on the board, in a stable order.
  List<LegKey> get allLegs => [
        for (final col in colours)
          for (var i = 0; i < legsOf(col).length; i++) LegKey(col, i),
      ];

  int get fillableCells {
    var n = 0;
    for (var r = 0; r < h; r++) {
      for (var c = 0; c < w; c++) {
        if (!isBlock(r, c)) n++;
      }
    }
    return n;
  }
}

class LevelRepository {
  List<Level> _levels = const [];
  List<Level> get levels => _levels;
  int get count => _levels.length;

  /// Parse from a raw JSON string. Kept separate from asset loading so the
  /// rules can be tested headlessly, with no Flutter binding.
  void loadFromString(String raw) {
    final list = jsonDecode(raw) as List;
    _levels = list
        .map((e) => Level.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Level byId(int id) => _levels.firstWhere((l) => l.id == id);

  /// Safe on an empty repository - clamp(0, -1) throws ArgumentError, which
  /// crashed the app before the levels had finished loading.
  Level? byIndexOrNull(int i) {
    if (_levels.isEmpty) return null;
    return _levels[i.clamp(0, _levels.length - 1)];
  }

  Level byIndex(int i) => _levels[i.clamp(0, _levels.length - 1)];
  int indexOfId(int id) => _levels.indexWhere((l) => l.id == id);
}
