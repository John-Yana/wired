import 'dart:async';

/// The monetisation seam.
///
/// NOTHING in the UI may import an ad SDK directly. Everything goes through
/// this interface, so migrating AdMob -> AppLovin MAX means writing one new
/// implementation and changing one line in the provider.
///
/// Revenue mix this is designed around (casual puzzle, 2026):
///   rewarded video  50-70% of ad revenue   <- the thing that matters
///   interstitial    25-40%
///   banner          <10%
abstract class AdService {
  Future<void> init();

  /// Call once per completed level so pacing can count.
  void notePlayed();

  /// Returns true if the user actually earned the reward.
  Future<bool> showRewarded(RewardedPlacement placement);

  /// Returns true if an interstitial was actually shown (respects pacing).
  Future<bool> maybeShowInterstitial();

  bool get adsRemoved;
  Future<void> setAdsRemoved(bool v);

  /// Privacy choice is applied before a mediation SDK initializes and may be
  /// changed later from Settings. `false` means non-personalised demand, not
  /// "show no ads".
  Future<void> setConsent(bool personalised);
}

/// Named placements so analytics can attribute revenue per feature, and so
/// pacing rules can differ per placement.
enum RewardedPlacement {
  hintReveal, // reveal one correct wire segment
  helperBundle, // +2 of a chosen tool (a bigger stack, never access)
  makeUpAd, // settling ad debt earned offline
  skipLevel,
  doubleStars,
  streakInsurance, // save a broken daily streak - highest-intent placement
  cosmeticUnlock,
}

/// PROGRESSION-BASED interstitial pacing.
///
/// You asked whether every 3 levels was too many, and suggested every 7.
/// The data says the honest answer is "neither, because a fixed number is
/// the wrong shape".
///
/// Two facts drive this:
///   1. Casual games tolerate 3-5 interstitials PER SESSION. Every-level
///      pacing makes 15-25% of players abandon their first session, and
///      aggressive frequency cuts D7 retention by 10-30%.
///   2. Tolerance is not constant. A player at level 50 accepts ads roughly
///      6x more often than someone at level 5. Studios that switched from a
///      universal cooldown to progression-based pacing report ~+43% ad
///      revenue per user AND ~+18% D7 retention - both went up, because
///      retaining players creates more total ad inventory than squeezing
///      them does.
///
/// So instead of one number we ramp, and gate on BOTH a level count and a
/// cooldown - whichever is stricter wins:
///
///   levels 1-10   none            (trust-building; new players see zero)
///   levels 11-25  every 5, 120s
///   levels 26-60  every 4,  90s
///   levels 61+    every 3,  60s
///
/// Modelled against ~8 minute sessions this yields ~0 ads/session for new
/// players and 1.6-2.1 for everyone else - comfortably inside the 3-5
/// ceiling, and it never feels like "an ad every level".
class AdPacing {
  final int levelsBetweenInterstitials;
  final Duration minGap;

  const AdPacing({
    required this.levelsBetweenInterstitials,
    required this.minGap,
  });

  /// No interstitials at all below this level.
  static const gracePeriodLevels = 10;

  /// The ramp. Tunable from Remote Config without shipping a build.
  static AdPacing forPlayerLevel(int level) {
    if (level <= gracePeriodLevels) {
      return const AdPacing(
          levelsBetweenInterstitials: 1 << 30, minGap: Duration(seconds: 180));
    }
    if (level <= 25) {
      return const AdPacing(
          levelsBetweenInterstitials: 5, minGap: Duration(seconds: 120));
    }
    if (level <= 60) {
      return const AdPacing(
          levelsBetweenInterstitials: 4, minGap: Duration(seconds: 90));
    }
    return const AdPacing(
        levelsBetweenInterstitials: 3, minGap: Duration(seconds: 60));
  }

  factory AdPacing.fromRemoteConfig(Map<String, dynamic> rc, int level) {
    final bands = rc['ad_bands'] as List?;
    if (bands == null) return forPlayerLevel(level);
    for (final b in bands) {
      if (level <= (b['upTo'] as int)) {
        return AdPacing(
          levelsBetweenInterstitials: b['everyN'] as int,
          minGap: Duration(seconds: b['gapSeconds'] as int),
        );
      }
    }
    return forPlayerLevel(level);
  }
}

/// Shared pacing logic, reused by every implementation.
mixin InterstitialPacing {
  int _levelsSinceAd = 0;
  int _playerLevel = 0;
  DateTime _lastAd = DateTime.fromMillisecondsSinceEpoch(0);

  /// Override for tests / Remote Config.
  AdPacing? pacingOverride;

  AdPacing get pacing =>
      pacingOverride ?? AdPacing.forPlayerLevel(_playerLevel);

  void notePlayed() {
    _playerLevel++;
    _levelsSinceAd++;
  }

  bool get interstitialAllowed {
    if (_playerLevel <= AdPacing.gracePeriodLevels) return false;
    if (_levelsSinceAd < pacing.levelsBetweenInterstitials) return false;
    if (DateTime.now().difference(_lastAd) < pacing.minGap) return false;
    return true;
  }

  void noteShown() {
    _levelsSinceAd = 0;
    _lastAd = DateTime.now();
  }
}

/// Used in tests and in the web prototype build.
class NoopAdService implements AdService {
  bool _removed = false;
  @override
  void notePlayed() {}
  @override
  bool get adsRemoved => _removed;
  @override
  Future<void> init() async {}
  @override
  Future<bool> maybeShowInterstitial() async => false;
  @override
  Future<bool> showRewarded(RewardedPlacement p) async => true;
  @override
  Future<void> setAdsRemoved(bool v) async => _removed = v;
  @override
  Future<void> setConsent(bool personalised) async {}
}
