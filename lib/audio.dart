import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'save.dart';

enum Cue { tap, escape, block, chain, hint, undo, win, fail }

final sound = GameAudio();

/// Start after the first frame. One preloaded voice per cue bounds native
/// resources, even during rapid taps. The music needs no frame position events.
class GameAudio {
  final _voices = <Cue, AudioPlayer>{};
  AudioPlayer? _music;
  Options? _options;
  bool _active = true, _playing = false;
  int _session = 0;
  final _context = AudioContext(
    android: const AudioContextAndroid(
      audioFocus: AndroidAudioFocus.none,
      usageType: AndroidUsageType.game,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  Future<void> prepare(Options options) async {
    _options = options;
    final id = ++_session;
    await _try(() => AudioPlayer.global.setAudioContext(_context));
    for (final cue in Cue.values) {
      if (id != _session) return;
      await _try(() async {
        final voice = await _load(cue.name, false);
        if (id == _session) {
          _voices[cue] = voice;
        } else {
          await voice.dispose();
        }
      });
    }
    await _try(() async {
      final player = await _load('valley', true);
      if (id != _session) {
        await player.dispose();
        return;
      }
      _music = player;
      sync();
    });
  }

  Future<AudioPlayer> _load(String asset, bool loop) async {
    final player = AudioPlayer()..positionUpdater = null;
    try {
      if (Platform.isAndroid && !loop) {
        await player.setPlayerMode(PlayerMode.lowLatency);
      }
      await player.setAudioContext(_context);
      await player.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);
      await player.setVolume(
        loop
            ? .26
            : asset == 'tap'
            ? .48
            : .78,
      );
      await player.setSource(AssetSource('audio/$asset.wav'));
      return player;
    } on Object {
      await player.dispose();
      rethrow;
    }
  }

  void sync({bool? active}) {
    _active = active ?? _active;
    final music = _music;
    final want = _active && (_options?.music ?? false);
    if (music != null && want != _playing) {
      _playing = want;
      unawaited(_try(want ? music.resume : music.pause));
    }
    if (!_active || !(_options?.sound ?? false)) {
      for (final voice in _voices.values) {
        if (voice.state == PlayerState.playing) unawaited(_try(voice.stop));
      }
    }
  }

  void play(Cue cue) {
    final options = _options;
    if (!_active || options == null) return;
    if (options.haptics) {
      unawaited(
        _try(switch (cue) {
          Cue.tap || Cue.hint || Cue.undo => HapticFeedback.selectionClick,
          Cue.escape => HapticFeedback.lightImpact,
          Cue.block => HapticFeedback.heavyImpact,
          Cue.chain => HapticFeedback.mediumImpact,
          Cue.win => HapticFeedback.successNotification,
          Cue.fail => HapticFeedback.warningNotification,
        }),
      );
    }
    final voice = _voices[cue];
    if (!options.sound || voice == null) return;
    unawaited(
      _try(() async {
        if (voice.state == PlayerState.playing) await voice.stop();
        if (_active && options.sound && _voices[cue] == voice) {
          await voice.resume();
        }
      }),
    );
  }

  void dispose() {
    _session++;
    _options = null;
    for (final player in [..._voices.values, ?_music]) {
      unawaited(_try(player.dispose));
    }
    _music = null;
    _voices.clear();
    _playing = false;
  }

  static Future<void> _try(Future<void> Function() operation) async {
    try {
      await operation();
    } on Object catch (error) {
      // Audio and haptics can be unavailable. Keep the board playable.
      if (kDebugMode) debugPrint('Device feedback unavailable: $error');
    }
  }
}
