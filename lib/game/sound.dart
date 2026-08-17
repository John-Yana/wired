import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// SYNTHESISED SOUND — no audio files.
///
/// The web prototype generates every sound with the Web Audio API. Doing the
/// same here keeps the download weight at zero, works offline, and lets pitch
/// react to what the player is doing rather than being a fixed clip.
///
/// Design carried over from the web build:
///   * each wire has its own note from a PENTATONIC scale, so no two wires
///     can clash no matter what order they are played
///   * the pip pitch CLIMBS as a wire gets longer, so a long drag feels like
///     a rising phrase instead of a stuck note
///   * crossing a switch BENDS the pitch, so you can hear +/- without looking
///   * lighting a bulb is a bell chord; finishing is an arpeggio
///
/// PCM is generated here and handed to the platform. On a device with no
/// audio route this fails silently rather than taking the game down.
class Sfx {
  Sfx._();
  static final Sfx instance = Sfx._();

  static const _rate = 22050;
  bool enabled = true;

  /// C D E G A C' — a pentatonic scale has no dissonant pair, which is why
  /// wires can sound together in any combination.
  static const penta = <double>[261.63, 293.66, 329.63, 392.00, 440.00, 523.25];

  /// One pip as a wire extends. [step] is how far along the wire we are.
  void pip(int colour, int step) {
    final base = penta[colour % penta.length];
    // climb by up to an octave over ~24 cells, then hold
    final climb = math.min(step / 24.0, 1.0);
    _tone(base * (1 + climb), 0.055, 0.16, wave: _Wave.triangle);
  }

  /// Crossing a switch: bend up for +, down for −.
  void flip(int colour, int polarity) {
    final base = penta[colour % penta.length];
    _tone(base, 0.13, 0.18,
        wave: _Wave.square, bend: polarity > 0 ? 0.35 : -0.30);
  }

  /// A bulb lighting: a bell chord.
  void light(int colour) {
    final base = penta[colour % penta.length];
    _tone(base * 2, 0.30, 0.16, wave: _Wave.sine, decay: 5.0);
    _tone(base * 3, 0.26, 0.09, wave: _Wave.sine, decay: 6.0);
  }

  /// Level solved: a rising arpeggio.
  void win() {
    for (var i = 0; i < 4; i++) {
      Future<void>.delayed(Duration(milliseconds: 70 * i), () {
        _tone(penta[i % penta.length] * 2, 0.22, 0.14, wave: _Wave.sine);
      });
    }
  }

  /// A wall destroyed: low body plus a filtered noise burst.
  void boom() {
    _tone(150, 0.42, 0.16, wave: _Wave.sine, bend: -0.25);
    _tone(78, 0.55, 0.13, wave: _Wave.triangle, bend: -0.4);
    _noise(0.35, 0.16);
  }

  /// A block shoved: grinding stone, not an explosion.
  void thud() {
    _tone(96, 0.30, 0.15, wave: _Wave.sine, bend: -0.25);
    _tone(58, 0.42, 0.12, wave: _Wave.triangle, bend: -0.2);
    _noise(0.30, 0.10);
  }

  /// A refused move.
  void blocked() {
    _tone(140, 0.10, 0.12, wave: _Wave.square, bend: -0.4);
  }

  // ---------------------------------------------------------------- synth --

  void _tone(double freq, double secs, double gain,
      {_Wave wave = _Wave.sine, double bend = 0, double decay = 4.0}) {
    if (!enabled) return;
    final n = (secs * _rate).round();
    final data = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = i / _rate;
      final k = i / n;
      final f = freq * (1 + bend * k);
      final phase = 2 * math.pi * f * t;
      final v = switch (wave) {
        _Wave.sine => math.sin(phase),
        _Wave.triangle => 2 / math.pi * math.asin(math.sin(phase)),
        _Wave.square => math.sin(phase) >= 0 ? 1.0 : -1.0,
      };
      data[i] = v * gain * math.exp(-decay * k);
    }
    _play(data);
  }

  void _noise(double secs, double gain) {
    if (!enabled) return;
    final n = (secs * _rate).round();
    final data = Float64List(n);
    final rng = math.Random();
    var last = 0.0;
    for (var i = 0; i < n; i++) {
      final k = i / n;
      final white = rng.nextDouble() * 2 - 1;
      // one-pole lowpass: turns hiss into rubble
      last = last * 0.72 + white * 0.28;
      data[i] = last * gain * math.pow(1 - k, 2.0);
    }
    _play(data);
  }

  /// Hand the buffer to the platform. Deliberately best-effort: a device with
  /// no audio route must never crash the game.
  void _play(Float64List samples) {
    try {
      final pcm = Int16List(samples.length);
      for (var i = 0; i < samples.length; i++) {
        final v = (samples[i] * 32767).clamp(-32768.0, 32767.0);
        pcm[i] = v.round();
      }
      _sink?.call(pcm, _rate);
    } catch (e) {
      debugPrint('sfx failed (ignored): $e');
    }
  }

  /// Injected by the platform layer. Left null in tests and on any device
  /// where audio is unavailable, which makes every call a no-op.
  static void Function(Int16List pcm, int sampleRate)? _sink;
  static set sink(void Function(Int16List, int)? f) => _sink = f;

  /// Silence everything (settings toggle).
  void setEnabled(bool v) {
    enabled = v;
    if (!v) SystemSound.play(SystemSoundType.click);
  }
}

enum _Wave { sine, triangle, square }
