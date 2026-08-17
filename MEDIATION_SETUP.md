# AppLovin MAX production setup

Rewire uses **AppLovin MAX**, not a hard-wired single-network SDK. MAX runs the auction/waterfall and returns the best eligible impression among the demand sources enabled for the app. Dart code never chooses a network.

The checked-in project intentionally contains no account secrets or fake ad-unit IDs. With no credentials, `MaxAdService` does not initialise the native SDK and the app remains fully playable.

## 1. Create the MAX app and ad units

In the MAX dashboard:

1. Create separate Android and iOS apps.
2. Create one **Rewarded** and one **Interstitial** ad unit for each platform.
3. Enable AppLovin Exchange plus the bidding/mediation partners you want to compete.
4. Connect each partner account and mapping in the dashboard.
5. Use MAX test mode and register test devices before serving live demand.

AppLovin does not publish universal rewarded/interstitial test IDs. Do not insert guessed IDs.

## 2. Add mediated-network adapters

The `applovin_max` Flutter package supplies the MAX SDK. Each additional demand partner also needs its current native adapter in Android and iOS. Use the dependency lines shown by the MAX Integration Manager for the exact partners enabled in your dashboard; keep both platforms' partner sets aligned.

Adapters and versions change independently, so they are deployment configuration rather than guessed or wildcard dependencies in this source bundle. After adding them, run the MAX Mediation Debugger on a physical Android and iOS test device and confirm every selected adapter is present, initialised and mapped.

Some adapters need additional native keys (for example, a Google Mobile Ads application ID). Add those only when that partner is enabled and use its real platform application ID—not an ad-unit ID. A Google application ID contains `~`; a Google ad-unit ID contains `/`.

## 3. Supply credentials externally

Pass all five values at build/run time:

```bash
flutter run \
  --dart-define=MAX_SDK_KEY="$MAX_SDK_KEY" \
  --dart-define=MAX_ANDROID_REWARDED_ID="$MAX_ANDROID_REWARDED_ID" \
  --dart-define=MAX_ANDROID_INTERSTITIAL_ID="$MAX_ANDROID_INTERSTITIAL_ID" \
  --dart-define=MAX_IOS_REWARDED_ID="$MAX_IOS_REWARDED_ID" \
  --dart-define=MAX_IOS_INTERSTITIAL_ID="$MAX_IOS_INTERSTITIAL_ID"
```

Use the same defines with `flutter build appbundle` or `flutter build ipa`. Store them in CI secrets, never in Dart, Gradle, plist, shell history, or a committed file.

`MaxAdService`:

- applies persisted consent before SDK initialisation;
- safely disables ads if any required value is missing;
- catches initialisation failure instead of crashing launch;
- uses named rewarded placements;
- reloads after display/failure with bounded exponential retry;
- applies progression and time-based interstitial pacing;
- honours the persisted remove-ads state.

## 4. Privacy and attribution

Before release:

- Replace the settings-level privacy choice with, or connect it to, a legally reviewed CMP flow for every territory served. The publisher remains responsible for consent validity.
- Confirm MAX and all partner consent flags in the Mediation Debugger.
- Update the App Store privacy nutrition label and Google Play Data safety form for the exact enabled partners.
- Keep `NSUserTrackingUsageDescription` in `ios/Runner/Info.plist` if any enabled partner accesses tracking data, and request ATT only at the legally/product-appropriate moment.
- Replace `SKAdNetworkItems` with the **current complete list** exported for all enabled iOS partners. The checked-in plist includes AppLovin's base identifier only; an incomplete partner list reduces attribution.
- Publish and verify `app-ads.txt` for AppLovin and every reseller/direct partner.
- Configure child-directed/data-treatment flags if the store audience or legal classification requires them.

## 5. Release verification

1. `flutter analyze`
2. `flutter test`
3. Build signed Android App Bundle and iOS archive with production defines.
4. Test consent accepted, consent declined, offline launch, invalid/missing credentials, rewarded completion, rewarded abandonment, interstitial pacing, and remove-ads.
5. Open the MAX Mediation Debugger on physical devices and resolve every warning.
6. Verify auction impressions and revenue callbacks in the MAX dashboard before increasing traffic.
