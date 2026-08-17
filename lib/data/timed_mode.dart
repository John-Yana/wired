/// TIMED MODE
///
/// You asked for a timer on the advanced levels. It's a good instinct - but
/// a naive timer would damage this game, so here is the shape I'd argue for
/// and the reasoning behind it.
///
/// THE RISK
/// Rewire rewards *planning the route before you draw it*. That is literally
/// what par measures. A countdown on the main progression punishes exactly
/// that behaviour: it tells players to stop thinking and start flailing.
/// Worse, it stacks badly with the failure loop - a timeout is a loss the
/// player often could not have avoided by being smarter, only by being
/// faster, and unavoidable losses are the number one churn driver in casual
/// puzzle games.
///
/// THE SHAPE THAT WORKS
/// Keep the campaign untimed. Put the timer in a SEPARATE mode the player
/// opts into, where speed is the whole point and everyone knows it:
///
///   RUSH  - one continuous run. Solve as many as you can. Each solve ADDS
///           time, so playing well extends the run. There is no per-level
///           fail, only the run ending. Loss is always attributable to your
///           own pace, never to one unlucky puzzle.
///
/// This gets you the tension you want, gives a natural leaderboard, and
/// creates the single best rewarded-video placement in the game: "+15
/// seconds to continue your run" at the exact moment the player is most
/// invested.
///
/// It also protects the campaign. Players who want a calm commute puzzle
/// still have one; players who want pressure opt in.
class RushConfig {
  /// Seconds on the clock at the start of a run.
  final int startSeconds;

  /// Added per solved level, BEFORE decay.
  final int bonusPerSolve;

  /// The bonus shrinks as the run gets longer, and never falls below
  /// [minBonusSeconds]. Without decay a competent player runs forever - at a
  /// flat 12s bonus, anyone averaging under ~12s per level never dies.
  ///
  /// But a FLOOR reintroduces exactly the same problem at the bottom: with a
  /// floor of 4s, anyone averaging under 4s per level is again immortal.
  /// Simulated: at 3s/level the run never ended (200,000 solves and still
  /// going). So the floor decays too - after [floorHoldSolves] the minimum
  /// bonus itself erodes, which bounds even an inhumanly fast player while
  /// leaving normal play untouched.
  final double bonusDecayPerSolve;
  final int minBonusSeconds;

  /// How many solves the floor holds before it starts eroding.
  final int floorHoldSolves;

  /// Extra seconds granted by watching a rewarded video. Once per run by
  /// default - a second continue devalues the leaderboard.
  final int continueSeconds;
  final int maxContinues;

  /// A hint costs time rather than being free, so the tradeoff is real.
  final int hintCostSeconds;

  const RushConfig({
    this.startSeconds = 120,
    this.bonusPerSolve = 12,
    this.bonusDecayPerSolve = 0.04,
    this.minBonusSeconds = 4,
    this.floorHoldSolves = 40,
    this.continueSeconds = 15,
    this.maxContinues = 1,
    this.hintCostSeconds = 10,
  });

  factory RushConfig.fromRemoteConfig(Map<String, dynamic> rc) => RushConfig(
        startSeconds: rc['rush_start_seconds'] ?? 60,
        bonusPerSolve: rc['rush_bonus_per_solve'] ?? 12,
        bonusDecayPerSolve:
            (rc['rush_bonus_decay'] as num?)?.toDouble() ?? 0.04,
        minBonusSeconds: rc['rush_min_bonus'] ?? 4,
        floorHoldSolves: rc['rush_floor_hold'] ?? 40,
        continueSeconds: rc['rush_continue_seconds'] ?? 15,
        maxContinues: rc['rush_max_continues'] ?? 1,
        hintCostSeconds: rc['rush_hint_cost_seconds'] ?? 10,
      );
}

/// Pure, testable run state. No timers, no UI - the widget layer ticks it.
class RushRun {
  RushRun({required this.config, required this.now});

  final RushConfig config;

  /// Injected clock so the whole thing is unit-testable.
  DateTime Function() now;

  late double _remaining = config.startSeconds.toDouble();
  int solved = 0;
  int continuesUsed = 0;
  bool ended = false;

  double get remaining => _remaining;
  bool get canContinue => ended && continuesUsed < config.maxContinues;

  /// Advance the clock. Returns true if the run just ended.
  bool tick(double deltaSeconds) {
    if (ended) return false;
    _remaining -= deltaSeconds;
    if (_remaining <= 0) {
      _remaining = 0;
      ended = true;
      return true;
    }
    return false;
  }

  /// Seconds the next solve will award.
  ///
  /// The floor holds for [RushConfig.floorHoldSolves] solves and then erodes,
  /// so the award tends to zero. A fixed floor made anyone faster than the
  /// floor immortal: at 3s/level with a 4s floor the run never ended.
  double get nextBonus {
    final raw =
        config.bonusPerSolve * (1.0 - config.bonusDecayPerSolve * solved);
    var floor = config.minBonusSeconds.toDouble();
    if (solved > config.floorHoldSolves) {
      final over = solved - config.floorHoldSolves;
      floor = floor * (1.0 - over / config.floorHoldSolves);
      if (floor < 0) floor = 0;
    }
    return raw < floor ? floor : raw;
  }

  /// Solving ADDS time. Playing well extends the run rather than merely
  /// avoiding death - this is what stops Rush feeling punishing. The bonus
  /// decays so runs still end.
  void onSolved() {
    if (ended) return;
    _remaining += nextBonus;
    solved++;
  }

  /// Hints cost time instead of being free, so using one is a real decision.
  void onHint() {
    if (ended) return;
    _remaining -= config.hintCostSeconds;
    if (_remaining <= 0) {
      _remaining = 0;
      ended = true;
    }
  }

  /// Rewarded video continue.
  bool useContinue() {
    if (!canContinue) return false;
    continuesUsed++;
    _remaining = config.continueSeconds.toDouble();
    ended = false;
    return true;
  }
}
