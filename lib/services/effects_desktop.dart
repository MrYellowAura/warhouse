import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'native_library.dart';
import 'quietly.dart';
import 'sfx.dart';

/// Effects and music on Linux and Windows.
class DesktopEffects implements EffectPlayer {
  final Map<Sfx, int> _sounds = {};
  Timer? _rest;
  bool _ready = false;

  static Future<Uint8List> _file(String asset) async =>
      Uint8List.sublistView(await rootBundle.load('assets/$asset'));

  @override
  Future<void> load() => quietly(() async {
    if (NativeLibrary.instance == null) return;
    final files = <(int, double, Uint8List)>[
      for (final s in Sfx.values) (s.voices, s.volume, await _file(s.asset)),
    ];
    // Opening the sound card and decoding would hold up the first pictures.
    final ids = await Isolate.run(() {
      final native = NativeLibrary.instance!;
      if (native.audioOpen() != 0) return const <int>[];
      return [
        for (final (voices, volume, file) in files)
          native.audioLoad(file, voices: voices, volume: volume),
      ];
    });
    for (final (i, id) in ids.indexed) {
      if (id >= 0) _sounds[Sfx.values[i]] = id;
    }
    _ready = ids.isNotEmpty;
    _restSoon();
  });

  @override
  void unlock() {}

  @override
  void play(Sfx sfx) {
    final id = _sounds[sfx];
    if (id == null) return;
    NativeLibrary.instance!.audioPlay(id);
    _restSoon();
  }

  /// An open sound card costs a little power all the time.
  void _restSoon() {
    if (!_ready) return;
    _rest?.cancel();
    _rest = Timer(
      const Duration(seconds: 20),
      NativeLibrary.instance!.audioRest,
    );
  }

  @override
  Future<void> dispose() async {
    _rest?.cancel();
    if (_ready) NativeLibrary.instance!.audioClose();
  }
}

class DesktopMusic implements MusicPlayer {
  bool _loaded = false;

  @override
  Future<void> play() async {
    final native = NativeLibrary.instance;
    if (native == null) return;
    if (!_loaded) {
      final file = await DesktopEffects._file(musicAsset);
      _loaded = native.audioLoadMusic(file, volume: musicVolume) == 0;
    }
    if (_loaded) native.audioSetMusic(1);
  }

  @override
  Future<void> pause() async {
    if (_loaded) NativeLibrary.instance!.audioSetMusic(0);
  }

  @override
  Future<void> dispose() => pause();
}
