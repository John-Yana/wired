import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

/// HOW OFFLINE PLAY IS HANDLED - please read before changing this.
///
/// The instinct is: "block play without internet, otherwise we lose ad
/// revenue." That instinct costs more revenue than it saves. Reasons:
///
/// 1. An ad that can't load earns you exactly nothing whether or not you
///    also blocked the player. Blocking adds zero revenue on that impression.
/// 2. It converts a brief tunnel/lift/flight into a hard failure. Puzzle
///    games are *commuter* games - the underground is peak session time.
/// 3. Sessions that start offline usually finish online. If you let them
///    play, you collect the interstitial when connectivity returns. If you
///    lock them out, they close the app and often never reopen it.
/// 4. "Requires internet" tanks store ratings. One-star reviews saying
///    "won't work on the train" are permanent and they suppress installs.
/// 5. It breaks review: Apple reviewers test in conditions you don't
///    control, and an app that shows a blocking wall can get rejected under
///    App Store Review 4.2.3 (apps must be functional without unnecessary
///    network dependence).
///
/// THE ACTUAL POLICY: play is always allowed. Ads are opportunistic. We
/// queue up the "ad debt" accrued offline and settle it on reconnect, capped
/// so the player never gets hammered with a backlog.
class ConnectivityPolicy {
  ConnectivityPolicy({this.maxQueuedInterstitials = 1});

  /// Never show more than this many make-up interstitials on reconnect.
  /// A backlog dump is the fastest way to get uninstalled.
  final int maxQueuedInterstitials;

  final _conn = Connectivity();
  bool _online = true;
  int _queued = 0;

  bool get isOnline => _online;
  int get queuedInterstitials => _queued;

  StreamSubscription? _sub;

  Future<void> init() async {
    _online = _has(await _conn.checkConnectivity());
    _sub = _conn.onConnectivityChanged.listen((r) => _online = _has(r));
  }

  bool _has(List<ConnectivityResult> r) =>
      r.isNotEmpty && !r.every((e) => e == ConnectivityResult.none);

  /// Call when an interstitial *would* have shown but there was no network.
  void noteMissedInterstitial() {
    if (_queued < maxQueuedInterstitials) _queued++;
  }

  /// Call at a natural break once back online. Returns true if a make-up
  /// interstitial should be shown now.
  bool consumeQueued() {
    if (!_online || _queued <= 0) return false;
    _queued--;
    return true;
  }

  /// The ONLY things that genuinely require connectivity. Gate these, not
  /// the core game.
  static const requiresNetwork = <String>{
    'daily_challenge_leaderboard',
    'streak_insurance_ad',
    'cloud_save_sync',
    'new_level_pack_download',
    'iap_purchase',
  };

  void dispose() => _sub?.cancel();
}
