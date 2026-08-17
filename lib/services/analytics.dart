/// Vendor-neutral analytics seam.
///
/// Same pattern as AdService: nothing in the game imports an analytics SDK
/// directly, so swapping TelemetryDeck for PostHog for Firebase is one file.
///
/// WHY NOT FIREBASE ANALYTICS (see DO_WE_NEED_FIREBASE.md):
///   - You're shipping from Dublin into the EU. Firebase Analytics is
///     US-hosted and Google-owned; EU DPAs have repeatedly ruled against
///     GA4-shaped implementations. It needs a consent banner.
///   - We ALREADY show an iOS ATT prompt for ads. A second permission prompt
///     in the first session measurably hurts D1.
///   - TelemetryDeck and PostHog EU can run fully anonymous/cookieless with
///     EU residency, which means NO consent banner at all.
///
/// So the default implementation below is deliberately anonymous: no user
/// ids, no device ids, no PII. Just counts and funnels, which is all we
/// actually need to answer "which level are people quitting on".
abstract class Analytics {
  Future<void> init();

  /// Fire-and-forget. Must never throw and never block gameplay.
  void event(String name, [Map<String, Object?> params]);
}

/// The events worth logging, named in one place so they can't drift.
///
/// The single most important one is [levelFail] / [levelComplete] with a
/// level id - that is what turns "D7 is 11%" into "38% of players who reach
/// level 47 never come back", which is actionable.
class Ev {
  static const levelStart = 'level_start';
  static const levelComplete = 'level_complete';
  static const levelAbandon = 'level_abandon';
  static const hintUsed = 'hint_used';
  static const adShown = 'ad_shown';
  static const adRewardEarned = 'ad_reward_earned';
  static const dailyStarted = 'daily_started';
  static const dailyCompleted = 'daily_completed';
  static const streakSaved = 'streak_saved';
  static const streakLost = 'streak_lost';
  static const themeChanged = 'theme_changed';
  static const tutorialStep = 'tutorial_step';
}

/// Default: does nothing. Ship with this, wire a real provider when you
/// actually want the data.
class NoopAnalytics implements Analytics {
  @override
  Future<void> init() async {}
  @override
  void event(String name, [Map<String, Object?> params = const {}]) {}
}

/// Buffers events in memory so they can be inspected in debug builds and
/// asserted against in tests.
class DebugAnalytics implements Analytics {
  final List<(String, Map<String, Object?>)> log = [];

  @override
  Future<void> init() async {}

  @override
  void event(String name, [Map<String, Object?> params = const {}]) {
    log.add((name, params));
  }

  int countOf(String name) => log.where((e) => e.$1 == name).length;
}
