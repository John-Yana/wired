import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rewire/services/ad_service.dart';
import 'package:rewire/services/max_ad_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('missing production credentials still let local play continue', () async {
    final ads = MaxAdService();
    expect(ads.configured, isFalse);

    await ads.init();

    expect(await ads.showRewarded(RewardedPlacement.hintReveal), isTrue);
    expect(await ads.showRewarded(RewardedPlacement.helperBundle), isTrue);
    expect(await ads.maybeShowInterstitial(), isFalse);
  });

  test('ad removal and consent choices persist without initializing MAX',
      () async {
    final ads = MaxAdService();
    await ads.setAdsRemoved(true);
    await ads.setConsent(false);

    final restored = MaxAdService();
    await restored.init();
    expect(restored.adsRemoved, isTrue);
  });
}
