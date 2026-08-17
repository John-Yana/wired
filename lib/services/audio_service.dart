import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/sound.dart';

/// Connects the synthesiser in [Sfx] to real Android/iOS audio output.
///
/// A small player pool allows the two-note bulb chord and win arpeggio to
/// overlap. The generated samples are wrapped as an in-memory WAV, so there
/// are no sound files to download and the game remains completely offline.
class AudioService {
  static const _enabledKey = 'rewire_sound';

  final List<AudioPlayer> _players;
  int _next = 0;
  bool _disposed = false;

  AudioService()
      : _players = List.generate(
          8,
          (_) {
            try {
              return AudioPlayer()..setReleaseMode(ReleaseMode.stop);
            } catch (e) {
              debugPrint('Failed to create AudioPlayer: $e');
              rethrow;
            }
          },
        );

  bool get enabled => Sfx.instance.enabled;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      Sfx.instance.enabled = prefs.getBool(_enabledKey) ?? true;
      Sfx.sink = _playPcm;
      debugPrint('Audio service initialized successfully');
    } catch (e) {
      debugPrint('Failed to initialize audio service: $e');
      // Set sink to a no-op so the game still works even if audio fails
      Sfx.sink = (_, __) {};
    }
  }

  Future<void> setEnabled(bool value) async {
    try {
      Sfx.instance.setEnabled(value);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, value);
    } catch (e) {
      debugPrint('Failed to set audio enabled: $e');
    }
  }

  void _playPcm(Int16List pcm, int sampleRate) {
    if (_disposed || !Sfx.instance.enabled || pcm.isEmpty) return;
    try {
      final player = _players[_next++ % _players.length];
      unawaited(player.play(BytesSource(_wav(pcm, sampleRate)),
          mode: PlayerMode.lowLatency));
    } catch (e) {
      debugPrint('Failed to play audio: $e');
    }
  }

  Uint8List _wav(Int16List pcm, int sampleRate) {
    const channels = 1;
    const bits = 16;
    final dataBytes = pcm.lengthInBytes;
    final out = ByteData(44 + dataBytes);

    void text(int at, String value) {
      for (var i = 0; i < value.length; i++) {
        out.setUint8(at + i, value.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    out.setUint32(4, 36 + dataBytes, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    out.setUint32(16, 16, Endian.little);
    out.setUint16(20, 1, Endian.little); // PCM
    out.setUint16(22, channels, Endian.little);
    out.setUint32(24, sampleRate, Endian.little);
    out.setUint32(28, sampleRate * channels * bits ~/ 8, Endian.little);
    out.setUint16(32, channels * bits ~/ 8, Endian.little);
    out.setUint16(34, bits, Endian.little);
    text(36, 'data');
    out.setUint32(40, dataBytes, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      out.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return out.buffer.asUint8List();
  }

  Future<void> dispose() async {
    _disposed = true;
    Sfx.sink = null;
    try {
      for (final p in _players) {
        await p.dispose();
      }
    } catch (e) {
      debugPrint('Error disposing audio players: $e');
    }
  }
}
