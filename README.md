# Rewire — Flutter app

Feature-complete Android/iOS Flutter port of the Rewire circuit-routing prototype. The project includes the platform folders and is self-contained inside this directory.

## Included

- 5,082 verified campaign levels with persistent progress, stars, points, chapter map and replay
- every-launch 13HALOS splash and an animated first-run autoplay lesson
- Daily Challenge with deterministic offline puzzle selection, streaks and one-day insurance
- Rush with a 2:00 start, decaying solve bonuses, time-costed hints and one rewarded continue
- optional campaign clock that starts on the first move and never locks a timed-out level
- undo/reset, first-sight mechanic lessons, 90-second stuck rescue prompt and hints
- four usable helpers, persistent/refilling inventory, rewarded bundles, required-tool safety and animated prototype sprite strips
- polarity, switches, gates, splitters, cascades, block pushing and full-cell coverage
- generated overlapping PCM sound effects with a persisted sound toggle
- AppLovin MAX mediation seam, external credentials, consent persistence, rewarded placements, retry and paced interstitials
- Android and iOS projects with portrait configuration and baseline ad/privacy declarations

## Requirements

- Flutter 3.41.8 or a newer compatible stable release
- Dart 3.11+
- Android: Android SDK plus JDK 17 or newer supported by the generated Gradle version
- iOS: current Xcode on macOS; deployment target is iOS 15

## Run and verify

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Native release examples:

```bash
flutter build appbundle --release
flutter build ipa --release
```

This workspace was validated on Flutter 3.41.8/Dart 3.11.5 with `flutter analyze` and all 83 automated tests. The available build environment has no Android SDK, Xcode, emulator or physical device; signed APK/AAB/IPA builds and hardware ad/audio validation must therefore run on the appropriate build hosts.

## Advertising

Development builds need no ad credentials. If the five MAX values are absent, `MaxAdService` is a safe no-op and the app still starts and plays.

For auction-backed production demand, adapter setup, CI secret defines, iOS SKAdNetwork requirements, CMP/ATT checks and release validation, follow [MEDIATION_SETUP.md](MEDIATION_SETUP.md).

## Project layout

```text
android/                  native Android project
ios/                      native iOS project
assets/art/               prototype helper/effect sprite strips
assets/levels/levels.json 5,082-level vault
lib/data/                 level model, progression, Daily and timed modes
lib/game/                 pure rules engine, helpers, renderer and sound synth
lib/services/             audio, MAX mediation, streaks and platform seams
lib/ui/                   launch flow, campaign shell, map, sheets and overlays
test/                     engine, campaign, modes, services and widget startup tests
```

## Rules preserved by the engine

- Every non-wall cell must be covered exactly once.
- Signals leave a source at `+`; each `◈` switch flips polarity.
- A bulb lights only when reached with its demanded sign.
- Wires flow from sources, and completed wires resist accidental cuts.
- Par counts wire legs, so splitter boards can still earn three stars.
- Tools are never access-gated by ads. The player starts with charges, refills by playing, and is granted a required tool if necessary.

The pure `BoardState` engine and the full campaign audit remain covered by automated tests. `test/startup_test.dart` also renders the real game screen to catch first-frame crashes that rules-only tests cannot see.
