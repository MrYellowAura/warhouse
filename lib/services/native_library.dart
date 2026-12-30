import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// Whether this is a desktop version, which brings its own small library for
/// sound and connections instead of plugins.
bool get usesDesktopNative =>
    defaultTargetPlatform == TargetPlatform.linux ||
    defaultTargetPlatform == TargetPlatform.windows;

/// Whether the same library connects players. Android gets only that part of
/// it: it is a tenth of the size of what the plugin for phones brings along.
bool get usesNativeRtc =>
    usesDesktopNative || defaultTargetPlatform == TargetPlatform.android;

typedef _Listener = Void Function(Int32, Int32, Pointer<Utf8>, Pointer<Utf8>);

/// The functions of `native/warhouse_native.h`, where they are explained.
class NativeLibrary {
  NativeLibrary._(this._lib);

  final DynamicLibrary _lib;

  /// Null when the library is missing. The game works without it, but cannot
  /// be played over the internet, and is silent on desktops.
  static final NativeLibrary? instance = _open();

  /// Where tests find the library. The app has it next to itself.
  @visibleForTesting
  static String? testPath;

  static NativeLibrary? _open() {
    final name = Platform.isWindows
        ? 'warhouse_native.dll'
        : 'libwarhouse_native.so';
    if (Platform.isAndroid) return _load(name);
    final home = File(Platform.resolvedExecutable).parent.path;
    return _load(
      testPath ?? (Platform.isWindows ? '$home\\$name' : '$home/lib/$name'),
    );
  }

  static NativeLibrary? _load(String path) {
    try {
      return NativeLibrary._(DynamicLibrary.open(path));
    } on ArgumentError catch (e) {
      debugPrint('Native library: $e');
      return null;
    }
  }

  // Sound -------------------------------------------------------------------

  late final int Function() audioOpen = _lib
      .lookupFunction<Int32 Function(), int Function()>('wh_audio_open');
  late final int Function(Pointer<Uint8>, int, int, double) _audioLoad = _lib
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Int32, Int32, Float),
        int Function(Pointer<Uint8>, int, int, double)
      >('wh_audio_load');
  late final void Function(int) audioPlay = _lib
      .lookupFunction<Void Function(Int32), void Function(int)>(
        'wh_audio_play',
      );
  late final int Function(Pointer<Uint8>, int, double) _audioLoadMusic = _lib
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Int32, Float),
        int Function(Pointer<Uint8>, int, double)
      >('wh_audio_load_music');
  late final void Function(int) audioSetMusic = _lib
      .lookupFunction<Void Function(Int32), void Function(int)>(
        'wh_audio_set_music',
      );
  late final void Function() audioRest = _lib
      .lookupFunction<Void Function(), void Function()>('wh_audio_rest');
  late final void Function() audioClose = _lib
      .lookupFunction<Void Function(), void Function()>('wh_audio_close');

  int audioLoad(
    Uint8List file, {
    required int voices,
    required double volume,
  }) => _withBytes(file, (p) => _audioLoad(p, file.length, voices, volume));

  int audioLoadMusic(Uint8List file, {required double volume}) =>
      _withBytes(file, (p) => _audioLoadMusic(p, file.length, volume));

  static int _withBytes(Uint8List bytes, int Function(Pointer<Uint8>) use) {
    final copy = malloc<Uint8>(bytes.length);
    try {
      copy.asTypedList(bytes.length).setAll(0, bytes);
      return use(copy);
    } finally {
      malloc.free(copy);
    }
  }

  // Connections -------------------------------------------------------------

  late final void Function(Pointer<NativeFunction<_Listener>>) _listen = _lib
      .lookupFunction<
        Void Function(Pointer<NativeFunction<_Listener>>),
        void Function(Pointer<NativeFunction<_Listener>>)
      >('wh_rtc_listen');
  late final void Function(Pointer<Utf8>) _free = _lib
      .lookupFunction<
        Void Function(Pointer<Utf8>),
        void Function(Pointer<Utf8>)
      >('wh_free');
  late final int Function(Pointer<Utf8>) _create = _lib
      .lookupFunction<
        Int32 Function(Pointer<Utf8>),
        int Function(Pointer<Utf8>)
      >('wh_rtc_create');
  late final int Function(int, Pointer<Utf8>) _offer = _lib
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>),
        int Function(int, Pointer<Utf8>)
      >('wh_rtc_offer');
  late final int Function(int, Pointer<Utf8>, Pointer<Utf8>) _accept = _lib
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>, Pointer<Utf8>),
        int Function(int, Pointer<Utf8>, Pointer<Utf8>)
      >('wh_rtc_accept');
  late final int Function(int, Pointer<Utf8>, Pointer<Utf8>) _addCandidate =
      _lib.lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>, Pointer<Utf8>),
        int Function(int, Pointer<Utf8>, Pointer<Utf8>)
      >('wh_rtc_add_candidate');
  late final int Function(int, Pointer<Utf8>) _send = _lib
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>),
        int Function(int, Pointer<Utf8>)
      >('wh_rtc_send');
  late final void Function(int) rtcClose = _lib
      .lookupFunction<Void Function(Int32), void Function(int)>('wh_rtc_close');

  NativeCallable<_Listener>? _callable;

  /// Reports everything that happens to any connection, on this isolate.
  void rtcListen(
    void Function(int connection, int event, String a, String b) listener,
  ) {
    String take(Pointer<Utf8> p) {
      if (p == nullptr) return '';
      // Another device wrote it, so it may be anything.
      final bytes = p.cast<Uint8>().asTypedList(p.length);
      final text = utf8.decode(bytes, allowMalformed: true);
      _free(p);
      return text;
    }

    // Never closed: a connection may still report its end at any time.
    final callable = _callable ??= NativeCallable<_Listener>.listener(
      (int connection, int event, Pointer<Utf8> a, Pointer<Utf8> b) =>
          listener(connection, event, take(a), take(b)),
    )..keepIsolateAlive = false;
    _listen(callable.nativeFunction);
  }

  int rtcCreate(List<String> servers) =>
      using((a) => _create(servers.join('\n').toNativeUtf8(allocator: a)));
  int rtcOffer(int connection, String label) =>
      using((a) => _offer(connection, label.toNativeUtf8(allocator: a)));
  int rtcAccept(int connection, String sdp, String type) => using(
    (a) => _accept(
      connection,
      sdp.toNativeUtf8(allocator: a),
      type.toNativeUtf8(allocator: a),
    ),
  );
  int rtcAddCandidate(int connection, String candidate, String mid) => using(
    (a) => _addCandidate(
      connection,
      candidate.toNativeUtf8(allocator: a),
      mid.toNativeUtf8(allocator: a),
    ),
  );
  int rtcSend(int connection, String text) =>
      using((a) => _send(connection, text.toNativeUtf8(allocator: a)));
}
