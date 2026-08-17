import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Remote tuning WITHOUT Firebase.
///
/// A single JSON file on any static host (S3, Cloudflare R2, GitHub Pages,
/// Netlify - anything with a URL) fetched once at launch and cached to disk.
///
/// What this gives us, which is the whole reason Remote Config was on the
/// list in the first place:
///   - change ad pacing without a store release
///   - retune the difficulty curve without a store release
///   - kill-switch a broken feature remotely
///
/// What it does NOT give us, honestly:
///   - A/B bucketing with statistical significance
///   - percentage rollouts
///   - per-user targeting
/// If those are ever genuinely needed, add firebase_remote_config on its own
/// at that point. It does not have to be bundled with Firebase Analytics.
///
/// Design rules, all of which follow from the offline-first policy:
///   1. NEVER block startup on the network. Defaults are compiled in.
///   2. Serve the cached copy instantly, refresh in the background.
///   3. A malformed or missing file must be a no-op, never a crash.
class RemoteConfigService {
  RemoteConfigService({
    this.url = 'https://config.rewire.game/v1/config.json',
    this.timeout = const Duration(seconds: 5),
  });

  final String url;
  final Duration timeout;

  static const _cacheKey = 'rewire_remote_config';
  static const _fetchedKey = 'rewire_remote_config_at';

  /// Compiled-in defaults. The game is fully playable and correctly tuned
  /// with these alone - the remote file only ever overrides.
  static const defaults = <String, dynamic>{
    'ad_bands': [
      {'upTo': 10, 'everyN': 1073741824, 'gapSeconds': 180},
      {'upTo': 25, 'everyN': 5, 'gapSeconds': 120},
      {'upTo': 60, 'everyN': 4, 'gapSeconds': 90},
      {'upTo': 999999, 'everyN': 3, 'gapSeconds': 60},
    ],
    'hint_first_free': true,
    'streak_insurance_enabled': true,
    'daily_enabled': true,
    'min_supported_build': 1,
  };

  Map<String, dynamic> _values = Map.of(defaults);
  Map<String, dynamic> get values => Map.unmodifiable(_values);

  T get<T>(String key, T fallback) {
    final v = _values[key];
    return v is T ? v : fallback;
  }

  /// Load the cached config synchronously-ish, then refresh in the
  /// background. Startup never waits on the network.
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null) {
      _apply(cached);
    }
    // fire and forget - a failed refresh simply leaves the cache in place
    unawaited(refresh());
  }

  Future<bool> refresh() async {
    try {
      final res = await http.get(Uri.parse(url)).timeout(timeout);
      if (res.statusCode != 200) return false;
      if (!_apply(res.body)) return false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, res.body);
      await prefs.setInt(_fetchedKey, DateTime.now().millisecondsSinceEpoch);
      return true;
    } catch (_) {
      // offline, DNS failure, timeout, garbage response - all non-fatal.
      return false;
    }
  }

  /// Merges remote values over the defaults. Returns false if the payload is
  /// unusable, in which case nothing changes.
  bool _apply(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final merged = Map<String, dynamic>.of(defaults);
      decoded.forEach((k, v) {
        if (k is String) merged[k] = v;
      });
      _values = merged;
      return true;
    } catch (_) {
      return false;
    }
  }

  DateTime? get lastFetched => _lastFetched;
  DateTime? _lastFetched;
}
