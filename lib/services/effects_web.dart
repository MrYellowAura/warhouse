import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'music_plugin.dart';
import 'quietly.dart';
import 'sfx.dart';

EffectPlayer createEffectPlayer() => _WebEffects();
MusicPlayer createMusicPlayer() => PluginMusic();
Future<void> prepareAudio() => mixWithOthers();

/// Plays the effects through a single audio context. Browsers allow only a few
/// of those, and media elements would lag behind the cards.
class _WebEffects implements EffectPlayer {
  web.AudioContext? _context;
  final Map<Sfx, Uint8List> _files = {};
  final Map<Sfx, web.AudioBuffer> _sounds = {};
  bool _decoding = false;

  @override
  Future<void> load() async {
    for (final sfx in Sfx.values) {
      await quietly(() async {
        final data = await rootBundle.load('assets/${sfx.asset}');
        // Decoding takes the bytes away from the asset cache, hence the copy.
        _files[sfx] = Uint8List.fromList(Uint8List.sublistView(data));
      });
    }
  }

  @override
  void unlock() => quietly(() async {
    final context = _context ??= web.AudioContext();
    if (context.state != 'running') await context.resume().toDart;
    if (_decoding) return;
    _decoding = true;
    try {
      for (final MapEntry(key: sfx, value: bytes) in _files.entries.toList()) {
        _files.remove(sfx);
        _sounds[sfx] = await context.decodeAudioData(bytes.buffer.toJS).toDart;
      }
    } finally {
      _decoding = false;
    }
  });

  @override
  void play(Sfx sfx) => quietly(() async {
    final context = _context;
    final sound = _sounds[sfx];
    if (context == null || sound == null || context.state != 'running') return;
    final volume = context.createGain()..gain.value = sfx.volume;
    volume.connect(context.destination);
    context.createBufferSource()
      ..buffer = sound
      ..connect(volume)
      ..start();
  });

  @override
  Future<void> dispose() async => await _context?.close().toDart;
}
