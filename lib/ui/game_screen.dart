import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/daily.dart';
import '../data/daily_run.dart';
import '../data/level.dart';
import '../data/progress.dart';
import '../data/timed_mode.dart';
import '../game/board_state.dart';
import '../game/helpers.dart';
import '../game/rewire_game.dart';
import '../main.dart';
import '../services/ad_service.dart';
import '../services/streak_service.dart';
import 'helper_tray.dart';
import 'level_map.dart';
import 'mechanic_sheet.dart';
import 'settings_sheet.dart';
import 'win_overlay.dart';

enum _PlayMode { campaign, daily, rush }

/// Complete play shell around the verified rules engine: persistent campaign,
/// replay map, Daily streaks, Rush, optional campaign timer, undo, helpers,
/// stuck rescue, sound/settings and ad-backed rewards.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key});

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen>
    with WidgetsBindingObserver {
  static const _kLevel = 'rewire_campaign_index';
  static const _kUnlocked = 'rewire_max_unlocked';
  static const _kPoints = 'rewire_points';
  static const _kInventory = 'rewire_inventory';
  static const _kTimed = 'rewire_timed_campaign';
  static const _kTimeScale = 'rewire_time_scale';
  static const _kPersonalised = 'rewire_personalised_ads';
  static const _kBugReports = 'rewire_bug_reports';

  List<Level> _levels = const [];
  BoardState? _state;
  RewireGame? _game;
  Inventory _inventory = Inventory();
  _PlayMode _mode = _PlayMode.campaign;
  int _campaignIndex = 0;
  int _maxUnlocked = 0;
  int _points = 0;
  int _dailyStreak = 0;
  DailyRunProgress? _dailyRunProgress;
  int _rushBoard = 0;
  bool _solving = false;
  bool _timedCampaign = false;
  bool _timerStarted = false;
  bool _timeExpired = false;
  bool _personalised = false;
  bool _stuckShown = false;
  double _timeScale = 1;
  double _campaignRemaining = 0;
  int _lastCoverage = 0;
  Set<String> _reportedBugKeys = <String>{};
  DateTime _lastGain = DateTime.now();
  RushRun? _rush;
  Timer? _ticker;
  int _effectSerial = 0;
  Helper? _effect;
  Widget? _win;
  String _message = 'Connect matching nodes and cover every cell.';

  AdService get _ads => ref.read(adServiceProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Deliberately do not count background time in either optional timer.
    // A phone call should not destroy a run.
  }

  Future<void> _load() async {
    final repo = ref.read(levelRepoProvider);
    if (repo.levels.isEmpty) return;
    
    // Preserve the repository's original campaign ordering and varied board
    // layouts. New mechanics must remain additive; do not discard legacy
    // levels merely because they predate the newer campaign constraints.
    final levels = repo.levels.where((l) => l.id > 0).toList();
    
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    _campaignIndex = (p.getInt(_kLevel) ?? 0).clamp(0, levels.length - 1);
    _maxUnlocked = (p.getInt(_kUnlocked) ?? _campaignIndex)
        .clamp(_campaignIndex, levels.length - 1);
    _points = p.getInt(_kPoints) ?? 0;
    _timedCampaign = p.getBool(_kTimed) ?? false;
    _timeScale = p.getDouble(_kTimeScale) ?? 1;
    _personalised = p.getBool(_kPersonalised) ?? false;
    _reportedBugKeys = (p.getStringList(_kBugReports) ?? const <String>[])
        .toSet();
    final stored = p.getString(_kInventory);
    if (stored != null) {
      try {
        _inventory = Inventory.fromJson(
            Map<String, dynamic>.from(jsonDecode(stored) as Map));
      } catch (_) {
        _inventory = Inventory();
      }
    }
    _levels = levels;
    _openLevel(levels[_campaignIndex]);
  }

  void _openLevel(Level level, {bool brief = true}) {
    final state = BoardState(level);
    _inventory.ensureFor(state.requiredTool);
    final game = RewireGame(
      state: state,
      onChanged: _boardChanged,
      onSolved: _solved,
      onMessage: _say,
    );
    game.onToolUsed = _toolUsed;
    final (have, _) = state.coverage();
    setState(() {
      _state = state;
      _game = game;
      _solving = false;
      _win = null;
      _timerStarted = _mode == _PlayMode.rush;
      _timeExpired = false;
      _stuckShown = false;
      _lastCoverage = have;
      _lastGain = DateTime.now();
      _campaignRemaining = _levelSeconds(level).toDouble();
      _message = _openingMessage(level);
    });
    unawaited(_saveInventory());
    if (brief && _mode == _PlayMode.campaign) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final pending = await pendingFor(level);
        if (pending.isNotEmpty && mounted) {
          await showBriefings(context, pending);
        }
      });
    }
  }

  int _levelSeconds(Level l) => math.max(45,
      ((l.fillableCells * 2.6 + l.allLegs.length * 8) * _timeScale).round());

  String _openingMessage(Level level) {
    if (level.required != null) {
      return 'This board needs the ${HelperInfo.byId(level.required!.tool)?.label ?? 'right helper'}.';
    }
    if (level.meta.inverters > 0 || level.meta.gates > 0) {
      return 'Every cable starts +. Match its color to a diamond; crossing it flips + and −.';
    }
    return 'Connect every colour and cover every open cell.';
  }

  void _boardChanged() {
    final s = _state;
    if (s == null || !mounted) return;
    final (have, _) = s.coverage();
    if (!_timerStarted &&
        (s.drawing.length > 1 || s.strokes > 0 || s.paths.isNotEmpty)) {
      _timerStarted = true;
    }
    if (have > _lastCoverage) {
      _lastCoverage = have;
      _lastGain = DateTime.now();
      _stuckShown = false;
    }
    setState(() {});
  }

  void _tick() {
    if (!mounted || _state == null || _solving) return;
    if (_mode == _PlayMode.rush) {
      final run = _rush;
      if (run != null && !run.ended && run.tick(1)) {
        setState(() {});
        unawaited(_showRushEnded());
        return;
      }
    } else if (_mode == _PlayMode.campaign &&
        _timedCampaign &&
        _timerStarted &&
        !_timeExpired) {
      _campaignRemaining -= 1;
      if (_campaignRemaining <= 0) {
        _campaignRemaining = 0;
        _timeExpired = true;
        _say("Time's up — keep going. This level never locks you out.");
      }
    }
    if (!_stuckShown &&
        DateTime.now().difference(_lastGain) >= const Duration(seconds: 90)) {
      _stuckShown = true;
      unawaited(_showStuck());
    }
    setState(() {});
  }

  void _say(String text) {
    if (!mounted) return;
    setState(() => _message = text);
  }

  Future<void> _solved() async {
    final state = _state;
    if (state == null || _solving) return;
    _solving = true;
    final stars = state.stars;
    final earned = stars * 100;
    _points += earned;
    _inventory.restock();
    await _saveInventory();

    var newBest = false;
    if (_mode == _PlayMode.campaign) {
      newBest = await Progress.record(state.level.id, stars);
      _ads.notePlayed();
      if (_campaignIndex >= _maxUnlocked && _maxUnlocked < _levels.length - 1) {
        _maxUnlocked++;
      }
      await _saveCampaign();
    } else if (_mode == _PlayMode.daily) {
      final runComplete = await DailyRun.recordLevelCompletion(
        _levels,
        DateTime.now(),
        state.level.id,
      );
      if (runComplete) {
        _dailyStreak = await StreakService.recordCompletion(DateTime.now());
      }
    } else {
      _rush?.onSolved();
      _rushBoard++;
    }
    if (!mounted) return;
    setState(() {
      _win = WinOverlay(
        key: ValueKey('win-${DateTime.now().microsecondsSinceEpoch}'),
        stars: stars,
        points: earned,
        total: _points,
        newBest: newBest,
      );
    });
    await Future<void>.delayed(const Duration(milliseconds: 1450));
    if (!mounted) return;

    switch (_mode) {
      case _PlayMode.campaign:
        if (_campaignIndex < _levels.length - 1) _campaignIndex++;
        await _saveCampaign();
        await _ads.maybeShowInterstitial();
        if (mounted) _openLevel(_levels[_campaignIndex]);
      case _PlayMode.daily:
        _dailyRunProgress = await DailyRun.progress(_levels, DateTime.now());
        if (_dailyRunProgress?.isComplete ?? false) {
          await _dailyComplete();
        } else if (_dailyRunProgress?.current != null) {
          await _dailyLevelComplete();
          _openLevel(_dailyRunProgress!.current!);
        }
      case _PlayMode.rush:
        if (_rush?.ended == true) {
          await _showRushEnded();
        } else {
          final next = (_rushBoard * 37 + Daily.dayNumber(DateTime.now())) %
              _levels.length;
          _openLevel(_levels[next], brief: false);
        }
    }
  }

  Future<void> _saveCampaign() async {
    final p = await SharedPreferences.getInstance();
    await Future.wait([
      p.setInt(_kLevel, _campaignIndex),
      p.setInt(_kUnlocked, _maxUnlocked),
      p.setInt(_kPoints, _points),
    ]);
  }

  Future<void> _saveInventory() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kInventory, jsonEncode(_inventory.toJson()));
  }

  void _toolUsed(Helper helper) {
    if (!_inventory.spend(helper)) return;
    setState(() {
      _effect = helper;
      _effectSerial++;
    });
    unawaited(_saveInventory());
    Future<void>.delayed(const Duration(milliseconds: 1050), () {
      if (mounted && _effect == helper) setState(() => _effect = null);
    });
  }

  Future<void> _showHelpers() async {
    final state = _state;
    final game = _game;
    if (state == null || game == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => HelperTray(
        inventory: _inventory,
        state: state,
        armed: game.armed,
        onArm: (h) => setState(() => game.armed = h),
        onWatchAd: () {
          Navigator.pop(context);
          unawaited(_rewardHelpers());
        },
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _rewardHelpers() async {
    final earned = await _ads.showRewarded(RewardedPlacement.helperBundle);
    if (!mounted || !earned) return;
    final pick = await showDialog<Helper>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose your +2'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final h in Helper.values)
              ActionChip(
                avatar: const Icon(Icons.handyman, size: 17),
                label: Text(h.label),
                onPressed: () => Navigator.pop(context, h),
              ),
          ],
        ),
      ),
    );
    if (pick != null) {
      _inventory.grant(pick, 2);
      await _saveInventory();
      _say('+2 ${pick.label} charges');
    }
  }

  Future<void> _hint() async {
    final state = _state;
    if (state == null || _solving) return;
    if (_mode == _PlayMode.rush) {
      _rush?.onHint();
      if (_rush?.ended == true) {
        await _showRushEnded();
        return;
      }
    } else {
      final earned = await _ads.showRewarded(RewardedPlacement.hintReveal);
      if (!earned) {
        _say('Hint video was not completed.');
        return;
      }
    }
    if (state.giveHint()) {
      _lastGain = DateTime.now();
      _say(_mode == _PlayMode.rush
          ? 'Hint revealed · −10 seconds'
          : 'A route segment has been revealed.');
      setState(() {});
      if (state.checkWin().won) _solved();
    } else {
      _say('No unfinished route is left to reveal.');
    }
  }

  void _undo() {
    final s = _state;
    if (s != null && s.undo()) {
      _say('Last move undone');
      _boardChanged();
    }
  }

  void _reset() {
    _state?.reset();
    _say('Board reset');
    _boardChanged();
  }

  Future<void> _showStuck() async {
    if (!mounted || _solving) return;
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.lightbulb_outline, color: Color(0xFFFFD166)),
        title: const Text('Need a nudge?'),
        content: const Text(
            'The board has not gained any coverage for a while. You can reveal a route segment, reset, or keep experimenting.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, 'keep'),
              child: const Text('Keep trying')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'reset'),
              child: const Text('Reset')),
          FilledButton(
              onPressed: () => Navigator.pop(context, 'hint'),
              child: const Text('Show a hint')),
        ],
      ),
    );
    if (action == 'reset') _reset();
    if (action == 'hint') await _hint();
    _lastGain = DateTime.now();
  }

  Future<void> _openMap() async {
    if (_levels.isEmpty) return;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LevelMap(
        levels: _levels,
        currentIndex: _campaignIndex,
        maxUnlocked: _maxUnlocked,
      ),
    );
    if (picked != null && mounted) {
      _mode = _PlayMode.campaign;
      _campaignIndex = picked;
      await _saveCampaign();
      _openLevel(_levels[picked]);
    }
  }

  Future<void> _openSettings() async {
    final sound = ref.read(audioServiceProvider)?.enabled ?? true;
    final result = await showModalBottomSheet<SettingsResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SettingsSheet(
        timed: _timedCampaign,
        multiplier: _timeScale,
        sound: sound,
          personalisedAds: _personalised,
          profileText:
              'Campaign level ${_campaignIndex + 1} of ${_levels.length}\nUnlocked through level ${_maxUnlocked + 1}\nPoints: $_points',
        ),
    );
    if (result == null) return;
    _timedCampaign = result.timed;
    _timeScale = result.multiplier;
    _personalised = result.personalisedAds;
    await ref.read(audioServiceProvider)?.setEnabled(result.sound);
    await _ads.setConsent(result.personalisedAds);
    final p = await SharedPreferences.getInstance();
    await Future.wait([
      p.setBool(_kTimed, _timedCampaign),
      p.setDouble(_kTimeScale, _timeScale),
      p.setBool(_kPersonalised, _personalised),
    ]);
    if (_state != null) {
      _campaignRemaining = _levelSeconds(_state!.level).toDouble();
    }
    if (mounted) setState(() {});
  }

  String _bugReportBody() {
    final state = _state;
    final levelId = state?.level.id ?? 'unknown';
    final (have, need) = state?.coverage() ?? (0, 0);
    final modeName = switch (_mode) {
      _PlayMode.campaign => 'Campaign',
      _PlayMode.daily => 'Daily',
      _PlayMode.rush => 'Rush',
    };
    final helperState = _inventory.toJson();
    return [
      'Rewire bug report',
      '',
      'Mode: $modeName',
      'Level: $levelId',
      'Progress: $have/$need cells covered',
      'Strokes: ${state?.strokes ?? 0}',
      'Hints used: ${state?.hintsUsed ?? 0}',
      'Inventory: ${helperState.entries.map((e) => '${e.key}:${e.value}').join(', ')}',
      'Platform: ${Theme.of(context).platform.name}',
      '',
      'What happened:',
      '1. ',
      '',
      'Expected behavior:',
      '1. ',
      '',
      'Additional notes:',
      '1. ',
    ].join('\n');
  }

  String _bugReportKey() {
    final state = _state;
    final levelId = state?.level.id ?? -1;
    return '${_mode.name}:$levelId:${state?.strokes ?? 0}:${state?.paths.length ?? 0}:${state?.requiredTool ?? 'none'}';
  }

  Future<void> _markBugReported() async {
    final key = _bugReportKey();
    _reportedBugKeys.add(key);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBugReports, _reportedBugKeys.toList());
  }

  Future<void> _reportBug() async {
    final currentKey = _bugReportKey();
    if (_reportedBugKeys.contains(currentKey)) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Bug already reported'),
          content: const Text(
            'We already captured this board state, so there is no need to send it again.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.bug_report_outlined,
            color: Color(0xFF00E5FF), size: 34),
        title: const Text('Report a bug'),
        content: const Text(
          'This sends the current level and board state so we can investigate the issue. You can add the exact steps in your email app after it opens.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open mail app'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final uri = Uri(
      scheme: 'mailto',
      path: 'bugs@rewiregame.com',
      queryParameters: {
        'subject': 'Rewire bug report',
        'body': _bugReportBody(),
      },
    );

    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication)
          .timeout(const Duration(milliseconds: 800));
    } catch (_) {
      launched = false;
    }

    await _markBugReported();

    if (!launched) {
      await Clipboard.setData(ClipboardData(text: _bugReportBody()));
      if (!mounted) return;
      _say('Bug details copied — paste them into an email to bugs@rewiregame.com');
      return;
    }

    if (!mounted) return;
    _say('Bug report queued. Thanks for helping us fix this board.');
  }

  Future<void> _enterCampaign() async {
    _mode = _PlayMode.campaign;
    _rush = null;
    _openLevel(_levels[_campaignIndex]);
  }

  Future<void> _enterDaily() async {
    final now = DateTime.now();
    _dailyRunProgress = await DailyRun.progress(_levels, now);
    var status = await StreakService.status(now);
    if (!mounted) return;

    final run = _dailyRunProgress?.run ?? [];
    if (run.isEmpty) {
      _say('Daily challenge unavailable - no valid levels found.');
      return;
    }

    final play = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.local_fire_department,
            color: Color(0xFFFF8A4C), size: 38),
        title: const Text('Daily Challenge'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${status.current} day streak',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(_streakCopy(status), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text('Today\'s mission: ${run.length}-level run',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF7787A5))),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < run.length; i++)
                Chip(
                  label: Text('Level ${i + 1}'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFF2A2A3E),
                )
            ],
          ),
          if (status.state == StreakState.recoverable) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () async {
                final ok =
                    await _ads.showRewarded(RewardedPlacement.streakInsurance);
                if (ok) await StreakService.applyInsurance(now);
                if (context.mounted) Navigator.pop(context, true);
              },
              icon: const Icon(Icons.shield_outlined),
              label: const Text('Insure streak & play'),
            ),
          ],
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(status.state == StreakState.doneToday
                  ? 'Replay'
                  : 'Play today')),
        ],
      ),
    );
    if (play != true || !mounted) return;
    status = await StreakService.status(now);
    _dailyStreak = status.current;
    _mode = _PlayMode.daily;
    _rush = null;
    _openLevel(_dailyRunProgress!.run.first, brief: false);
  }

  String _streakCopy(StreakStatus s) => switch (s.state) {
        StreakState.doneToday =>
          "Today's circuit is complete. Replay it whenever you like.",
        StreakState.active =>
          'One puzzle. Same challenge for everyone. Keep the flame alive.',
        StreakState.recoverable =>
          'You missed one day. A streak shield can bridge the gap.',
        StreakState.broken => 'Start a fresh streak with today’s puzzle.',
      };

  Future<void> _dailyLevelComplete() async {
    final progress = _dailyRunProgress;
    if (progress == null || progress.isComplete) return;
    if (!mounted) return;
    _say('${progress.remaining} levels remaining in your run');
  }

  Future<void> _dailyComplete() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.local_fire_department,
            color: Color(0xFFFF8A4C), size: 44),
        title: const Text('Daily complete'),
        content: Text('🔥 $_dailyStreak day streak',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to campaign'))
        ],
      ),
    );
    if (mounted) await _enterCampaign();
  }

  Future<void> _enterRush() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.bolt, color: Color(0xFFFFD166), size: 42),
        title: const Text('Rush'),
        content: const Text(
            'Start with 2:00. Every solve adds up to 12 seconds, then the bonus decays. Hints cost 10 seconds. How many boards can you clear?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start run')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    _mode = _PlayMode.rush;
    _rushBoard = 0;
    _rush =
        RushRun(config: const RushConfig(startSeconds: 120), now: DateTime.now);
    final first = Daily.dayNumber(DateTime.now()) % _levels.length;
    _openLevel(_levels[first], brief: false);
  }

  Future<void> _showRushEnded() async {
    final run = _rush;
    if (!mounted || run == null || !run.ended) return;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.timer_off_outlined,
            color: Color(0xFFFF4D9D), size: 42),
        title: const Text('Run complete'),
        content: Text(
            '${run.solved} circuit${run.solved == 1 ? '' : 's'} solved',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, 'campaign'),
              child: const Text('Campaign')),
          if (run.canContinue)
            FilledButton(
                onPressed: () => Navigator.pop(context, 'continue'),
                child: const Text('Watch · +15 sec')),
          OutlinedButton(
              onPressed: () => Navigator.pop(context, 'again'),
              child: const Text('Again')),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'continue') {
      final ok = await _ads.showRewarded(RewardedPlacement.skipLevel);
      if (ok && run.useContinue()) setState(() {});
      return;
    }
    if (choice == 'again') {
      await _enterRush();
    } else {
      await _enterCampaign();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final game = _game;
    if (state == null || game == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final (have, need) = state.coverage();
    final progress = need == 0 ? 0.0 : have / need;
    final levelNo =
        _mode == _PlayMode.campaign ? _campaignIndex + 1 : state.level.id;

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          _topBar(),
          _modeBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: InkWell(
                    onTap: _mode == _PlayMode.campaign ? _openMap : null,
                    child: Row(children: [
                      Flexible(
                        child: Text(
                            _mode == _PlayMode.daily
                                ? 'Daily circuit'
                                : _mode == _PlayMode.rush
                                    ? 'Rush board ${_rushBoard + 1}'
                                    : 'Level $levelNo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                      ),
                      if (_mode == _PlayMode.campaign)
                        const Icon(Icons.expand_more,
                            size: 20, color: Color(0xFF7C89A8)),
                    ]),
                  ),
                ),
                Text('cells $have/$need  ·  drags ${state.strokes}',
                    style: const TextStyle(
                        color: Color(0xFF94A3BE),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5,
                  backgroundColor: const Color(0xFF162039),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF00E5FF)),
                ),
              ),
              if (_showsTimer) ...[
                const SizedBox(height: 7),
                _timerStrip(),
              ],
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Stack(alignment: Alignment.center, children: [
                AbsorbPointer(
                  absorbing: _solving || (_rush?.ended ?? false),
                  child: GameWidget(game: game),
                ),
                if (_effect != null)
                  SpriteToolEffect(
                      key: ValueKey(_effectSerial), helper: _effect!),
                if (_win != null) Positioned.fill(child: _win!),
              ]),
            ),
          ),
          _polarityLegend(),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 5),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Text(
                _message,
                key: ValueKey(_message),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Color(0xFF9AA9C4), fontSize: 11.5, height: 1.25),
              ),
            ),
          ),
          _controls(),
        ]),
      ),
    );
  }

  bool get _showsTimer =>
      _mode == _PlayMode.rush ||
      (_mode == _PlayMode.campaign && _timedCampaign);

  Widget _topBar() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 5, 8, 0),
        child: Row(children: [
          Container(
            width: 31,
            height: 31,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: const LinearGradient(
                  colors: [Color(0xFF00E5FF), Color(0xFFB07CFF)]),
            ),
            child: const Icon(Icons.cable, color: Color(0xFF06121F), size: 19),
          ),
          const SizedBox(width: 9),
          const Text('REWIRE',
              style: TextStyle(
                  fontSize: 17,
                  letterSpacing: 2.2,
                  fontWeight: FontWeight.w900)),
          const Spacer(),
          _smallPill('★ $_points', const Color(0xFFFFD166)),
          const SizedBox(width: 4),
          IconButton(
              tooltip: 'Report a bug',
              onPressed: _reportBug,
              icon: const Icon(Icons.bug_report_outlined, size: 21)),
          const SizedBox(width: 2),
          IconButton(
              tooltip: 'Settings',
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_outlined, size: 21)),
        ]),
      );

  Widget _modeBar() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 3, 14, 0),
        child: Row(children: [
          Expanded(
              child: _modeButton('CAMPAIGN', Icons.route_outlined,
                  _PlayMode.campaign, _enterCampaign)),
          const SizedBox(width: 7),
          Expanded(
              child: _modeButton('DAILY', Icons.local_fire_department_outlined,
                  _PlayMode.daily, _enterDaily)),
          const SizedBox(width: 7),
          Expanded(
              child: _modeButton(
                  'RUSH', Icons.bolt_outlined, _PlayMode.rush, _enterRush)),
        ]),
      );

  Widget _modeButton(String label, IconData icon, _PlayMode mode,
      Future<void> Function() action) {
    final selected = _mode == mode;
    return SizedBox(
      height: 35,
      child: OutlinedButton.icon(
        onPressed: selected ? null : action,
        icon: Icon(icon, size: 15),
        label: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: .8)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          foregroundColor:
              selected ? const Color(0xFF06121F) : const Color(0xFFAAB7CF),
          disabledForegroundColor:
              selected ? const Color(0xFF06121F) : const Color(0xFFAAB7CF),
          backgroundColor:
              selected ? const Color(0xFF00E5FF) : const Color(0xFF0A1120),
          disabledBackgroundColor:
              selected ? const Color(0xFF00E5FF) : const Color(0xFF0A1120),
          side: BorderSide(
              color:
                  selected ? const Color(0xFF00E5FF) : const Color(0xFF1B2740)),
        ),
      ),
    );
  }

  Widget _timerStrip() {
    final seconds = _mode == _PlayMode.rush
        ? (_rush?.remaining.ceil() ?? 0)
        : _campaignRemaining.ceil();
    final urgent = seconds <= 15;
    final text =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: urgent ? const Color(0xFF35111F) : const Color(0xFF0C1A2B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: urgent ? const Color(0xFFFF4D9D) : const Color(0xFF1B3851)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.timer_outlined,
            size: 16,
            color: urgent ? const Color(0xFFFF4D9D) : const Color(0xFF00E5FF)),
        const SizedBox(width: 6),
        Text(_timeExpired ? "TIME'S UP · KEEP GOING" : text,
            style: TextStyle(
                color: urgent ? const Color(0xFFFF7AB4) : Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1)),
        if (_mode == _PlayMode.rush) ...[
          const SizedBox(width: 8),
          Text('+${_rush?.nextBonus.ceil() ?? 12}s next',
              style: const TextStyle(color: Color(0xFF7CFF6B), fontSize: 10.5)),
        ],
      ]),
    );
  }

  Widget _polarityLegend() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF09101D),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFF17233A)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.play_arrow_rounded,
                    color: Color(0xFF00E5FF), size: 17),
                SizedBox(width: 4),
                Text('Every cable starts ',
                    style: TextStyle(
                        color: Color(0xFFD9E5FF),
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
                Text('+',
                    style: TextStyle(
                        color: Color(0xFF7CFF6B),
                        fontSize: 13,
                        fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 4),
            const Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              runSpacing: 3,
              children: [
                Text('Match the cable color to ◈',
                    style: TextStyle(
                        color: Color(0xFFB7C6E2),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600)),
                Text('◈ flips + / −',
                    style: TextStyle(
                        color: Color(0xFFD9E5FF),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
                Text('Gates require the arriving sign',
                    style: TextStyle(
                        color: Color(0xFFB7C6E2),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      );

  Widget _controls() => Padding(
        padding: EdgeInsets.fromLTRB(
            12, 3, 12, 8 + MediaQuery.viewPaddingOf(context).bottom * .15),
        child: Row(children: [
          _control(Icons.undo_rounded, 'Undo', _state!.canUndo ? _undo : null),
          _control(Icons.refresh_rounded, 'Reset', _reset),
          _control(Icons.lightbulb_outline,
              _mode == _PlayMode.rush ? 'Hint −10s' : 'Hint', _hint),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: _showHelpers,
              icon: const Icon(Icons.handyman_outlined, size: 18),
              label: Text('Helpers · ${_inventory.total}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 11.5)),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 46),
                backgroundColor: const Color(0xFFFF8A4C),
                foregroundColor: const Color(0xFF1A0C05),
              ),
            ),
          ),
        ]),
      );

  Widget _control(IconData icon, String label, VoidCallback? onTap) => Expanded(
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    fontSize: 9.5, fontWeight: FontWeight.w800)),
          ]),
        ),
      );

  Widget _smallPill(String text, Color colour) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0A1120),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF1B2740)),
        ),
        child: Text(text,
            style: TextStyle(
                color: colour, fontWeight: FontWeight.w900, fontSize: 10.5)),
      );
}

/// Plays a real sprite strip over the board when a helper acts. The prototype
/// characters are no longer static decoration: every charge has a short,
/// readable character/effect animation.
class SpriteToolEffect extends StatefulWidget {
  const SpriteToolEffect({super.key, required this.helper});
  final Helper helper;

  @override
  State<SpriteToolEffect> createState() => _SpriteToolEffectState();
}

class _SpriteToolEffectState extends State<SpriteToolEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 980),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (asset, frames, size) = switch (widget.helper) {
      Helper.bomb => ('assets/art/bomb_strip_128.webp', 12, 128.0),
      Helper.hammer => ('assets/art/builder_96.webp', 8, 96.0),
      Helper.sparks => ('assets/art/sparks_96.webp', 8, 96.0),
      Helper.fitter => ('assets/art/digger_96.webp', 16, 96.0),
    };
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final frame =
              math.min(frames - 1, (_controller.value * frames).floor());
          final fade =
              _controller.value < .82 ? 1.0 : (1 - _controller.value) / .18;
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: .85 +
                  Curves.easeOutBack
                          .transform(_controller.value.clamp(0, .55) / .55) *
                      .25,
              child: SizedBox(
                width: size,
                height: size,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: size * frames,
                    maxWidth: size * frames,
                    minHeight: size,
                    maxHeight: size,
                    child: Transform.translate(
                      offset: Offset(-size * frame, 0),
                      child: Image.asset(asset,
                          width: size * frames,
                          height: size,
                          fit: BoxFit.fill,
                          alignment: Alignment.topLeft),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
