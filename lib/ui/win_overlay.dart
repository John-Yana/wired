import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The payoff moment.
///
/// There is deliberately NO pop-up with a "Next" button: the bulbs light, the
/// stars fly in, the points count up, and the game cross-fades to the next
/// board on its own. A modal here would turn a two-second reward into a chore
/// repeated five thousand times.
class WinOverlay extends StatefulWidget {
  const WinOverlay({
    super.key,
    required this.stars,
    required this.points,
    required this.total,
    this.newBest = false,
  });

  final int stars;
  final int points;
  final int total;
  final bool newBest;

  @override
  State<WinOverlay> createState() => _WinOverlayState();
}

class _WinOverlayState extends State<WinOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // fade the whole thing back out at the end so the next board is clean
          final fade = t < 0.85 ? 1.0 : (1 - (t - 0.85) / 0.15);
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Stars(stars: widget.stars, t: t),
                const SizedBox(height: 14),
                _Points(points: widget.points, total: widget.total, t: t),
                if (widget.newBest && t > 0.5) ...[
                  const SizedBox(height: 8),
                  const Text('NEW BEST',
                      style: TextStyle(
                          color: Color(0xFFFFD166),
                          fontSize: 12,
                          letterSpacing: 3,
                          fontWeight: FontWeight.w800)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.stars, required this.t});
  final int stars;
  final double t;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (i) {
        // each star lands in turn, with an overshoot so it feels struck
        final start = 0.10 + i * 0.16;
        final k = ((t - start) / 0.28).clamp(0.0, 1.0);
        final earned = i < stars;
        final scale = k == 0
            ? 0.0
            : (k < 1 ? 1.6 - 0.6 * Curves.easeOutBack.transform(k) : 1.0);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Transform.scale(
            scale: scale,
            child: Icon(
              earned ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 54,
              color: earned ? const Color(0xFFFFD166) : const Color(0xFF2A3550),
            ),
          ),
        );
      }),
    );
  }
}

class _Points extends StatelessWidget {
  const _Points({required this.points, required this.total, required this.t});
  final int points;
  final int total;
  final double t;

  @override
  Widget build(BuildContext context) {
    // count up rather than snapping - a rolling number reads as a reward
    final k = ((t - 0.30) / 0.45).clamp(0.0, 1.0);
    final shown = (points * Curves.easeOutCubic.transform(k)).round();
    final pop = 1.0 + 0.18 * math.sin(k * math.pi);
    return Column(
      children: [
        Transform.scale(
          scale: pop,
          child: Text('+$shown',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.w900)),
        ),
        Text('$total points',
            style: const TextStyle(color: Color(0xFF9FB0CC), fontSize: 12.5)),
      ],
    );
  }
}
