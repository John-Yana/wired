# Parked: AdMob integration

`admob_ad_service.dart.txt` is the complete, working AdMob implementation. It
is stored with a `.txt` extension so the Dart compiler ignores it.

## Why it is parked

The `google_mobile_ads` plugin **crashes the app at launch** unless
`AndroidManifest.xml` contains a valid AdMob `APPLICATION_ID` meta-data tag.
This is a native crash in `MobileAdsInitProvider`, before Flutter starts — so
no Dart test can catch it, and the symptom is exactly "splash screen, then
crash".

`flutter create .` does not add that tag, so merely having the dependency in
`pubspec.yaml` was enough to kill a fresh build.

The app routes everything through `AdService` and ships `NoopAdService`, so
nothing is lost by parking this until there is a real AdMob account.

## To re-enable

1. Uncomment `google_mobile_ads` and `in_app_purchase` in `pubspec.yaml`.
2. Rename this file back to `../admob_ad_service.dart`.
3. Add to `android/app/src/main/AndroidManifest.xml`, inside `<application>`
   and **after** any other `meta-data`:

   ```xml
   <meta-data
       android:name="com.google.android.gms.ads.APPLICATION_ID"
       android:value="ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY"/>
   ```

4. Add to `ios/Runner/Info.plist`:

   ```xml
   <key>GADApplicationIdentifier</key>
   <string>ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY</string>
   ```

5. In `lib/main.dart`, swap `NoopAdService()` for `AdMobAdService(...)`.

**The APPLICATION_ID contains a `~`. An ad UNIT id contains a `/`.** Mixing
them up causes the same launch crash.
