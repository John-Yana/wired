import 'dart:math' as math;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart';

import '../data/level.dart';
import 'board_state.dart';
import 'helpers.dart';
import 'sound.dart';

/// Wire identity colours. Single theme - a "Repipe" plumbing skin was built
/// and cut, because reskinning the same rules is not a second game.
const kWireColours = <Color>[
  Color(0xFF00E5FF),
  Color(0xFFFF4D9D),
  Color(0xFFFFD166),
  Color(0xFF7CFF6B),
  Color(0xFFB07CFF),
  Color(0xFFFF8A4C),
];
const kWireNames = <String>['blue', 'red', 'gold', 'green', 'purple', 'orange'];
const kPos = Color(0xFF7CFF6B);
const kNeg = Color(0xFFFF4D9D);
const kLine = Color(0xFF3D5A8F); // Brightened from 0xFF1B2740 for visibility
const kCell = Color(0xFF0F1A2F); // Slightly brightened from 0xFF0C1424
const kWall = Color(0xFF243049);

/// Board renderer and input. Rewritten for the LEG model: the previous version
/// keyed wires by colour, so it could not draw splitters at all, and had no
/// gates, triggers or tools.
class RewireGame extends FlameGame with DragCallbacks, TapCallbacks {
  RewireGame({
    required this.state,
    required this.onChanged,
    required this.onSolved,
    required this.onMessage,
  });

  BoardState state;
  Level get level => state.level;

  final void Function() onChanged;
  final void Function() onSolved;
  final void Function(String) onMessage;

  /// Called when a tool actually ACTS, so the charge is deducted then - not
  /// when it is armed, and not when a push is cancelled.
  void Function(Helper)? onToolUsed;

  double cell = 40;
  double padX = 0, padY = 0;
  double _t = 0;

  /// When a wire entered each cell, for the tilt-and-swell pop. Ported from
  /// the web prototype - it is a big part of why drawing feels good.
  final Map<Coord, double> _pop = {};
  int _lastCovered = 0;

  /// 0..1 while the win flourish plays.
  double winPulse = 0;

  /// Set when a block is chosen and we are waiting for a direction.
  Coord? pushPick;
  List<(int, int)> pushOptions = const [];

  /// The armed tool, if any.
  Helper? armed;

  /// Called by the UI when the level changes.
  void swap(BoardState s) {
    state = s;
    pushPick = null;
    pushOptions = const [];
    armed = null;
    _layout();
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _layout();
  }

  void _layout() {
    final s = size;
    if (s.x <= 0 || s.y <= 0) return;
    cell = math.min(s.x / level.w, s.y / level.h);
    padX = (s.x - cell * level.w) / 2;
    padY = (s.y - cell * level.h) / 2;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;

    // note newly covered cells so they can pop
    final covered = state.coverage().$1;
    if (covered > _lastCovered) {
      for (final path in state.paths.values) {
        for (final c in path) {
          _pop.putIfAbsent(c, () => _t);
        }
      }
      for (final c in state.drawing) {
        _pop.putIfAbsent(c, () => _t);
      }
    }
    _lastCovered = covered;
    _pop.removeWhere((_, t0) => _t - t0 > 0.30);
  }

  Coord? _cellAt(Vector2 v) {
    final c = ((v.x - padX) / cell).floor();
    final r = ((v.y - padY) / cell).floor();
    if (!level.inBounds(r, c)) return null;
    return Coord(r, c);
  }

  Rect _rect(int r, int c) => Rect.fromLTWH(
      padX + c * cell + 2, padY + r * cell + 2, cell - 4, cell - 4);

  Offset _centre(int r, int c) =>
      Offset(padX + c * cell + cell / 2, padY + r * cell + cell / 2);

  // ------------------------------------------------------------- input ----

  @override
  void onTapUp(TapUpEvent event) {
    final p = _cellAt(event.localPosition);
    if (p == null) return;

    // waiting for a push direction
    if (pushPick != null) {
      final from = pushPick!;
      final span = state.pushSpan;
      for (final d in pushOptions) {
        final t = Coord(from.r + span * d.$1, from.c + span * d.$2);
        if (t == p) {
          state.pushBlock(from, d);
          onToolUsed?.call(Helper.fitter);
          pushPick = null;
          pushOptions = const [];
          armed = null;
          onMessage(state.level.required != null
              ? 'Block moved — the board can be solved now'
              : 'Block moved — more routes open now');
          onChanged();
          return;
        }
      }
      pushPick = null;
      pushOptions = const [];
      armed = null;
      onMessage('Push cancelled');
      onChanged();
      return;
    }

    if (armed != null) {
      final h = armed!;
      final res = HelperEngine.apply(h, state, p);
      switch (res.outcome) {
        case HelperOutcome.pending:
          pushPick = p;
          pushOptions = state.pushDirs(p);
          onMessage(res.message);
        case HelperOutcome.done:
          onToolUsed?.call(h);
          armed = null;
          onMessage(res.message);
        case HelperOutcome.wrongTarget:
        case HelperOutcome.noRoom:
          // Clear armed state on error so user can try a different cell
          armed = null;
          onMessage(res.message);
      }
      onChanged();
      return;
    }

    if (state.kindOf(p) == CellKind.sink) {
      onMessage('Start from the ▶ source, not the bulb');
    }
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (armed != null || pushPick != null) return;
    final p = _cellAt(event.localPosition);
    if (p == null) return;
    state.beginDrag(p);
    onChanged();
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (armed != null || pushPick != null) return;
    final p = _cellAt(event.localEndPosition);
    if (p == null) return;
    if (state.extendTo(p)) {
      onChanged();
    } else {
      final key = state.drawingKey;
      if (key != null && state.kindOf(p) == CellKind.inverter) {
        final owner = level.inverterOwnerColour(p);
        if (owner != null && owner != key.colour) {
          onMessage(
              'This diamond requires the ${kWireNames[owner % kWireNames.length]} cable');
        }
      }
    }
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (armed != null || pushPick != null) return;
    state.endDrag();
    onChanged();
    if (state.checkWin().won) {
      Sfx.instance.win();
      onSolved();
    } else {
      final r = state.checkWin();
      if (state.strokes > 0 && r.message.isNotEmpty) onMessage(r.message);
    }
  }

  // ------------------------------------------------------------ render ----

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    _drawGrid(canvas);
    _drawGridLight(canvas);
    _drawWires(canvas);
    _drawNodes(canvas);
    _drawPushArrows(canvas);
  }

  /// Light running along the grid, one beam horizontal and one vertical on
  /// different periods. Cheap, and it stops the board feeling static.
  void _drawGridLight(Canvas canvas) {
    const period = 4.2;
    final spanX = level.w * cell, spanY = level.h * cell;
    final gx = padX + (_t % period) / period * spanX;
    final gy = padY + ((_t + 1.8) % period) / period * spanY;

    canvas.saveLayer(null, Paint()..blendMode = BlendMode.plus);
    canvas.drawRect(
      Rect.fromLTWH(gx - 34, padY, 68, spanY),
      Paint()
        ..shader = const LinearGradient(colors: [
          Color(0x0000E5FF),
          Color(0x2900E5FF),
          Color(0x0000E5FF),
        ]).createShader(Rect.fromLTWH(gx - 34, padY, 68, spanY)),
    );
    canvas.drawRect(
      Rect.fromLTWH(padX, gy - 34, spanX, 68),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x00B07CFF),
            Color(0x1FB07CFF),
            Color(0x00B07CFF),
          ],
        ).createShader(Rect.fromLTWH(padX, gy - 34, spanX, 68)),
    );
    canvas.restore();
  }

  void _drawGrid(Canvas canvas) {
    final fill = Paint()..color = kCell;
    final stroke = Paint()
      ..color = kLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8; // Increased from 1.2 for better visibility

    for (var r = 0; r < level.h; r++) {
      for (var c = 0; c < level.w; c++) {
        final rect =
            RRect.fromRectAndRadius(_rect(r, c), const Radius.circular(6));
        final k = state.kindAt(r, c);
        if (k == CellKind.block) {
          canvas.drawRRect(rect, Paint()..color = kWall);
          canvas.drawRRect(
              rect,
              Paint()
                ..color = const Color(0xFF3A4A6E)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5);
          // hatching = you cannot route here
          canvas.save();
          canvas.clipRRect(rect);
          final hp = Paint()
            ..color = const Color(0xFF4A5A80)
            ..strokeWidth = 1.6;
          for (var d = -cell; d < cell * 2; d += 7) {
            canvas.drawLine(
              Offset(padX + c * cell + d, padY + r * cell),
              Offset(padX + c * cell + d - cell, padY + (r + 1) * cell),
              hp,
            );
          }
          canvas.restore();
          continue;
        }
        // idle shimmer: a slow diagonal wave crossing the board, so an
        // untouched grid still looks alive
        final wave = math.sin(_t - (r + c) * 0.45);
        final shim = 0.018 + 0.020 * math.max(0.0, wave);

        // pop: a cell the wire just entered swells and tilts briefly
        final t0 = _pop[Coord(r, c)];
        var grow = 0.0, tilt = 0.0;
        if (t0 != null) {
          final age = (_t - t0) / 0.30;
          if (age < 1) {
            final e = 1 - age;
            grow = e * e * 3.2;
            tilt = math.sin(age * math.pi) * 0.055;
          }
        }

        canvas.save();
        if (tilt != 0) {
          final o = _centre(r, c);
          canvas.translate(o.dx, o.dy);
          canvas.rotate(tilt);
          canvas.translate(-o.dx, -o.dy);
        }
        final popped = RRect.fromRectAndRadius(
            Rect.fromLTWH(
                padX + c * cell + 2 - grow,
                padY + r * cell + 2 - grow,
                cell - 4 + grow * 2,
                cell - 4 + grow * 2),
            const Radius.circular(6));
        canvas.drawRRect(popped, fill);
        canvas.drawRRect(popped, stroke);
        canvas.drawRRect(
            popped, Paint()..color = Color.fromRGBO(255, 255, 255, shim));
        canvas.restore();

        // a cell a trigger just rewrote gets a gold frame
        if (state.recentlyChanged.contains(Coord(r, c))) {
          final burst = 0.5 + 0.5 * math.sin(_t * 8.0);
          canvas.drawCircle(
              _centre(r, c),
              cell * (0.42 + burst * 0.18),
              Paint()
                ..color = const Color(0xFFFFB020).withValues(alpha: 0.12 + burst * 0.10)
                ..style = PaintingStyle.fill);
          canvas.drawRRect(
              rect,
              Paint()
                ..color = const Color(0xFFFFB020)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.4);
        }
      }
    }
  }

  void _drawWires(Canvas canvas) {
    void stroke(List<Coord> path, Color col) {
      if (path.length < 2) return;
      final p = Path()
        ..moveTo(
            _centre(path[0].r, path[0].c).dx, _centre(path[0].r, path[0].c).dy);
      for (final q in path.skip(1)) {
        final o = _centre(q.r, q.c);
        p.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
          p,
          Paint()
            ..color = col.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.46
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      canvas.drawPath(
          p,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.24
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
    }

    state.paths.forEach((key, path) {
      stroke(path, kWireColours[key.colour % kWireColours.length]);
    });
    final dk = state.drawingKey;
    if (dk != null) {
      stroke(state.drawing, kWireColours[dk.colour % kWireColours.length]);
    }
  }

  void _drawNodes(Canvas canvas) {
    for (var r = 0; r < level.h; r++) {
      for (var c = 0; c < level.w; c++) {
        final k = state.kindAt(r, c);
        final o = _centre(r, c);
        switch (k) {
          case CellKind.source:
            final colorIdx = level.colour[r][c];
            if (colorIdx >= 0) {
              final col = kWireColours[colorIdx % kWireColours.length];
              canvas.drawCircle(o, cell * 0.3, Paint()..color = col);
              _triangle(canvas, o, cell * 0.13, const Color(0xFF06121F));
            }
          case CellKind.sink:
            final colorIdx = level.colour[r][c];
            if (colorIdx >= 0) {
              final col = kWireColours[colorIdx % kWireColours.length];
              final want = level.sinkPolarityAt[Coord(r, c)] ?? 1;
              final lit = _sinkLit(r, c);
              
              // Draw glow halo when lit
              if (lit) {
                canvas.drawCircle(
                    o,
                    cell * 0.75,
                    Paint()
                      ..color = col.withValues(alpha: 0.15)
                      ..style = PaintingStyle.fill);
              }
              
              // Draw the bulb itself
              canvas.drawCircle(
                  o,
                  cell * 0.3,
                  Paint()
                    ..color = lit ? col : col.withValues(alpha: 0.28)
                    ..style = lit ? PaintingStyle.fill : PaintingStyle.stroke
                    ..strokeWidth = 2.4);
              
              // Draw rays when lit (unmistakable "it's ON")
              if (lit) {
                _drawBulbRays(canvas, o, col, cell);
              }
              
              _sign(canvas, o, want, lit ? const Color(0xFF06121F) : col);
            }
          case CellKind.inverter:
            // Diamonds are color-locked to the cable that owns them.
            final owner = level.inverterOwnerColour(Coord(r, c));
            final diamondColor = owner == null
                ? const Color(0xFFB9C6E0)
                : kWireColours[owner % kWireColours.length];
            // Diamond shape for the switch
            _diamond(canvas, o, cell * 0.25, diamondColor);
            canvas.drawCircle(
                o,
                cell * 0.07,
                Paint()..color = diamondColor.withValues(alpha: 0.35));
            // Add a cross/plus marker to indicate "flip"
            final marker = Paint()
              ..color = diamondColor
              ..strokeWidth = 2.2
              ..strokeCap = StrokeCap.round;
            final m = cell * 0.13;
            // Horizontal line (minus)
            canvas.drawLine(Offset(o.dx - m, o.dy), Offset(o.dx + m, o.dy), marker);
            // Vertical line (plus) - together they make a cross
            canvas.drawLine(Offset(o.dx, o.dy - m), Offset(o.dx, o.dy + m), marker);
            // Add a subtle "flip" indicator: curved arrows
            final arrowPaint = Paint()
              ..color = diamondColor.withValues(alpha: 0.4)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..strokeCap = StrokeCap.round;
            // Simple curved shape suggesting a flip
            final flipPath = Path()
              ..moveTo(o.dx - cell * 0.22, o.dy - cell * 0.08)
              ..quadraticBezierTo(o.dx, o.dy - cell * 0.22, o.dx + cell * 0.22, o.dy - cell * 0.08);
            canvas.drawPath(flipPath, arrowPaint);
          case CellKind.gatePos:
          case CellKind.gateNeg:
            final pos = k == CellKind.gatePos;
            final gateColor = pos ? const Color(0xFF7CFF6B) : const Color(0xFFFF4D9D);
            // Draw a rounded square background
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromCenter(
                        center: o, width: cell * 0.6, height: cell * 0.6),
                    const Radius.circular(5)),
                Paint()
                  ..color = gateColor.withValues(alpha: 0.2)
                  ..style = PaintingStyle.fill);
            // Draw the border
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromCenter(
                        center: o, width: cell * 0.6, height: cell * 0.6),
                    const Radius.circular(5)),
                Paint()
                  ..color = gateColor
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.6);
            // Draw the sign prominently
            _sign(canvas, o, pos ? 1 : -1, gateColor);
          case CellKind.splitter:
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromCenter(
                        center: o, width: cell * 0.52, height: cell * 0.44),
                    const Radius.circular(4)),
                Paint()
                  ..color = const Color(0xFFB9C6E0)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.2);
          case CellKind.trigger:
            canvas.drawCircle(
                o,
                cell * 0.2,
                Paint()
                  ..color = const Color(0xFFFFD166)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.6);
          default:
            break;
        }
      }
    }
  }

  bool _sinkLit(int r, int c) {
    final col = level.colour[r][c];
    if (col < 0) return false;
    final legs = level.legsOf(col);
    for (var i = 0; i < legs.length; i++) {
      if (legs[i].goal != Coord(r, c)) continue;
      if (!state.legComplete(col, i)) return false;
      final want = level.sinkPolarityAt[Coord(r, c)];
      // A bulb lights ONLY on the correct polarity. There is no red "wrong"
      // state - nodes never grade the answer.
      return want == null || state.legEndPolarity(col, i) == want;
    }
    return false;
  }

  void _triangle(Canvas canvas, Offset o, double s, Color col) {
    final p = Path()
      ..moveTo(o.dx + s, o.dy)
      ..lineTo(o.dx - s * 0.8, o.dy - s)
      ..lineTo(o.dx - s * 0.8, o.dy + s)
      ..close();
    canvas.drawPath(p, Paint()..color = col);
  }

  void _diamond(Canvas canvas, Offset o, double s, Color col) {
    final p = Path()
      ..moveTo(o.dx, o.dy - s)
      ..lineTo(o.dx + s, o.dy)
      ..lineTo(o.dx, o.dy + s)
      ..lineTo(o.dx - s, o.dy)
      ..close();
    canvas.drawPath(
        p,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0);
  }

  void _sign(Canvas canvas, Offset o, int pol, Color col) {
    final p = Paint()
      ..color = col
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final s = cell * 0.11;
    canvas.drawLine(Offset(o.dx - s, o.dy), Offset(o.dx + s, o.dy), p);
    if (pol > 0) {
      canvas.drawLine(Offset(o.dx, o.dy - s), Offset(o.dx, o.dy + s), p);
    }
  }

  /// Draw radiating rays around a lit bulb for visual feedback.
  void _drawBulbRays(Canvas canvas, Offset o, Color col, double cellSize) {
    final rayPaint = Paint()
      ..color = col.withValues(alpha: 0.85)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    
    const rayCount = 8;
    const innerRadius = 0.4;
    const outerRadius = 0.65;
    
    for (var i = 0; i < rayCount; i++) {
      final angle = (i / rayCount) * math.pi * 2 + math.pi / rayCount;
      final cos = math.cos(angle);
      final sin = math.sin(angle);
      
      final start = Offset(
        o.dx + cos * cellSize * innerRadius,
        o.dy + sin * cellSize * innerRadius,
      );
      final end = Offset(
        o.dx + cos * cellSize * outerRadius,
        o.dy + sin * cellSize * outerRadius,
      );
      
      canvas.drawLine(start, end, rayPaint);
    }
  }

  /// Direction arrows for a chosen block. Only legal directions are drawn, so
  /// an illegal push cannot even be attempted.
  void _drawPushArrows(Canvas canvas) {
    final from = pushPick;
    if (from == null) return;
    final span = state.pushSpan;
    final pulse = 0.55 + 0.45 * math.sin(_t * 4.5);

    canvas.drawRRect(
        RRect.fromRectAndRadius(
            _rect(from.r, from.c), const Radius.circular(6)),
        Paint()
          ..color = const Color(0xFFFFB020)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);

    for (final d in pushOptions) {
      final tr = from.r + span * d.$1, tc = from.c + span * d.$2;
      final o = _centre(tr, tc);
      canvas.drawRRect(
          RRect.fromRectAndRadius(_rect(tr, tc), const Radius.circular(6)),
          Paint()
            ..color = const Color(0xFFFFB020).withValues(alpha: 0.22 * pulse));
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(math.atan2(d.$1.toDouble(), d.$2.toDouble()));
      final a = cell * 0.26;
      final p = Path()
        ..moveTo(a, 0)
        ..lineTo(-a * 0.55, a * 0.62)
        ..lineTo(-a * 0.55, -a * 0.62)
        ..close();
      canvas.drawPath(
          p, Paint()..color = const Color(0xFFFFB020).withValues(alpha: pulse));
      canvas.restore();
    }
  }
}
