import 'package:audioplayers/audioplayers.dart';

import 'sfx.dart';

/// Music on phones and in browsers.
class PluginMusic implements MusicPlayer {
  AudioPlayer? _player;

  @override
  Future<void> play() async {
    if (_player case final player?) {
      if (player.state != PlayerState.playing) await player.resume();
      return;
    }
    final player = _player = AudioPlayer(playerId: 'music');
    try {
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource(musicAsset), volume: musicVolume);
    } on Object {
      _player = null;
      await player.dispose();
      rethrow;
    }
  }

  @override
  Future<void> pause() async => await _player?.pause();

  @override
  Future<void> dispose() async => await _player?.dispose();
}

/// Lets the game sound together with whatever else is playing.
Future<void> mixWithOthers() => AudioPlayer.global.setAudioContext(
  AudioContextConfig(
    focus: AudioContextConfigFocus.mixWithOthers,
    respectSilence: true,
  ).build(),
);
