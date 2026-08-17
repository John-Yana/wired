import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rewire/services/ad_service.dart';
import 'package:rewire/services/remote_config_service.dart';

void main() {
  test('compiled-in defaults reproduce the designed ad pacing exactly', () {
    const rc = RemoteConfigService.defaults;
    // grace period: effectively no interstitials
    expect(AdPacing.fromRemoteConfig(rc, 5).levelsBetweenInterstitials,
        greaterThan(1000));
    expect(AdPacing.fromRemoteConfig(rc, 5).minGap.inSeconds, 180);
    // bands
    expect(AdPacing.fromRemoteConfig(rc, 11).levelsBetweenInterstitials, 5);
    expect(AdPacing.fromRemoteConfig(rc, 25).levelsBetweenInterstitials, 5);
    expect(AdPacing.fromRemoteConfig(rc, 26).levelsBetweenInterstitials, 4);
    expect(AdPacing.fromRemoteConfig(rc, 60).levelsBetweenInterstitials, 4);
    expect(AdPacing.fromRemoteConfig(rc, 61).levelsBetweenInterstitials, 3);
    expect(AdPacing.fromRemoteConfig(rc, 500).minGap.inSeconds, 60);
  });

  test('a remote override changes pacing without a store release', () {
    final rc = Map<String, dynamic>.of(RemoteConfigService.defaults);
    rc['ad_bands'] = [
      {'upTo': 999999, 'everyN': 8, 'gapSeconds': 240},
    ];
    expect(AdPacing.fromRemoteConfig(rc, 50).levelsBetweenInterstitials, 8);
    expect(AdPacing.fromRemoteConfig(rc, 50).minGap.inSeconds, 240);
  });

  test('missing ad_bands falls back to the compiled-in ramp', () {
    expect(
        AdPacing.fromRemoteConfig(<String, dynamic>{}, 15)
            .levelsBetweenInterstitials,
        5);
  });

  test('defaults are valid JSON - the CDN file can be authored from them', () {
    final encoded = jsonEncode(RemoteConfigService.defaults);
    final decoded = jsonDecode(encoded) as Map<String, dynamic>;
    expect(decoded['ad_bands'], isA<List>());
    expect(decoded['daily_enabled'], isTrue);
  });
}
