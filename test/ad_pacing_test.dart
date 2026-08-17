import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/services/ad_service.dart';

class _Pacer with InterstitialPacing {}

void main() {
  test('new players see ZERO interstitials during the grace period', () {
    final p = _Pacer();
    for (var i = 1; i <= AdPacing.gracePeriodLevels; i++) {
      p.notePlayed();
      expect(p.interstitialAllowed, isFalse,
          reason: 'ad allowed at level $i, inside grace period');
    }
  });

  test('pacing ramps with progression instead of a fixed number', () {
    expect(AdPacing.forPlayerLevel(5).levelsBetweenInterstitials,
        greaterThan(1000)); // effectively off
    expect(AdPacing.forPlayerLevel(15).levelsBetweenInterstitials, 5);
    expect(AdPacing.forPlayerLevel(40).levelsBetweenInterstitials, 4);
    expect(AdPacing.forPlayerLevel(90).levelsBetweenInterstitials, 3);

    // cooldowns loosen for new players, tighten for committed ones
    expect(AdPacing.forPlayerLevel(15).minGap.inSeconds, 120);
    expect(AdPacing.forPlayerLevel(90).minGap.inSeconds, 60);
  });

  test('never fires on consecutive levels, and never before level 11', () {
    final p = _Pacer();
    final fired = <int>[];
    for (var lvl = 1; lvl <= 60; lvl++) {
      p.notePlayed();
      // ignore the time gate here; we are asserting the level-count rule
      p.pacingOverride = AdPacing(
        levelsBetweenInterstitials:
            AdPacing.forPlayerLevel(lvl).levelsBetweenInterstitials,
        minGap: Duration.zero,
      );
      if (p.interstitialAllowed) {
        fired.add(lvl);
        p.noteShown();
      }
    }
    expect(fired.first, greaterThan(AdPacing.gracePeriodLevels));
    for (var i = 1; i < fired.length; i++) {
      expect(fired[i] - fired[i - 1], greaterThanOrEqualTo(3));
    }
  });

  test('rewarded ads still work when Remove Ads is purchased', () async {
    final s = NoopAdService();
    await s.setAdsRemoved(true);
    expect(await s.showRewarded(RewardedPlacement.hintReveal), isTrue);
    expect(await s.maybeShowInterstitial(), isFalse);
  });
}
