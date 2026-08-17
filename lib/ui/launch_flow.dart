import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_screen.dart';

/// Launch order matches the browser build exactly:
/// publisher splash on every launch -> first-run animated demo -> campaign.
class LaunchFlow extends StatefulWidget {
  const LaunchFlow({super.key});

  @override
  State<LaunchFlow> createState() => _LaunchFlowState();
}

class _LaunchFlowState extends State<LaunchFlow> {
  static const _demoKey = 'rewire_demo_seen';
  _LaunchStage _stage = _LaunchStage.splash;
  bool _demoSeen = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _prepare();
    _timer = Timer(const Duration(milliseconds: 2600), _leaveSplash);
  }

  Future<void> _prepare() async {
    final p = await SharedPreferences.getInstance();
    _demoSeen = p.getBool(_demoKey) ?? false;
  }

  void _leaveSplash() {
    if (!mounted || _stage != _LaunchStage.splash) return;
    setState(() => _stage = _demoSeen ? _LaunchStage.game : _LaunchStage.demo);
  }

  Future<void> _play() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_demoKey, true);
    if (mounted) setState(() => _stage = _LaunchStage.game);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        child: switch (_stage) {
          _LaunchStage.splash => _PublisherSplash(
              key: const ValueKey('splash'), onSkip: _leaveSplash),
          _LaunchStage.demo =>
            _DemoScreen(key: const ValueKey('demo'), onPlay: _play),
          _LaunchStage.game => const GameScreen(key: ValueKey('game')),
        },
      );
}

enum _LaunchStage { splash, demo, game }

class _PublisherSplash extends StatefulWidget {
  const _PublisherSplash({super.key, required this.onSkip});
  final VoidCallback onSkip;

  @override
  State<_PublisherSplash> createState() => _PublisherSplashState();
}

class _PublisherSplashState extends State<_PublisherSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2350))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSkip,
        child: ColoredBox(
          color: const Color(0xFF05070D),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final t = _c.value;
              final enter =
                  Curves.easeOutCubic.transform((t / .28).clamp(0, 1));
              final fade = t < .78 ? 1.0 : 1 - (t - .78) / .22;
              return Opacity(
                opacity: fade.clamp(0, 1),
                child: Transform.translate(
                  offset: Offset(0, 22 * (1 - enter)),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('BROUGHT TO YOU BY',
                            style: TextStyle(
                                color: Color(0xFF67738D),
                                fontSize: 10,
                                letterSpacing: 3.2,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 13),
                        ShaderMask(
                          shaderCallback: (r) => const LinearGradient(colors: [
                            Colors.white,
                            Color(0xFF00E5FF),
                            Color(0xFF9B6CFF)
                          ]).createShader(r),
                          child: const Text('13HALOS',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  letterSpacing: 1.5,
                                  fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(height: 8),
                        const Text('13halos.com',
                            style: TextStyle(
                                color: Color(0xFF71809D),
                                fontSize: 11,
                                letterSpacing: 1.4)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
}

class _DemoScreen extends StatefulWidget {
  const _DemoScreen({super.key, required this.onPlay});
  final VoidCallback onPlay;

  @override
  State<_DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<_DemoScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 14200))
    ..repeat();

  String _caption(double t) {
    if (t < .20) return 'Drag from each ▶ source to a matching circle.';
    if (t < .40) return 'Cover every single cell — no gaps allowed.';
    if (t < .61) return 'Each ◈ switch flips the signal: + → − → +';
    if (t < .79) return 'Arrive with the signal the node asks for.';
    return "Every cell filled, every node lit. That's a solve.";
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Column(
              children: [
                const Text('HOW IT WORKS',
                    style: TextStyle(
                        color: Color(0xFF8290AB),
                        letterSpacing: 3,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
                const Spacer(),
                AspectRatio(
                  aspectRatio: 1,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) => CustomPaint(
                      painter: _DemoPainter(_c.value),
                    ),
                  ),
                ),
                const Spacer(),
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => SizedBox(
                    height: 54,
                    child: Text(_caption(_c.value),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            height: 1.3,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: widget.onPlay,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: const Color(0xFF06121F),
                      backgroundColor: const Color(0xFF00E5FF)),
                  child: const Text('Play',
                      style: TextStyle(fontWeight: FontWeight.w900)),
                ),
                TextButton(
                    onPressed: () => _c.forward(from: 0),
                    child: const Text('Watch again')),
              ],
            ),
          ),
        ),
      );
}

class _DemoPainter extends CustomPainter {
  _DemoPainter(this.t);
  final double t;
  static const colours = [Color(0xFF00E5FF), Color(0xFFFF5F8F)];

  @override
  void paint(Canvas c, Size s) {
    const n = 5;
    final gap = math.min(s.width, s.height) / n;
    final origin = Offset((s.width - gap * n) / 2, (s.height - gap * n) / 2);
    final bg = Paint()..color = const Color(0xFF0D1322);
    final grid = Paint()
      ..color = const Color(0xFF202A40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    c.drawRRect(
        RRect.fromRectAndRadius(
            origin & Size.square(gap * n), const Radius.circular(20)),
        bg);
    for (var i = 0; i <= n; i++) {
      c.drawLine(
          origin + Offset(i * gap, 0), origin + Offset(i * gap, n * gap), grid);
      c.drawLine(
          origin + Offset(0, i * gap), origin + Offset(n * gap, i * gap), grid);
    }

    Offset p(int r, int col) =>
        origin + Offset((col + .5) * gap, (r + .5) * gap);
    final a = [p(0, 0), p(0, 1), p(1, 1), p(2, 1), p(2, 2), p(3, 2), p(4, 2)];
    final b = [
      p(4, 4),
      p(3, 4),
      p(2, 4),
      p(1, 4),
      p(0, 4),
      p(0, 3),
      p(1, 3),
      p(2, 3),
      p(3, 3),
      p(4, 3)
    ];
    drawPath(c, a, ((t - .04) / .50).clamp(0, 1), colours[0], gap);
    drawPath(c, b, ((t - .27) / .50).clamp(0, 1), colours[1], gap);

    for (final q in [p(1, 1), p(2, 3)]) {
      c.save();
      c.translate(q.dx, q.dy);
      c.rotate(math.pi / 4);
      c.drawRect(
          Rect.fromCenter(
              center: Offset.zero, width: gap * .28, height: gap * .28),
          Paint()..color = Colors.white);
      c.restore();
    }
    endpoint(c, p(0, 0), colours[0], true, gap);
    endpoint(c, p(4, 2), colours[0], false, gap, lit: t > .54);
    endpoint(c, p(4, 4), colours[1], true, gap);
    endpoint(c, p(4, 3), colours[1], false, gap, lit: t > .76);
  }

  void drawPath(
      Canvas c, List<Offset> pts, double amount, Color col, double gap) {
    if (amount <= 0) return;
    final count =
        (amount * (pts.length - 1)).clamp(0, pts.length - 1).toDouble();
    final whole = count.floor();
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i <= whole; i++) {
      p.lineTo(pts[i].dx, pts[i].dy);
    }
    if (whole < pts.length - 1) {
      final f = count - whole;
      p.lineTo(Offset.lerp(pts[whole], pts[whole + 1], f)!.dx,
          Offset.lerp(pts[whole], pts[whole + 1], f)!.dy);
    }
    c.drawPath(
        p,
        Paint()
          ..color = col.withValues(alpha: .22)
          ..strokeWidth = gap * .24
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    c.drawPath(
        p,
        Paint()
          ..color = col
          ..strokeWidth = gap * .10
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  void endpoint(Canvas c, Offset p, Color col, bool source, double gap,
      {bool lit = false}) {
    // Draw glow halo when lit
    if (lit) {
      c.drawCircle(p, gap * .52, Paint()..color = col.withValues(alpha: 0.12));
    }
    
    c.drawCircle(
        p, gap * .22, Paint()..color = lit ? col : const Color(0xFF121A2B));
    c.drawCircle(
        p,
        gap * .22,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    
    // Draw rays when lit
    if (lit) {
      final rayPaint = Paint()
        ..color = col.withValues(alpha: 0.75)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      
      const rayCount = 8;
      const innerRadius = 0.32;
      const outerRadius = 0.52;
      
      for (var i = 0; i < rayCount; i++) {
        final angle = (i / rayCount) * math.pi * 2 + math.pi / rayCount;
        final cos = math.cos(angle);
        final sin = math.sin(angle);
        
        final start = Offset(
          p.dx + cos * gap * innerRadius,
          p.dy + sin * gap * innerRadius,
        );
        final end = Offset(
          p.dx + cos * gap * outerRadius,
          p.dy + sin * gap * outerRadius,
        );
        
        c.drawLine(start, end, rayPaint);
      }
    }
    
    if (source) {
      final q = Path()
        ..moveTo(p.dx - gap * .06, p.dy - gap * .09)
        ..lineTo(p.dx + gap * .10, p.dy)
        ..lineTo(p.dx - gap * .06, p.dy + gap * .09)
        ..close();
      c.drawPath(q, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(covariant _DemoPainter oldDelegate) => oldDelegate.t != t;
}
