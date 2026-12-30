import 'package:audioplayers/audioplayers.dart';

import 'native_library.dart';
import 'effects_desktop.dart';
import 'music_plugin.dart';
import 'quietly.dart';
import 'sfx.dart';

EffectPlayer createEffectPlayer() =>
    usesDesktopNative ? DesktopEffects() : _NativeEffects();

MusicPlayer createMusicPlayer() =>
    usesDesktopNative ? DesktopMusic() : PluginMusic();

Future<void> prepareAudio() async {
  if (!usesDesktopNative) await mixWithOthers();
}

class _NativeEffects implements EffectPlayer {
  final Map<Sfx, _Voices> _voices = {};

  @override
  Future<void> load() async {
    for (final sfx in Sfx.values) {
      await quietly(() async => _voices[sfx] = await _Voices.load(sfx));
    }
  }

  @override
  void unlock() {}

  @override
  void play(Sfx sfx) => _voices[sfx]?.play();

  @override
  Future<void> dispose() async {
    for (final voices in _voices.values) {
      await quietly(voices.dispose);
    }
  }
}

/// A few players for one effect, used in turn so that it can overlap itself.
class _Voices {
  _Voices(this._players);

  static Future<_Voices> load(Sfx sfx) async {
    final players = <AudioPlayer>[];
    for (var i = 0; i < sfx.voices; i++) {
      final player = AudioPlayer(playerId: '${sfx.name}-$i');
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(sfx.volume);
      await player.setSource(AssetSource(sfx.asset));
      players.add(player);
    }
    return _Voices(players);
  }

  final List<AudioPlayer> _players;
  int _next = 0;

  void play() {
    final player = _players[_next];
    _next = (_next + 1) % _players.length;
    quietly(() async {
      await player.stop();
      await player.resume();
    });
  }

  Future<void> dispose() async {
    for (final player in _players) {
      await player.dispose();
    }
  }
}
