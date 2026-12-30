/// Sound effects. The names are the asset file names.
enum Sfx {
  deal(voices: 4, volume: 0.55),
  flip(voices: 3, volume: 0.7),
  check(volume: 0.8),
  bet(voices: 2, volume: 0.8),
  collect(volume: 0.7),
  fold(volume: 0.6),
  turn(volume: 0.7),
  tick(voices: 2, volume: 0.5),
  win(volume: 0.8),
  lose(volume: 0.7),
  tap(voices: 2, volume: 0.35),
  allin(volume: 0.9),
  join(volume: 0.6),
  leave(volume: 0.6),
  emote(volume: 0.6),
  heart(voices: 2, volume: 0.9),
  share(volume: 0.7),
  betray(volume: 0.8);

  const Sfx({this.voices = 1, this.volume = 1});

  /// How many copies may sound at the same time.
  final int voices;
  final double volume;

  String get asset => 'audio/$name.mp3';
}

/// Something that can play every [Sfx].
abstract interface class EffectPlayer {
  Future<void> load();

  /// Browsers stay silent until the first touch or key press. Call on each.
  void unlock();

  void play(Sfx sfx);

  Future<void> dispose();
}

const musicAsset = 'audio/lounge.mp3';
const musicVolume = 0.35;

/// Something that can loop the background music.
abstract interface class MusicPlayer {
  /// Starts, or goes on after [pause].
  Future<void> play();
  Future<void> pause();
  Future<void> dispose();
}
