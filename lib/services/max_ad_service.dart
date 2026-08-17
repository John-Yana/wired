import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:applovin_max/applovin_max.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ad_service.dart';

/// AppLovin MAX mediation implementation.
///
/// MAX runs eligible mediated networks through bidding/auto-CPM, rather than
/// choosing one ad network in Dart. Configure Google, Meta, Unity and other
/// demand partners in the MAX dashboard; the SDK returns the winning ad.
///
/// Secrets are build-time defines, never source-controlled:
///   --dart-define=MAX_SDK_KEY=...
///   --dart-define=MAX_ANDROID_REWARDED_ID=...
///   --dart-define=MAX_ANDROID_INTERSTITIAL_ID=...
///   --dart-define=MAX_IOS_REWARDED_ID=...
///   --dart-define=MAX_IOS_INTERSTITIAL_ID=...
///
/// With no key or unit IDs this class is a safe no-op. Most importantly it
/// never initializes a native ad SDK with a placeholder and cannot turn a
/// missing production credential into a launch crash.
class MaxAdService with InterstitialPacing implements AdService {
  static const _sdkKey = String.fromEnvironment('MAX_SDK_KEY');
  static const _androidRewarded =
      String.fromEnvironment('MAX_ANDROID_REWARDED_ID');
  static const _androidInterstitial =
      String.fromEnvironment('MAX_ANDROID_INTERSTITIAL_ID');
  static const _iosRewarded = String.fromEnvironment('MAX_IOS_REWARDED_ID');
  static const _iosInterstitial =
      String.fromEnvironment('MAX_IOS_INTERSTITIAL_ID');

  static const _removedKey = 'rewire_ads_removed';
  static const _consentKey = 'rewire_ad_personalised';
  static const _maxRetries = 6;

  String get _rewarded => Platform.isIOS ? _iosRewarded : _androidRewarded;
  String get _interstitial =>
      Platform.isIOS ? _iosInterstitial : _androidInterstitial;

  bool _initialized = false;
  bool _removed = false;
  bool _showingRewarded = false;
  bool _showingInterstitial = false;
  int _rewardedRetries = 0;
  int _interstitialRetries = 0;
  Completer<bool>? _rewardedResult;
  Completer<bool>? _interstitialResult;
  bool _rewardEarned = false;

  bool get configured {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return false;
    return _sdkKey.isNotEmpty &&
        _rewarded.isNotEmpty &&
        _interstitial.isNotEmpty;
  }

  @override
  bool get adsRemoved => _removed;

  @override
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _removed = prefs.getBool(_removedKey) ?? false;
    final consent = prefs.getBool(_consentKey) ?? false;

    if (_initialized || !configured) return;
    try {
      AppLovinMAX.setHasUserConsent(consent);
      final result = await AppLovinMAX.initialize(_sdkKey);
      if (result == null) return;
      _initialized = true;
      _installListeners();
      _loadRewarded();
      _loadInterstitial();
    } catch (error, stack) {
      // Bad, revoked or partially deployed production credentials must not
      // turn an ad failure into an app launch failure.
      debugPrint('MAX initialization failed; ads disabled: $error\n$stack');
    }
  }

  void _installListeners() {
    AppLovinMAX.setRewardedAdListener(RewardedAdListener(
      onAdLoadedCallback: (_) => _rewardedRetries = 0,
      onAdLoadFailedCallback: (_, __) => _retryRewarded(),
      onAdDisplayedCallback: (_) {},
      onAdDisplayFailedCallback: (_, __) {
        _finishRewarded(false);
        _retryRewarded();
      },
      onAdClickedCallback: (_) {},
      onAdHiddenCallback: (_) {
        _finishRewarded(_rewardEarned);
        _loadRewarded();
      },
      onAdReceivedRewardCallback: (_, __) => _rewardEarned = true,
    ));

    AppLovinMAX.setInterstitialListener(InterstitialListener(
      onAdLoadedCallback: (_) => _interstitialRetries = 0,
      onAdLoadFailedCallback: (_, __) => _retryInterstitial(),
      onAdDisplayedCallback: (_) {},
      onAdDisplayFailedCallback: (_, __) {
        _finishInterstitial(false);
        _retryInterstitial();
      },
      onAdClickedCallback: (_) {},
      onAdHiddenCallback: (_) {
        _finishInterstitial(true);
        _loadInterstitial();
      },
    ));
  }

  void _loadRewarded() {
    if (_initialized && _rewarded.isNotEmpty) {
      AppLovinMAX.loadRewardedAd(_rewarded);
    }
  }

  void _loadInterstitial() {
    if (_initialized && _interstitial.isNotEmpty) {
      AppLovinMAX.loadInterstitial(_interstitial);
    }
  }

  void _retryRewarded() {
    if (++_rewardedRetries > _maxRetries) return;
    final delay = math.pow(2, math.min(_maxRetries, _rewardedRetries)).toInt();
    Future<void>.delayed(Duration(seconds: delay), _loadRewarded);
  }

  void _retryInterstitial() {
    if (++_interstitialRetries > _maxRetries) return;
    final delay =
        math.pow(2, math.min(_maxRetries, _interstitialRetries)).toInt();
    Future<void>.delayed(Duration(seconds: delay), _loadInterstitial);
  }

  @override
  Future<bool> showRewarded(RewardedPlacement placement) async {
    if (!configured) return true;
    if (_showingRewarded || adsRemoved) return false;
    if (!_initialized) return true; // Failed to initialize: safe fallback
    if (await AppLovinMAX.isRewardedAdReady(_rewarded) != true) {
      _loadRewarded();
      return true; // Ad not ready: allow gameplay to continue without ad
    }
    _showingRewarded = true;
    _rewardEarned = false;
    final result = Completer<bool>();
    _rewardedResult = result;
    AppLovinMAX.showRewardedAd(_rewarded, placement: placement.name);
    return result.future.timeout(const Duration(minutes: 3), onTimeout: () {
      _finishRewarded(false);
      return false;
    });
  }

  void _finishRewarded(bool earned) {
    _showingRewarded = false;
    final c = _rewardedResult;
    _rewardedResult = null;
    if (c != null && !c.isCompleted) c.complete(earned);
  }

  @override
  Future<bool> maybeShowInterstitial() async {
    if (!_initialized || _showingInterstitial || adsRemoved) return false;
    if (!interstitialAllowed) return false;
    if (await AppLovinMAX.isInterstitialReady(_interstitial) != true) {
      _loadInterstitial();
      return false;
    }
    _showingInterstitial = true;
    final result = Completer<bool>();
    _interstitialResult = result;
    AppLovinMAX.showInterstitial(_interstitial, placement: 'level_break');
    final shown =
        await result.future.timeout(const Duration(minutes: 3), onTimeout: () {
      _finishInterstitial(false);
      return false;
    });
    if (shown) noteShown();
    return shown;
  }

  void _finishInterstitial(bool shown) {
    _showingInterstitial = false;
    final c = _interstitialResult;
    _interstitialResult = null;
    if (c != null && !c.isCompleted) c.complete(shown);
  }

  @override
  Future<void> setAdsRemoved(bool value) async {
    _removed = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_removedKey, value);
  }

  @override
  Future<void> setConsent(bool personalised) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_consentKey, personalised);
    if (configured && !kIsWeb) {
      AppLovinMAX.setHasUserConsent(personalised);
      if (!_initialized) await init();
    }
  }
}
