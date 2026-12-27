import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';

import 'effects_native.dart' if (dart.library.js_interop) 'effects_web.dart';
import 'quietly.dart';
import 'settings.dart';
import 'sfx.dart';

export 'sfx.dart' show Sfx;

/// Plays effects and the background music, following [Settings].
class AudioService with WidgetsBindingObserver {
  AudioService(this._settings);

  final Settings _settings;
  final EffectPlayer _effects = createEffectPlayer();
  AudioPlayer? _music;
  bool _started = false;
  bool _inForeground = true;

  /// Loads the effects. Call once, no need to wait for it.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _settings.addListener(_syncMusic);
    await quietly(
      () => AudioPlayer.global.setAudioContext(
        AudioContextConfig(
          focus: AudioContextConfigFocus.mixWithOthers,
          respectSilence: true,
        ).build(),
      ),
    );
    await _effects.load();
    _syncMusic();
  }

  void play(Sfx sfx) {
    if (!_settings.sound || !_inForeground) return;
    _effects.play(sfx);
  }

  /// Browsers only allow sound after the first touch or key press, so the app
  /// calls this on every one.
  void userInteracted() {
    _effects.unlock();
    if (_music == null) _syncMusic();
  }

  Future<void> _syncMusic() async {
    final wanted = _settings.music && _inForeground;
    if (!wanted) {
      await quietly(() async => _music?.pause());
      return;
    }
    await quietly(() async {
      if (_music case final music?) {
        if (music.state != PlayerState.playing) await music.resume();
        return;
      }
      final music = _music = AudioPlayer(playerId: 'music');
      try {
        await music.setReleaseMode(ReleaseMode.loop);
        await music.play(AssetSource('audio/lounge.mp3'), volume: 0.35);
      } on Object {
        _music = null;
        await music.dispose();
        rethrow;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (foreground == _inForeground) return;
    _inForeground = foreground;
    _syncMusic();
  }

  Future<void> dispose() async {
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
      _settings.removeListener(_syncMusic);
    }
    await quietly(() async => _music?.dispose());
    await quietly(_effects.dispose);
  }
}
